extern struct event_loop g_event_loop;
extern struct window_manager g_window_manager;
extern struct space_manager g_space_manager;
extern int g_connection;
extern volatile uint64_t __last_cmd_tab_time;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-parameter"
static CONNECTION_CALLBACK(connection_handler)
{
    if (type == 1327) {
        uint64_t sid; memcpy(&sid, data, sizeof(uint64_t));
        event_loop_post(&g_event_loop, SLS_SPACE_CREATED, (void *) (intptr_t) sid , 0);
    } else if (type == 1328) {
        uint64_t sid; memcpy(&sid, data, sizeof(uint64_t));
        event_loop_post(&g_event_loop, SLS_SPACE_DESTROYED, (void *) (intptr_t) sid, 0);
    } else if (type == 808 || type == 815 || type == 816) {
        // NOTE: 815 and 816 are posted when a window is shown or hidden (orderFront/orderOut, close
        // while the application keeps running); 808 does not cover those.
        uint32_t wid; memcpy(&wid, data, sizeof(uint32_t));
        event_loop_post(&g_event_loop, SLS_WINDOW_ORDERED, (void *) (intptr_t) wid, 0);
    } else if (type == 804) {
        uint32_t wid; memcpy(&wid, data, sizeof(uint32_t));
        event_loop_post(&g_event_loop, SLS_WINDOW_DESTROYED, (void *) (intptr_t) wid, 0);
    } else if (type == 1325 || type == 1326) {
        // NOTE: The data is { u64 sid; u32 wid }, so the window id is at offset 8.
        uint32_t wid = 0;
        if (data && data_length >= 12) memcpy(&wid, (char *) data + 8, sizeof(uint32_t));
        if (wid && g_window_manager.window_native_tabs) {
            event_loop_post(&g_event_loop, type == 1326 ? SLS_REMOVED_FROM_SPACE : SLS_ADDED_TO_SPACE, (void *) (intptr_t) wid, 0);
        }
    } else if (type == 1508) {
        // NOTE: Posted when Mission Control or App Expose opens or closes, and also when the space changes.
        event_loop_post(&g_event_loop, MISSION_CONTROL_CHECK, NULL, 0);
    } else if (type == 1202) {
        __atomic_store_n(&__last_cmd_tab_time, read_os_timer(), __ATOMIC_RELEASE);
    }
}
#pragma clang diagnostic pop

enum mission_control_mode
{
    MISSION_CONTROL_MODE_INACTIVE           = 0,
    MISSION_CONTROL_MODE_SHOW_ALL_WINDOWS   = 1,
    MISSION_CONTROL_MODE_SHOW_FRONT_WINDOWS = 2
};

static const char *mission_control_mode_str[] = {
    [MISSION_CONTROL_MODE_INACTIVE]           = "inactive",
    [MISSION_CONTROL_MODE_SHOW_ALL_WINDOWS]   = "show-all-windows",
    [MISSION_CONTROL_MODE_SHOW_FRONT_WINDOWS] = "show-front-windows"
};

static enum mission_control_mode g_mission_control_mode;

//
// NOTE: On macOS 27.2.1, yabai receives no event that says that Mission Control is open. WindowManager
// draws it: an overlay on layer 19 for Mission Control and App Expose, and the spaces bar on layer 14
// for Mission Control only. Show Desktop has no overlay, so it is not detected.
//

#define MISSION_CONTROL_OVERLAY_LAYER    19
#define MISSION_CONTROL_SPACES_BAR_LAYER 14

static enum mission_control_mode mission_control_mode_from_window_list(CFArrayRef window_list)
{
    bool has_overlay = false;
    bool has_spaces_bar = false;

    int window_count = window_list ? CFArrayGetCount(window_list) : 0;
    for (int i = 0; i < window_count; ++i) {
        CFDictionaryRef dictionary = CFArrayGetValueAtIndex(window_list, i);

        CFStringRef owner = CFDictionaryGetValue(dictionary, kCGWindowOwnerName);
        if (!owner || !CFEqual(owner, CFSTR("WindowManager"))) continue;

        CFNumberRef layer_ref = CFDictionaryGetValue(dictionary, kCGWindowLayer);
        if (!layer_ref) continue;

        int layer = 0;
        CFNumberGetValue(layer_ref, kCFNumberIntType, &layer);

        if (layer == MISSION_CONTROL_OVERLAY_LAYER)    has_overlay = true;
        if (layer == MISSION_CONTROL_SPACES_BAR_LAYER) has_spaces_bar = true;
    }

    if (!has_overlay) return MISSION_CONTROL_MODE_INACTIVE;
    return has_spaces_bar ? MISSION_CONTROL_MODE_SHOW_ALL_WINDOWS : MISSION_CONTROL_MODE_SHOW_FRONT_WINDOWS;
}

static enum mission_control_mode mission_control_visible_mode(void)
{
    CFArrayRef window_list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
    enum mission_control_mode mode = mission_control_mode_from_window_list(window_list);
    if (window_list) CFRelease(window_list);

    return mode;
}

static inline bool mission_control_is_active(void)
{
    return g_mission_control_mode != MISSION_CONTROL_MODE_INACTIVE;
}

static void mission_control_did_open(enum mission_control_mode mode)
{
    debug("%s: %s\n", __FUNCTION__, mission_control_mode_str[mode]);
    g_mission_control_mode = mode;
    event_signal_push(SIGNAL_MISSION_CONTROL_ENTER, (void*)(uintptr_t)mode);
}

static void mission_control_did_close(void)
{
    debug("%s: %s\n", __FUNCTION__, mission_control_mode_str[g_mission_control_mode]);

    if (g_window_manager.menubar_opacity != 1.0f) {
        float alpha = space_is_fullscreen(g_space_manager.current_space_id) ? 1.0f : g_window_manager.menubar_opacity;
        SLSSetMenuBarInsetAndAlpha(g_connection, 0, 1, alpha);
    }

    // NOTE: SPACE_CHANGED and DISPLAY_CHANGED do not refresh the space while Mission Control is open.
    window_manager_correct_for_mission_control_changes(&g_space_manager, &g_window_manager);

    event_signal_push(SIGNAL_MISSION_CONTROL_EXIT, (void*)(uintptr_t)g_mission_control_mode);
    g_mission_control_mode = MISSION_CONTROL_MODE_INACTIVE;
}

//
// NOTE: The overlay appears a short time after window server event 1508, so check several times. No event
// reliably follows the end of the close animation, so check until the overlay is gone.
//

#define MISSION_CONTROL_CHECK_FROM_TIMER 1
#define MISSION_CONTROL_CHECK_COUNT      5
#define MISSION_CONTROL_CHECK_INTERVAL   (0.1f * NSEC_PER_SEC)

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-parameter"
static EVENT_HANDLER(MISSION_CONTROL_CHECK)
{
    static int checks_left;
    static bool has_timer;

    if (param1 == MISSION_CONTROL_CHECK_FROM_TIMER) {
        has_timer = false;
        if (checks_left > 0) --checks_left;
    } else {
        checks_left = MISSION_CONTROL_CHECK_COUNT;
    }

    enum mission_control_mode mode = mission_control_visible_mode();
    if (!mission_control_is_active() && mode != MISSION_CONTROL_MODE_INACTIVE) {
        mission_control_did_open(mode);
    } else if (mission_control_is_active() && mode == MISSION_CONTROL_MODE_INACTIVE) {
        mission_control_did_close();
    }

    if (!has_timer && (checks_left > 0 || mission_control_is_active())) {
        has_timer = true;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, MISSION_CONTROL_CHECK_INTERVAL), dispatch_get_main_queue(), ^{
            event_loop_post(&g_event_loop, MISSION_CONTROL_CHECK, NULL, MISSION_CONTROL_CHECK_FROM_TIMER);
        });
    }
}
#pragma clang diagnostic pop
