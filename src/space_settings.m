extern struct space_manager g_space_manager;

//
// NOTE: The view flag of a setting that a space can have for itself. Returns zero for the other settings.
//

static enum view_flag space_settings_view_flag(enum setting setting)
{
    switch (setting) {
    case SETTING_LAYOUT:         return VIEW_LAYOUT;
    case SETTING_GAP:            return VIEW_WINDOW_GAP;
    case SETTING_TOP_PADDING:    return VIEW_TOP_PADDING;
    case SETTING_BOTTOM_PADDING: return VIEW_BOTTOM_PADDING;
    case SETTING_LEFT_PADDING:   return VIEW_LEFT_PADDING;
    case SETTING_RIGHT_PADDING:  return VIEW_RIGHT_PADDING;
    case SETTING_CENTERED:       return VIEW_CENTERED;
    default:                     return 0;
    }
}

bool space_settings_has(int setting)
{
    return space_settings_view_flag(setting) != 0;
}

//
// NOTE: Returns false if the value is not correct for the setting.
//

static bool space_settings_apply(NSDictionary *space, enum setting setting, const char *value)
{
    struct view *view = space_manager_find_view(&g_space_manager, [space[@"sid"] unsignedLongLongValue]);

    if (setting == SETTING_CENTERED) {
        if (!string_equals(value, "on") && !string_equals(value, "off")) return false;
        view_set_flag(view, VIEW_CENTERED);
        space_manager_set_centered_for_view(view, string_equals(value, "on"), true);
        return true;
    }

    // NOTE: A command without a value is a query.
    if (!*value) return false;

    char index[16];
    char response[MAXLEN] = {0};
    snprintf(index, sizeof(index), "%d", [space[@"index"] intValue]);
    const char *arguments[] = { "config", "--space", index, settings_command[setting], value, NULL };
    command_run(arguments, response, sizeof(response));
    return response[0] != FAILURE_MESSAGE[0];
}

//
// NOTE: Gives the setting for all spaces back to the space.
//

static void space_settings_clear(uint64_t sid, enum setting setting)
{
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    view_clear_flag(view, space_settings_view_flag(setting));

    switch (setting) {
    case SETTING_LAYOUT:         if (view->layout != g_space_manager.layout) space_manager_set_layout_for_space(&g_space_manager, sid, g_space_manager.layout); break;
    case SETTING_GAP:            view->window_gap     = g_space_manager.window_gap;     break;
    case SETTING_TOP_PADDING:    view->top_padding    = g_space_manager.top_padding;    break;
    case SETTING_BOTTOM_PADDING: view->bottom_padding = g_space_manager.bottom_padding; break;
    case SETTING_LEFT_PADDING:   view->left_padding   = g_space_manager.left_padding;   break;
    case SETTING_RIGHT_PADDING:  view->right_padding  = g_space_manager.right_padding;  break;
    case SETTING_CENTERED:       space_manager_set_centered_for_view(view, g_space_manager.centered_layout, false); break;
    default: break;
    }
}

static void space_settings_refresh(uint64_t sid)
{
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    view_update(view);
    view_flush(view);
}

// NOTE: The settings of the settings file: { <number of the space>: { <setting>: <value> } }
static NSMutableDictionary *g_space_settings_in_file;

// NOTE: The settings that a space has from the settings file: { <sid>: { <setting>: [<value in the file>, <value of the space>] } }
static NSMutableDictionary *g_space_settings_applied;

// NOTE: The values of the settings file that are not correct. The user gets one message for each value.
static NSMutableSet *g_space_settings_rejected;

static void space_settings_reject(int index, enum setting setting, NSString *value)
{
    NSString *text = [NSString stringWithFormat:@"config.toml: '%@' is not a value for %s of space %d", value, settings_command[setting], index];
    if ([g_space_settings_rejected containsObject:text]) return;

    if (!g_space_settings_rejected) g_space_settings_rejected = [[NSMutableSet alloc] init];
    [g_space_settings_rejected addObject:text];

    warn("yabai: settings file: '%s' is not a value for '%s' of space %d\n", [value UTF8String], settings_command[setting], index);
    dispatch_async(dispatch_get_main_queue(), ^{ notify("configuration", "%s", [text UTF8String]); });
}

//
// NOTE: A space has a setting from the settings file only while the space has the value that yabai gave
// to it. If the config file or a command changes the value, that source has the setting.
//

static bool space_settings_is_applied(NSDictionary *space, enum setting setting)
{
    uint64_t sid = [space[@"sid"] unsignedLongLongValue];
    NSArray *applied = g_space_settings_applied[space[@"sid"]][@(setting)];
    if (!applied) return false;

    struct view *view = space_manager_find_view(&g_space_manager, sid);
    return view_check_flag(view, space_settings_view_flag(setting)) && [applied[1] isEqual:space_settings_values(sid)[@(setting)]];
}

static void space_settings_keep_applied(NSDictionary *space, enum setting setting, NSString *value)
{
    uint64_t sid = [space[@"sid"] unsignedLongLongValue];
    if (!g_space_settings_applied) g_space_settings_applied = [[NSMutableDictionary alloc] init];
    if (!g_space_settings_applied[space[@"sid"]]) g_space_settings_applied[space[@"sid"]] = [NSMutableDictionary dictionary];

    if (value) g_space_settings_applied[space[@"sid"]][@(setting)] = @[value, space_settings_values(sid)[@(setting)]];
    else       [g_space_settings_applied[space[@"sid"]] removeObjectForKey:@(setting)];
}

//
// NOTE: What to do with one setting of one space. The value is the value of the settings file for the
// number of the space. The setting is applied if the space has it from the settings file. The space has
// its own value if another source gave a value to the space.
//

enum space_settings_step
{
    SPACE_SETTINGS_KEEP,
    SPACE_SETTINGS_APPLY,
    SPACE_SETTINGS_CLEAR
};

static enum space_settings_step space_settings_step_for(NSString *value, NSString *applied_value, bool is_applied, bool has_own_value, bool is_forced)
{
    if (!value)                                      return is_applied ? SPACE_SETTINGS_CLEAR : SPACE_SETTINGS_KEEP;
    if (is_applied && [applied_value isEqual:value]) return SPACE_SETTINGS_KEEP;
    if (!is_applied && !is_forced && has_own_value)  return SPACE_SETTINGS_KEEP;
    return SPACE_SETTINGS_APPLY;
}

//
// NOTE: Gives each space the settings of its number. Skips a setting that the space has from another
// source. The config file runs after the start and can change the settings of a space, and it wins.
// A changed value is from the user, who changed the settings file. It wins over a command, but not over
// the config file.
//

static void space_settings_apply_file(NSDictionary *changes)
{
    if (![g_space_settings_in_file count] && ![g_space_settings_applied count]) return;

    NSArray *spaces = space_list();
    NSMutableSet *sids = [NSMutableSet set];

    for (NSDictionary *space in spaces) {
        uint64_t sid = [space[@"sid"] unsignedLongLongValue];
        int index = [space[@"index"] intValue];
        NSDictionary *entry = g_space_settings_in_file[space[@"index"]];
        uint32_t locked = settings_set_at_start_for_space(index);
        bool is_changed = false;
        [sids addObject:space[@"sid"]];

        for (int i = 0; i < SETTING_COUNT; ++i) {
            enum view_flag flag = space_settings_view_flag(i);
            if (!flag) continue;

            NSString *value = entry[@(i)];
            // NOTE: The list can go out of the dictionary below.
            NSArray *applied = [[g_space_settings_applied[space[@"sid"]][@(i)] retain] autorelease];
            bool is_applied = space_settings_is_applied(space, i);
            if (applied && !is_applied) space_settings_keep_applied(space, i, nil);

            struct view *view = space_manager_find_view(&g_space_manager, sid);
            bool is_forced = changes[space[@"index"]][@(i)] && !(locked & (1u << i));

            switch (space_settings_step_for(value, applied[0], is_applied, view_check_flag(view, flag), is_forced)) {
            case SPACE_SETTINGS_KEEP:
                break;
            case SPACE_SETTINGS_APPLY:
                if (space_settings_apply(space, i, [value UTF8String])) space_settings_keep_applied(space, i, value);
                else                                                    space_settings_reject(index, i, value);
                break;
            case SPACE_SETTINGS_CLEAR:
                space_settings_clear(sid, i);
                space_settings_keep_applied(space, i, nil);
                is_changed = true;
                break;
            }
        }

        if (is_changed) space_settings_refresh(sid);
    }

    for (NSNumber *sid in [g_space_settings_applied allKeys]) {
        if (![sids containsObject:sid]) [g_space_settings_applied removeObjectForKey:sid];
    }
}

//
// NOTE: The spaces are all spaces of the settings file. The changes are the values that are new in the file.
//

void space_settings_load(NSDictionary *spaces, NSDictionary *changes)
{
    [g_space_settings_in_file release];
    g_space_settings_in_file = [[NSMutableDictionary alloc] init];
    for (NSNumber *space in spaces) g_space_settings_in_file[space] = [[spaces[space] mutableCopy] autorelease];

    [g_space_settings_rejected removeAllObjects];
    space_settings_apply_file(changes);
}

NSDictionary *space_settings_values(uint64_t sid)
{
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    return @{ @(SETTING_LAYOUT):         @(view_type_str[view->layout]),
              @(SETTING_GAP):            [@(view->window_gap) stringValue],
              @(SETTING_TOP_PADDING):    [@(view->top_padding) stringValue],
              @(SETTING_BOTTOM_PADDING): [@(view->bottom_padding) stringValue],
              @(SETTING_LEFT_PADDING):   [@(view->left_padding) stringValue],
              @(SETTING_RIGHT_PADDING):  [@(view->right_padding) stringValue],
              @(SETTING_CENTERED):       view->is_centered ? @"on" : @"off" };
}

//
// NOTE: The window writes the value to the settings file before this, if the value is to save. The value
// is not to save if the config file has it.
//

void space_settings_set(NSString *uuid, int index, enum setting setting, NSString *value, bool save)
{
    NSDictionary *space = space_list_find(space_list(), uuid);
    if (!space_settings_has(setting)) return;

    if (save) {
        if (!g_space_settings_in_file)            g_space_settings_in_file = [[NSMutableDictionary alloc] init];
        if (!g_space_settings_in_file[@(index)]) g_space_settings_in_file[@(index)] = [NSMutableDictionary dictionary];
        g_space_settings_in_file[@(index)][@(setting)] = value;
    }

    if (!space) return;
    space_settings_apply(space, setting, [value UTF8String]);
    if (save && [space[@"index"] intValue] == index) space_settings_keep_applied(space, setting, value);
}

//
// NOTE: The window removes the space from the settings file before this.
//

void space_settings_reset(NSString *uuid, int index)
{
    [g_space_settings_in_file removeObjectForKey:@(index)];

    NSDictionary *space = space_list_find(space_list(), uuid);
    if (!space) return;

    uint64_t sid = [space[@"sid"] unsignedLongLongValue];
    [g_space_settings_applied removeObjectForKey:space[@"sid"]];

    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (space_settings_has(i)) space_settings_clear(sid, i);
    }
    space_settings_refresh(sid);
}

//
// NOTE: A space can come back when the user connects a display, and a space can get a new number.
//

void space_settings_event_handled(enum event_type type)
{
    if (space_list_event_can_change(type)) space_settings_apply_file(nil);
}
