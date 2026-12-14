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
    int length = snprintf(buffer, size, RULE_LABEL_APP "%s", app);
    return length > 0 && length < size;
}

// NOTE: The apps of the settings file: { <name of the app>: { never_tile: <bool>, space: <number of the space> } }
static NSMutableDictionary *g_app_rules;

static void app_rules_add(NSString *app, NSDictionary *entry, NSArray *spaces)
{
    char label[MAXLEN];
    char pattern[MAXLEN];
    if (!app_rules_label([app UTF8String], label, sizeof(label)))       return;
    if (!app_rules_pattern([app UTF8String], pattern, sizeof(pattern))) return;
    rule_remove_by_label(label);

    bool never_tile = [entry[APP_RULE_NEVER_TILE] boolValue];
    uint64_t sid = [space_list_at(spaces, [entry[APP_RULE_SPACE] intValue])[@"sid"] unsignedLongLongValue];
    if (!never_tile && !sid) return;

    struct rule rule = {0};
    if (regcomp(&rule.app_regex, pattern, REG_EXTENDED) != 0) return;

    rule_set_flag(&rule, RULE_APP_VALID);
    rule.label = string_copy(label);
    rule.app = string_copy(pattern);
    rule.effects.manage = never_tile ? RULE_PROP_OFF : RULE_PROP_UD;
    rule.effects.sid = sid;
    rule_add_first(&rule);
}

static void app_rules_add_all(void)
{
    NSArray *spaces = space_list();
    for (NSString *app in g_app_rules) app_rules_add(app, g_app_rules[app], spaces);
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
            if (!never_tile) {
                if (!window_is_standard(window) || !window_level_is_standard(window) || !window_can_move(window)) continue;
                window_clear_flag(window, WINDOW_FLOAT);
            }

            // NOTE: A rule of the config file wins, also for the windows that are open.
            window_manager_apply_manage_rules_to_window(&g_space_manager, &g_window_manager, window, window_title_ts(window), window_role_ts(window), window_subrole_ts(window), false);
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
    return [g_app_rules[app][APP_RULE_NEVER_TILE] boolValue];
}

NSDictionary *app_rules_all(void)
{
    return [[g_app_rules copy] autorelease] ?: @{};
}

//
// NOTE: Changes the rule of an app, and not the settings file. Without an entry, the app has no rule.
//

static void app_rules_change(NSString *app, NSDictionary *entry)
{
    bool was_never_tiled = app_rules_is_never_tiled(app);
    bool is_never_tiled = [entry[APP_RULE_NEVER_TILE] boolValue];

    if (!g_app_rules) g_app_rules = [[NSMutableDictionary alloc] init];
    if (entry) g_app_rules[app] = entry;
    else       [g_app_rules removeObjectForKey:app];

    app_rules_add(app, entry, space_list());
    if (was_never_tiled != is_never_tiled) app_rules_apply_never_tile(app, is_never_tiled);
}

//
// NOTE: The main thread writes the settings file. If it cannot, the app gets its old rule back, so that
// yabai and the file agree.
//

void app_rules_set(NSString *app, NSDictionary *entry)
{
    NSDictionary *old_entry = [[g_app_rules[app] retain] autorelease];
    app_rules_change(app, entry);

    dispatch_async(dispatch_get_main_queue(), ^{
        if (settings_file_set_app(app, entry)) return;
        settings_post_object(SETTINGS_ACTION_REVERT_APP, old_entry ? @{ @"app": app, @"entry": old_entry } : @{ @"app": app });
    });
}

void app_rules_revert(NSString *app, NSDictionary *entry)
{
    app_rules_change(app, entry);
}

void app_rules_toggle_never_tile(NSString *app)
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:g_app_rules[app]];

    if (app_rules_is_never_tiled(app)) {
        [entry removeObjectForKey:APP_RULE_NEVER_TILE];
    } else {
        entry[APP_RULE_NEVER_TILE] = @YES;
    }

    app_rules_set(app, [entry count] ? entry : nil);
}

//
// NOTE: The apps are all apps of the settings file, at the start and after the user changes the file.
//

void app_rules_load(NSDictionary *apps)
{
    NSDictionary *old_apps = [[g_app_rules copy] autorelease];
    NSMutableSet *names = [NSMutableSet setWithArray:[old_apps allKeys]];
    [names addObjectsFromArray:[apps allKeys]];

    for (NSString *app in names) {
        if (![old_apps[app] isEqual:apps[app]]) app_rules_change(app, apps[app]);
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
