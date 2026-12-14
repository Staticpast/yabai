extern struct space_manager g_space_manager;
extern struct window_manager g_window_manager;

//
// NOTE: An extended regular expression that matches only this name.
//

static bool app_rules_pattern(const char *app, char *buffer, int size)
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

static bool app_rules_label(const char *app, char *buffer, int size)
{
    int length = snprintf(buffer, size, "app:%s", app);
    return length > 0 && length < size;
}

static void app_rules_add(NSString *app, NSDictionary *entry, NSArray *spaces)
{
    char label[MAXLEN];
    char pattern[MAXLEN];
    if (!app_rules_label([app UTF8String], label, sizeof(label)))       return;
    if (!app_rules_pattern([app UTF8String], pattern, sizeof(pattern))) return;
    rule_remove_by_label(label);

    bool never_tile = [entry[APP_RULE_NEVER_TILE] boolValue];
    uint64_t sid = [space_list_find(spaces, entry[APP_RULE_SPACE])[@"sid"] unsignedLongLongValue];
    if (!never_tile && !sid) return;

    struct rule rule = {0};
    if (regcomp(&rule.app_regex, pattern, REG_EXTENDED) != 0) return;

    rule_set_flag(&rule, RULE_APP_VALID);
    rule.label = string_copy(label);
    rule.app = string_copy(pattern);
    rule.effects.manage = never_tile ? RULE_PROP_OFF : RULE_PROP_UD;
    rule.effects.sid = sid;

    // NOTE: The rules of the config file win, as they do after a start.
    rule_add_first(&rule);
}

static void app_rules_add_all(void)
{
    NSArray *spaces = space_list();
    NSDictionary *apps = saved_dictionary(SAVED_APPS);
    for (NSString *app in apps) app_rules_add(app, apps[app], spaces);
}

//
// NOTE: Changes the windows that are open. The space of a rule is only for new windows, so do not
// apply the rule again.
//

static void app_rules_apply_never_tile(NSString *app, bool never_tile)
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

bool app_rules_is_never_tiled(NSString *app)
{
    return [saved_dictionary(SAVED_APPS)[app][APP_RULE_NEVER_TILE] boolValue];
}

void app_rules_set(NSString *app, NSDictionary *entry)
{
    bool was_never_tiled = app_rules_is_never_tiled(app);
    bool is_never_tiled = [entry[APP_RULE_NEVER_TILE] boolValue];

    saved_set(SAVED_APPS, app, entry);
    app_rules_add(app, entry, space_list());
    if (was_never_tiled != is_never_tiled) app_rules_apply_never_tile(app, is_never_tiled);
}

void app_rules_toggle_never_tile(NSString *app)
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:saved_dictionary(SAVED_APPS)[app]];

    if (app_rules_is_never_tiled(app)) {
        [entry removeObjectForKey:APP_RULE_NEVER_TILE];
    } else {
        entry[APP_RULE_NEVER_TILE] = @YES;
    }

    app_rules_set(app, [entry count] ? entry : nil);
}

void app_rules_begin(void)
{
    app_rules_add_all();

    NSDictionary *apps = saved_dictionary(SAVED_APPS);
    for (NSString *app in apps) {
        if ([apps[app][APP_RULE_NEVER_TILE] boolValue]) app_rules_apply_never_tile(app, true);
    }
}

//
// NOTE: A rule has the number that the window server gives to the space. A space that comes back, for
// example on a display that the user connects, can have a new number.
//

void app_rules_event_handled(enum event_type type)
{
    if (space_list_event_can_change(type)) app_rules_add_all();
}
