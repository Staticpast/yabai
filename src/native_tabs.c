extern int g_connection;
extern struct window_manager g_window_manager;
extern struct space_manager g_space_manager;

#define TAB_CHANGE_MS            250.0f
#define TAB_SELECTED_MS           50.0f
#define TAB_REMOVED_SLOTS             8
#define TAB_ELEMENT_SCAN_MAX     0x1000
#define TAB_CANDIDATE_MAX            64

//
// NOTE: One tab change sends several events from different sources, and their order is not fixed.
// Keep the last events, so that a later event can find the other window of the change.
//

static struct {
    struct { uint32_t wid; uint64_t time; } removed[TAB_REMOVED_SLOTS];
    int removed_index;

    struct { uint32_t wid; uint64_t time; } added;
    struct { uint32_t wid; uint64_t time; } selected;
    struct { pid_t    pid; uint64_t time; } closed_float;
} g_native_tabs;

static inline float elapsed_ms(uint64_t time)
{
    return ((float)(read_os_timer() - time)) * (1000.0f / (float) read_os_freq());
}

static inline bool window_is_ordered_in(uint32_t wid)
{
    uint8_t ordered_in = 0;
    SLSWindowIsOrderedIn(g_connection, wid, &ordered_in);
    return ordered_in;
}

//
// NOTE: The caller releases the tab group. It is NULL if the window has no tab bar.
//

static AXError copy_tab_group(struct window *window, AXUIElementRef *tab_group)
{
    *tab_group = NULL;

    CFArrayRef children = NULL;
    AXError error = AXUIElementCopyAttributeValue(window->ref, kAXChildrenAttribute, (CFTypeRef *) &children);
    if (error != kAXErrorSuccess) return error;
    if (!children) return kAXErrorNoValue;

    for (int i = 0; i < CFArrayGetCount(children) && !*tab_group; ++i) {
        AXUIElementRef child = CFArrayGetValueAtIndex(children, i);

        CFTypeRef role = NULL;
        AXUIElementCopyAttributeValue(child, kAXRoleAttribute, &role);
        if (!role) continue;

        if (CFEqual(role, kAXTabGroupRole)) *tab_group = (AXUIElementRef) CFRetain(child);
        CFRelease(role);
    }

    CFRelease(children);
    return kAXErrorSuccess;
}

//
// NOTE: A window without other tabs can also show a tab bar, so count the tabs.
//

static bool window_has_other_tabs(struct window *window)
{
    AXUIElementRef tab_group;
    copy_tab_group(window, &tab_group);
    if (!tab_group) return false;

    int tab_count = 0;
    CFArrayRef tabs = NULL;
    AXUIElementCopyAttributeValue(tab_group, CFSTR("AXTabs"), (CFTypeRef *) &tabs);
    if (tabs) {
        tab_count = CFArrayGetCount(tabs);
        CFRelease(tabs);
    }

    CFRelease(tab_group);
    return tab_count > 1;
}

//
// NOTE: The window server ignores an opacity change for a hidden window. Apply the correct opacity
// when the window is shown again.
//

static void sync_opacity(struct window *window)
{
    float opacity = window->opacity;
    if (opacity == 0.0f) {
        if (!g_window_manager.enable_window_opacity) {
            opacity = 1.0f;
        } else if (window->id == g_window_manager.focused_window_id) {
            opacity = g_window_manager.active_window_opacity;
        } else {
            opacity = g_window_manager.normal_window_opacity;
        }
    }

    if (fabsf(window_opacity(window->id) - opacity) > 0.001f) {
        window_manager_set_opacity(&g_window_manager, window, opacity);
    }
}

//
// NOTE: The next new tab is compared with the focused window, so the focus must follow the change.
// Do not change the opacity of the old tab. It keeps that opacity while it is hidden, and the user
// sees it for a moment when the tab is selected again.
//

static void hand_over_focus(struct window *from, struct window *to)
{
    if (g_window_manager.focused_window_id == from->id) {
        g_window_manager.focused_window_id = to->id;
    }

    sync_opacity(to);
}

static void hand_over_float(struct window *from, struct window *to)
{
    window_clear_flag(from, WINDOW_FLOAT);
    window_set_flag(from, WINDOW_TAB_MEMBER);
    window_set_flag(to, WINDOW_FLOAT);
    window_clear_flag(to, WINDOW_TAB_MEMBER);
    hand_over_focus(from, to);
}

static bool hand_over_node(struct view *view, struct window *from, struct window *to)
{
    if (view->layout == VIEW_FLOAT)                return false;
    if (!window_manager_should_manage_window(to)) return false;
    if (!view_find_window_node(view, from->id))   return false;

    struct view *to_view = window_manager_find_managed_window(&g_window_manager, to);
    if (to_view && to_view != view) return false;

    //
    // NOTE: Finder also sends a focus event for a tab, so the new tab can already have a tile.
    //

    if (to_view) {
        space_manager_untile_window(view, to);
        window_manager_remove_managed_window(&g_window_manager, to->id);
    }

    if (!view_swap_node_window(view, from->id, to->id)) return false;

    window_manager_adjust_layer(from, LAYER_NORMAL);
    window_manager_remove_managed_window(&g_window_manager, from->id);
    window_manager_adjust_layer(to, LAYER_BELOW);
    window_manager_add_managed_window(&g_window_manager, to, view);
    window_set_flag(from, WINDOW_TAB_MEMBER);
    window_clear_flag(to, WINDOW_TAB_MEMBER);
    hand_over_focus(from, to);

    //
    // NOTE: Do not use window_node_flush. It animates the new tab from its old frame.
    //

    struct window_node *node = view_find_window_node(view, to->id);
    struct area area = node->zoom ? node->zoom->area : node->area;
    window_manager_set_window_frame(to, area.x, area.y, area.w, area.h);

    debug("%s: %s %d -> %d\n", __FUNCTION__, to->application->name, from->id, to->id);
    return true;
}

//
// NOTE: Make a window a hidden tab if it was ordered out. This occurs when the user merges windows
// into one tab group. Ignore the focused window, because the new tab takes its node.
//

static void demote(struct window *window)
{
    if (g_window_manager.focused_window_id == window->id) return;
    if (window_is_ordered_in(window->id)) return;

    struct view *view = window_manager_find_managed_window(&g_window_manager, window);
    if (!view || view->layout == VIEW_FLOAT) return;

    space_manager_untile_window(view, window);
    window_manager_remove_managed_window(&g_window_manager, window->id);
    window_set_flag(window, WINDOW_TAB_MEMBER);
}

static bool take_over_float(struct window *window)
{
    if (g_native_tabs.closed_float.pid == window->application->pid) {
        g_native_tabs.closed_float.pid = 0;

        if (elapsed_ms(g_native_tabs.closed_float.time) < TAB_CHANGE_MS) {
            window_set_flag(window, WINDOW_FLOAT);
            window_clear_flag(window, WINDOW_TAB_MEMBER);
            return true;
        }
    }

    struct window *prev = window_manager_find_window(&g_window_manager, g_window_manager.last_window_id);
    if (!prev || prev == window || prev->application != window->application) return false;
    if (!window_check_flag(prev, WINDOW_FLOAT)) return false;
    if (window_is_ordered_in(prev->id)) return false;

    hand_over_float(prev, window);
    return true;
}

//
// NOTE: Tile a hidden tab that is visible again. The window can also be a window that was not a tab,
// e.g. a window of an application that was hidden. The flag stays if the window cannot have a tile
// yet, so call this again when the window can have one.
//

void native_tabs_promote(struct window *window)
{
    if (!window_check_flag(window, WINDOW_TAB_MEMBER)) return;
    if (!window_is_ordered_in(window->id)) return;

    uint64_t sid = window_space(window->id);
    if (!sid) return;

    if (!window_manager_should_manage_window(window)) return;
    if (take_over_float(window)) return;

    window_clear_flag(window, WINDOW_TAB_MEMBER);
    if (window_manager_find_managed_window(&g_window_manager, window)) return;

    struct view *view = space_manager_tile_window_on_space(&g_space_manager, window, sid);
    window_manager_add_managed_window(&g_window_manager, window, view);
    sync_opacity(window);
}

//
// NOTE: The tabs of one group have the same frame. Do not change the opacity of the old tab, see
// hand_over_focus.
//

bool native_tabs_is_outgoing(struct window *outgoing, struct window *incoming)
{
    if (!g_window_manager.window_native_tabs) return false;
    if (outgoing->application != incoming->application) return false;

    CGRect a = {}, b = {};
    SLSGetWindowBounds(g_connection, outgoing->id, &a);
    SLSGetWindowBounds(g_connection, incoming->id, &b);

    return fabs(a.origin.x - b.origin.x) < 2.0 && fabs(a.origin.y - b.origin.y) < 2.0 &&
           fabs(a.size.width - b.size.width) < 2.0 && fabs(a.size.height - b.size.height) < 2.0;
}

//
// NOTE: A focus event for the old tab can arrive after the tab change. A hidden tab cannot have
// focus, so ignore that event.
//

bool native_tabs_accept_focus(struct window *window)
{
    if (!window_check_flag(window, WINDOW_TAB_MEMBER)) return true;
    if (!window_is_ordered_in(window->id)) return false;

    native_tabs_promote(window);
    return true;
}

static struct window *find_previous_tab(struct window *window)
{
    struct window *prev = window_manager_find_window(&g_window_manager, g_window_manager.focused_window_id);
    return prev && prev != window && prev->application == window->application ? prev : NULL;
}

//
// NOTE: A window can be created and hidden again before its created event arrives. Being hidden is
// not sufficient, because a new window can also be hidden until the application shows it.
//

static bool was_removed_from_space(struct window *window)
{
    for (int i = 0; i < TAB_REMOVED_SLOTS; ++i) {
        if (g_native_tabs.removed[i].wid == window->id) {
            return elapsed_ms(g_native_tabs.removed[i].time) < TAB_CHANGE_MS && !window_is_ordered_in(window->id);
        }
    }

    return false;
}

//
// NOTE: Returns true if the new window is a tab that needs no tile of its own.
//

bool native_tabs_window_created(struct window *window)
{
    if (!g_window_manager.window_native_tabs) return false;

    if (was_removed_from_space(window)) {
        window_set_flag(window, WINDOW_TAB_MEMBER);
        return true;
    }

    struct window *prev = find_previous_tab(window);
    if (!prev) return false;

    struct view *view = window_manager_find_managed_window(&g_window_manager, prev);
    if (view) {
        bool is_tab = !window_is_ordered_in(prev->id) || window_has_other_tabs(window);
        return is_tab && hand_over_node(view, prev, window);
    }

    if (window_check_flag(prev, WINDOW_FLOAT) && window_has_other_tabs(window)) {
        hand_over_float(prev, window);
        return true;
    }

    return false;
}

//
// NOTE: A new window can be on no space yet. Then window_space returns an estimate. The space of the
// previous window of the application is a better estimate.
//

uint64_t native_tabs_window_space(struct window *window)
{
    struct window *prev = g_window_manager.window_native_tabs ? find_previous_tab(window) : NULL;
    struct view *view = prev ? window_manager_find_managed_window(&g_window_manager, prev) : NULL;

    if (view) {
        int space_count = 0;
        window_space_list(window->id, &space_count);
        if (!space_count) return view->sid;
    }

    return window_space(window->id);
}

//
// NOTE: Returns true if another tab took the node of the window. Usually this occurs before the
// window is destroyed, but the order of the events is not fixed.
//

bool native_tabs_window_destroyed(struct window *window, struct view *view)
{
    if (!g_window_manager.window_native_tabs) return false;

    if (!view) {
        if (window_check_flag(window, WINDOW_FLOAT)) {
            g_native_tabs.closed_float.pid = window->application->pid;
            g_native_tabs.closed_float.time = read_os_timer();
        }

        return false;
    }

    if (g_native_tabs.selected.wid == window->id) return false;
    if (elapsed_ms(g_native_tabs.selected.time) >= TAB_SELECTED_MS) return false;

    struct window *next = window_manager_find_window(&g_window_manager, g_native_tabs.selected.wid);
    if (!next || next->application != window->application) return false;
    if (!hand_over_node(view, window, next)) return false;

    g_native_tabs.selected.wid = 0;
    return true;
}

//
// NOTE: Returns false if the window is not tracked yet. Its created event arrives later.
//

bool native_tabs_window_selected(uint32_t wid)
{
    if (!g_window_manager.window_native_tabs) return false;
    if (!window_manager_find_window(&g_window_manager, wid)) return false;

    g_native_tabs.selected.wid = wid;
    g_native_tabs.selected.time = read_os_timer();
    return true;
}

//
// NOTE: When the user drags a tab out of its group, a temporary window is added to the space.
// Ignore a window that is not tracked.
//

void native_tabs_window_added_to_space(uint32_t wid)
{
    if (!g_window_manager.window_native_tabs) return;
    if (!window_manager_find_window(&g_window_manager, wid)) return;

    g_native_tabs.added.wid = wid;
    g_native_tabs.added.time = read_os_timer();
}

//
// NOTE: An open menu sends this event many times for the same window. Use one slot for each window,
// so that a menu does not replace the other windows.
//

static void record_removed(uint32_t wid)
{
    int slot = 0;
    while (slot < TAB_REMOVED_SLOTS && g_native_tabs.removed[slot].wid != wid) ++slot;

    if (slot == TAB_REMOVED_SLOTS) {
        slot = g_native_tabs.removed_index;
        g_native_tabs.removed_index = (slot + 1) % TAB_REMOVED_SLOTS;
    }

    g_native_tabs.removed[slot].wid = wid;
    g_native_tabs.removed[slot].time = read_os_timer();
}

//
// NOTE: A tab change adds one window to the space and removes another window of the same application.
// Each event alone can have other causes.
//

void native_tabs_window_removed_from_space(uint32_t wid)
{
    if (!g_window_manager.window_native_tabs) return;

    struct window *window = window_manager_find_window(&g_window_manager, wid);
    if (!window) {
        record_removed(wid);
        return;
    }

    if (g_native_tabs.added.wid != wid && elapsed_ms(g_native_tabs.added.time) < TAB_CHANGE_MS) {
        struct window *next = window_manager_find_window(&g_window_manager, g_native_tabs.added.wid);
        struct view *view = window_manager_find_managed_window(&g_window_manager, window);

        if (next && view && view->layout != VIEW_FLOAT && next->application == window->application) {
            g_native_tabs.added.wid = 0;
            if (hand_over_node(view, window, next)) return;
        }
    }

    demote(window);
}

//
// NOTE: Only the visible tab has the tab bar. If a window gives no answer, assume that there are
// tabs. If the application times out, assume that there are none, because each step of the scan in
// native_tabs_add_hidden would block the event loop.
//

static bool application_can_have_tabs(uint32_t *window_list, int window_count)
{
    bool answered = false;

    for (int i = 0; i < window_count; ++i) {
        struct window *window = window_manager_find_window(&g_window_manager, window_list[i]);
        if (!window || !window->ref) continue;

        AXUIElementRef tab_group;
        AXError error = copy_tab_group(window, &tab_group);
        if (error == kAXErrorCannotComplete) return false;
        if (error != kAXErrorSuccess) return true;

        answered = true;
        if (tab_group) {
            CFRelease(tab_group);
            return true;
        }
    }

    return !answered;
}

static bool element_is_standard_window(AXUIElementRef element_ref)
{
    CFTypeRef subrole = NULL;
    AXUIElementCopyAttributeValue(element_ref, kAXSubroleAttribute, &subrole);
    if (!subrole) return false;

    bool result = CFEqual(subrole, kAXStandardWindowSubrole);
    CFRelease(subrole);
    return result;
}

//
// NOTE: The AX API does not list hidden tabs. Find them in the window server, and then try element
// ids to get an AX element for each one. An application can also hide other windows, e.g. the quick
// terminal of Ghostty, so use standard windows only.
//

void native_tabs_add_hidden(struct application *application)
{
    if (!g_window_manager.window_native_tabs) return;

    uint64_t set_tags = 0;
    uint64_t clear_tags = 0;

    CFArrayRef space_list_ref = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    CFArrayRef window_list_ref = SLSCopyWindowsWithOptionsAndTags(g_connection, application->connection, space_list_ref, 0x7, &set_tags, &clear_tags);
    CFRelease(space_list_ref);
    if (!window_list_ref) return;

    int count = CFArrayGetCount(window_list_ref);
    if (!count) {
        CFRelease(window_list_ref);
        return;
    }

    CFTypeRef query = SLSWindowQueryWindows(g_connection, window_list_ref, count);
    CFTypeRef iterator = SLSWindowQueryResultCopyWindows(query);

    uint32_t hidden[TAB_CANDIDATE_MAX];
    uint32_t tracked[TAB_CANDIDATE_MAX];
    int hidden_count = 0;
    int tracked_count = 0;

    while (SLSWindowIteratorAdvance(iterator)) {
        uint32_t wid = SLSWindowIteratorGetWindowID(iterator);

        if (window_manager_find_window(&g_window_manager, wid)) {
            if (tracked_count < TAB_CANDIDATE_MAX) tracked[tracked_count++] = wid;
            continue;
        }

        if (hidden_count == TAB_CANDIDATE_MAX)            continue;
        if (SLSWindowIteratorGetParentID(iterator) != 0)  continue;
        if (SLSWindowIteratorGetLevel(iterator) != 0)     continue;

        uint64_t attributes = SLSWindowIteratorGetAttributes(iterator);
        if (attributes != 0x0 && attributes != 0x1)       continue;

        uint64_t tags = SLSWindowIteratorGetTags(iterator);
        if (!(tags & 0x300000000000000) || !(tags & 0x1)) continue;
        if (window_is_ordered_in(wid))                    continue;

        hidden[hidden_count++] = wid;
    }

    CFRelease(query);
    CFRelease(iterator);
    CFRelease(window_list_ref);

    if (!hidden_count || !tracked_count) return;
    if (!application_can_have_tabs(tracked, tracked_count)) return;

    CFMutableDataRef data_ref = CFDataCreateMutable(NULL, 0x14);
    CFDataIncreaseLength(data_ref, 0x14);

    uint8_t *data = CFDataGetMutableBytePtr(data_ref);
    *(uint32_t *) (data + 0x0) = application->pid;
    *(uint32_t *) (data + 0x8) = 0x636f636f;

    int remaining = hidden_count;
    for (uint64_t element_id = 0; element_id < TAB_ELEMENT_SCAN_MAX && remaining > 0; ++element_id) {
        memcpy(data + 0xc, &element_id, sizeof(uint64_t));
        AXUIElementRef element_ref = _AXUIElementCreateWithRemoteToken(data_ref);
        if (!element_ref) continue;

        CFTypeRef role = NULL;
        AXError error = AXUIElementCopyAttributeValue(element_ref, kAXRoleAttribute, &role);
        uint32_t element_wid = role && CFEqual(role, kAXWindowRole) ? ax_window_id(element_ref) : 0;
        if (role) CFRelease(role);

        bool found = false;
        for (int i = 0; element_wid && i < hidden_count && !found; ++i) {
            if (hidden[i] != element_wid) continue;

            hidden[i] = 0;
            --remaining;
            found = true;
        }

        if (found && element_is_standard_window(element_ref)) {

            //
            // NOTE: The window owns the element from here, also if the call returns NULL.
            //

            struct window *window = window_manager_create_and_add_window(&g_space_manager, &g_window_manager, application, element_ref, element_wid, false);
            if (window) window_set_flag(window, WINDOW_TAB_MEMBER);
        } else {
            CFRelease(element_ref);
        }

        if (error == kAXErrorCannotComplete) break;
    }

    CFRelease(data_ref);
    debug("%s: %s found %d of %d hidden windows\n", __FUNCTION__, application->name, hidden_count - remaining, hidden_count);
}

void native_tabs_enable(void)
{
    if (g_window_manager.window_native_tabs) return;
    g_window_manager.window_native_tabs = true;

    table_for (struct application *application, g_window_manager.application, {
        native_tabs_add_hidden(application);
    })

    update_window_notifications();
}

void native_tabs_disable(void)
{
    g_window_manager.window_native_tabs = false;

    table_for (struct window *window, g_window_manager.window, {
        window_clear_flag(window, WINDOW_TAB_MEMBER);
    })
}
