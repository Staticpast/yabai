//
// NOTE: An extended regular expression that matches only this name.
//

static bool preferences_app_pattern(const char *app, char *buffer, int size)
{
    int length = 0;
    if (size < 3) return false;

    buffer[length++] = '^';
    for (; *app; ++app) {
        if (length + 4 > size) return false;
        if (strchr("\\^$.[]|()*+?{}", *app)) buffer[length++] = '\\';
        buffer[length++] = *app;
    }

    buffer[length++] = '$';
    buffer[length] = '\0';
    return true;
}

static bool preferences_app_label(const char *app, char *buffer, int size)
{
    int length = snprintf(buffer, size, "menu-bar:%s", app);
    return length > 0 && length < size;
}

//
// NOTE: The view flag of a setting that a space can have for itself. Returns zero for the other settings.
//

static enum view_flag preferences_view_flag(enum setting setting)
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

NSDictionary *preferences_dictionary(NSString *key)
{
    NSDictionary *result = [[NSUserDefaults standardUserDefaults] dictionaryForKey:key];
    return result ? result : @{};
}

static void preferences_set_entry(NSString *key, NSString *name, NSDictionary *entry)
{
    NSMutableDictionary *entries = [[preferences_dictionary(key) mutableCopy] autorelease];
    entries[name] = entry;
    [[NSUserDefaults standardUserDefaults] setObject:entries forKey:key];
}

//
// NOTE: The spaces of the user in the order of Mission Control.
//

NSArray *preferences_spaces(void)
{
    NSMutableArray *result = [NSMutableArray array];
    NSArray *displays = [(NSArray *) SLSCopyManagedDisplaySpaces(g_connection) autorelease];
    int index = 0;
    int display_index = 0;

    for (NSDictionary *display in displays) {
        ++display_index;

        for (NSDictionary *space in display[@"Spaces"]) {
            ++index;
            if ([space[@"type"] intValue] != 0 || !space[@"id64"]) continue;

            // NOTE: The identifier of the first space can be empty.
            NSString *uuid = space[@"uuid"];
            [result addObject:@{ @"sid":     space[@"id64"],
                                 @"uuid":    [uuid length] ? uuid : @"first",
                                 @"index":   @(index),
                                 @"display": @(display_index) }];
        }
    }

    return result;
}

static NSDictionary *preferences_find_space(NSArray *spaces, NSString *uuid)
{
    for (NSDictionary *space in spaces) {
        if ([space[@"uuid"] isEqual:uuid]) return space;
    }
    return nil;
}

//
// NOTE: Apps.
//

static void preferences_add_app_rule(NSString *app, NSDictionary *entry, NSArray *spaces)
{
    char label[MAXLEN];
    char pattern[MAXLEN];
    if (!preferences_app_label([app UTF8String], label, sizeof(label)))       return;
    if (!preferences_app_pattern([app UTF8String], pattern, sizeof(pattern))) return;
    rule_remove_by_label(label);

    bool never_tile = [entry[PREFERENCES_NEVER_TILE] boolValue];
    uint64_t sid = [preferences_find_space(spaces, entry[PREFERENCES_SPACE])[@"sid"] unsignedLongLongValue];
    if (!never_tile && !sid) return;

    struct rule rule = {0};
    if (regcomp(&rule.app_regex, pattern, REG_EXTENDED) != 0) return;

    rule_set_flag(&rule, RULE_APP_VALID);
    rule.label = string_copy(label);
    rule.app = string_copy(pattern);
    rule.effects.manage = never_tile ? RULE_PROP_OFF : RULE_PROP_UD;
    rule.effects.sid = sid;
    rule_add(&rule);
}

static void preferences_add_app_rules(void)
{
    NSArray *spaces = preferences_spaces();
    NSDictionary *apps = preferences_dictionary(PREFERENCES_APPS_KEY);
    for (NSString *app in apps) preferences_add_app_rule(app, apps[app], spaces);
}

//
// NOTE: Changes the windows that are open. The space of a rule is only for new windows, so do not
// apply the rule again.
//

static void preferences_apply_never_tile(NSString *app, bool never_tile)
{
    const char *name = [app UTF8String];

    table_for (struct window *window, g_window_manager.window, {
        if (window->is_root && window->application->name && string_equals(window->application->name, name)) {
            if (never_tile) {
                window_clear_rule_flag(window, WINDOW_RULE_MANAGED);
                window_manager_make_window_floating(&g_space_manager, &g_window_manager, window, true, true);
            } else if (window_is_standard(window) && window_level_is_standard(window) && window_can_move(window)) {
                window_clear_flag(window, WINDOW_FLOAT);

                // NOTE: A rule of the config file can also keep the app out of the layout.
                window_manager_apply_manage_rules_to_window(&g_space_manager, &g_window_manager, window, window_title_ts(window), window_role_ts(window), window_subrole_ts(window), false);
            }
        }
    })

    if (never_tile) return;

    // NOTE: A space that is not visible tiles its windows when the user opens it.
    int count;
    uint32_t *display_list = display_manager_active_display_list(&count);
    for (int i = 0; display_list && i < count; ++i) {
        uint64_t sid = display_space_id(display_list[i]);
        if (sid && space_is_user(sid)) window_manager_validate_and_check_for_windows_on_space(&g_space_manager, &g_window_manager, sid);
    }
}

bool preferences_is_never_tiled(NSString *app)
{
    return [preferences_dictionary(PREFERENCES_APPS_KEY)[app][PREFERENCES_NEVER_TILE] boolValue];
}

void preferences_set_app(NSString *app, NSDictionary *entry)
{
    bool was_never_tiled = preferences_is_never_tiled(app);
    bool is_never_tiled = [entry[PREFERENCES_NEVER_TILE] boolValue];

    preferences_set_entry(PREFERENCES_APPS_KEY, app, entry);
    preferences_add_app_rule(app, entry, preferences_spaces());
    if (was_never_tiled != is_never_tiled) preferences_apply_never_tile(app, is_never_tiled);
}

void preferences_toggle_never_tile(NSString *app)
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:preferences_dictionary(PREFERENCES_APPS_KEY)[app]];

    if (preferences_is_never_tiled(app)) {
        [entry removeObjectForKey:PREFERENCES_NEVER_TILE];
    } else {
        entry[PREFERENCES_NEVER_TILE] = @YES;
    }

    preferences_set_app(app, [entry count] ? entry : nil);
}

//
// NOTE: Spaces.
//

static void preferences_apply_space_value(NSDictionary *space, enum setting setting, const char *value)
{
    struct view *view = space_manager_find_view(&g_space_manager, [space[@"sid"] unsignedLongLongValue]);

    if (setting == SETTING_CENTERED) {
        view_set_flag(view, VIEW_CENTERED);
        space_manager_set_centered_for_view(view, string_equals(value, "on"), true);
        return;
    }

    char index[16];
    snprintf(index, sizeof(index), "%d", [space[@"index"] intValue]);
    const char *arguments[] = { "config", "--space", index, settings_command[setting], value };
    settings_run_message(arguments, array_count(arguments), NULL, 0);
}

//
// NOTE: Skips a setting that the space has already. The config file runs after the start and can
// change the settings of a space, and it wins.
//

void preferences_apply_spaces(void)
{
    NSDictionary *saved = preferences_dictionary(PREFERENCES_SPACES_KEY);
    if (![saved count]) return;

    for (NSDictionary *space in preferences_spaces()) {
        NSDictionary *entry = saved[space[@"uuid"]];
        if (!entry) continue;

        for (int i = 0; i < SETTING_COUNT; ++i) {
            enum view_flag flag = preferences_view_flag(i);
            NSString *value = flag ? entry[@(settings_command[i])] : nil;
            if (!value) continue;

            struct view *view = space_manager_find_view(&g_space_manager, [space[@"sid"] unsignedLongLongValue]);
            if (!view_check_flag(view, flag)) preferences_apply_space_value(space, i, [value UTF8String]);
        }
    }
}

NSDictionary *preferences_space_values(uint64_t sid)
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

void preferences_set_space_value(NSString *uuid, enum setting setting, NSString *value)
{
    NSDictionary *space = preferences_find_space(preferences_spaces(), uuid);
    if (!space || !preferences_view_flag(setting)) return;

    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:preferences_dictionary(PREFERENCES_SPACES_KEY)[uuid]];
    entry[@(settings_command[setting])] = value;
    preferences_set_entry(PREFERENCES_SPACES_KEY, uuid, entry);
    preferences_apply_space_value(space, setting, [value UTF8String]);
}

void preferences_reset_space(NSString *uuid)
{
    preferences_set_entry(PREFERENCES_SPACES_KEY, uuid, nil);

    NSDictionary *space = preferences_find_space(preferences_spaces(), uuid);
    if (!space) return;

    uint64_t sid = [space[@"sid"] unsignedLongLongValue];
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    for (int i = 0; i < SETTING_COUNT; ++i) view_clear_flag(view, preferences_view_flag(i));

    view->window_gap     = g_space_manager.window_gap;
    view->top_padding    = g_space_manager.top_padding;
    view->bottom_padding = g_space_manager.bottom_padding;
    view->left_padding   = g_space_manager.left_padding;
    view->right_padding  = g_space_manager.right_padding;

    if (view->layout != g_space_manager.layout) space_manager_set_layout_for_space(&g_space_manager, sid, g_space_manager.layout);
    space_manager_set_centered_for_view(view, g_space_manager.centered_layout, false);
}

void preferences_begin(void)
{
    preferences_add_app_rules();

    NSDictionary *apps = preferences_dictionary(PREFERENCES_APPS_KEY);
    for (NSString *app in apps) {
        if ([apps[app][PREFERENCES_NEVER_TILE] boolValue]) preferences_apply_never_tile(app, true);
    }
}

//
// NOTE: A space can come back when the user connects a display.
//

void preferences_event_handled(enum event_type type)
{
    if (type != SLS_SPACE_CREATED && type != SLS_SPACE_DESTROYED && type != DISPLAY_ADDED && type != DISPLAY_REMOVED) return;

    preferences_add_app_rules();
    preferences_apply_spaces();
}
