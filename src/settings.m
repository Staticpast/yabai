// NOTE: A mask has one bit for each setting.
_Static_assert(SETTING_COUNT <= 32, "the settings do not fit in a mask");

static const char *settings_command[SETTING_COUNT] =
{
    [SETTING_LAYOUT]              = "layout",
    [SETTING_GAP]                 = "window_gap",
    [SETTING_TOP_PADDING]         = "top_padding",
    [SETTING_BOTTOM_PADDING]      = "bottom_padding",
    [SETTING_LEFT_PADDING]        = "left_padding",
    [SETTING_RIGHT_PADDING]       = "right_padding",
    [SETTING_CENTERED]            = "centered_layout",
    [SETTING_COLUMN_WIDTH]        = "centered_column_width",
    [SETTING_CENTERED_HEIGHT]     = "centered_height",
    [SETTING_PLACEMENT]           = "window_placement",
    [SETTING_INSERTION_POINT]     = "window_insertion_point",
    [SETTING_SPLIT_TYPE]          = "split_type",
    [SETTING_SPLIT_RATIO]         = "split_ratio",
    [SETTING_ORIGIN_DISPLAY]      = "window_origin_display",
    [SETTING_BALANCE]             = "auto_balance",
    [SETTING_NATIVE_TABS]         = "window_native_tabs",
    [SETTING_ZOOM_PERSIST]        = "window_zoom_persist",
    [SETTING_FOCUS_FOLLOWS_MOUSE] = "focus_follows_mouse",
    [SETTING_MOUSE_FOLLOWS_FOCUS] = "mouse_follows_focus",
    [SETTING_MOUSE_MODIFIER]      = "mouse_modifier",
    [SETTING_MOUSE_ACTION1]       = "mouse_action1",
    [SETTING_MOUSE_ACTION2]       = "mouse_action2",
    [SETTING_MOUSE_DROP_ACTION]   = "mouse_drop_action",
    [SETTING_MENU_BAR_ICON]       = "menu_bar_icon",
    [SETTING_EXTERNAL_BAR]        = "external_bar",
    [SETTING_DISPLAY_ORDER]       = "display_arrangement_order",
    [SETTING_MENUBAR_OPACITY]     = "menubar_opacity",
    [SETTING_SKIP_ANIMATION]      = "skip_window_focus_animation",
    [SETTING_GRID_COLUMNS]        = "space_grid_columns",
    [SETTING_OVERVIEW]            = "space_overview_modifier",
    [SETTING_FEEDBACK_COLOR]      = "insert_feedback_color",
    [SETTING_DEBUG_OUTPUT]        = "debug_output"
};

static const enum setting_type settings_type[SETTING_COUNT] =
{
    [SETTING_GAP]                 = SETTING_TYPE_INTEGER,
    [SETTING_TOP_PADDING]         = SETTING_TYPE_INTEGER,
    [SETTING_BOTTOM_PADDING]      = SETTING_TYPE_INTEGER,
    [SETTING_LEFT_PADDING]        = SETTING_TYPE_INTEGER,
    [SETTING_RIGHT_PADDING]       = SETTING_TYPE_INTEGER,
    [SETTING_CENTERED]            = SETTING_TYPE_TOGGLE,
    [SETTING_COLUMN_WIDTH]        = SETTING_TYPE_INTEGER,
    [SETTING_CENTERED_HEIGHT]     = SETTING_TYPE_FRACTION,
    [SETTING_SPLIT_RATIO]         = SETTING_TYPE_FRACTION,
    [SETTING_NATIVE_TABS]         = SETTING_TYPE_TOGGLE,
    [SETTING_ZOOM_PERSIST]        = SETTING_TYPE_TOGGLE,
    [SETTING_MOUSE_FOLLOWS_FOCUS] = SETTING_TYPE_TOGGLE,
    [SETTING_MENU_BAR_ICON]       = SETTING_TYPE_TOGGLE,
    [SETTING_MENUBAR_OPACITY]     = SETTING_TYPE_FRACTION,
    [SETTING_SKIP_ANIMATION]      = SETTING_TYPE_TOGGLE,
    [SETTING_GRID_COLUMNS]        = SETTING_TYPE_INTEGER,
    [SETTING_DEBUG_OUTPUT]        = SETTING_TYPE_TOGGLE
};

//
// NOTE: Functions without AppKit or window server calls. The tests use them.
//

//
// NOTE: The query of some commands gives a word that the command does not accept.
//

static const char *settings_accepted_value(enum setting setting, const char *value)
{
    if (setting == SETTING_FOCUS_FOLLOWS_MOUSE && string_equals(value, "disabled")) return "off";
    if (setting == SETTING_BALANCE && string_equals(value, "vertical"))             return "y-axis";
    if (setting == SETTING_BALANCE && string_equals(value, "horizontal"))           return "x-axis";
    return value;
}

//
// NOTE: The window shows a fraction as a percentage.
//

static inline bool settings_is_fraction(enum setting setting)
{
    return setting < SETTING_COUNT && settings_type[setting] == SETTING_TYPE_FRACTION;
}

static int settings_number_from_value(enum setting setting, const char *value)
{
    return settings_is_fraction(setting) ? (int)(atof(value) * 100.0 + 0.5) : atoi(value);
}

static void settings_value_from_number(enum setting setting, int number, char *value, int size)
{
    if (settings_is_fraction(setting)) {
        snprintf(value, size, "%d.%02d", number / 100, number % 100);
    } else {
        snprintf(value, size, "%d", number);
    }
}

//
// NOTE: Returns a bit for each setting that a message changes. A message is a list of strings, and an
// empty string ends it. A command without a value is a query.
//

static uint32_t settings_changed_by_message(const char *message)
{
    uint32_t result = 0;

    if (!string_equals(message, "config")) return 0;
    message += strlen(message) + 1;

    // NOTE: Skip the space.
    if (string_equals(message, "--space")) {
        message += strlen(message) + 1;
        if (*message) message += strlen(message) + 1;
    }

    while (*message) {
        const char *command = message;
        const char *value = command + strlen(command) + 1;
        if (!*value) break;

        for (int i = 0; i < SETTING_COUNT; ++i) {
            if (string_equals(command, settings_command[i])) result |= 1u << i;
        }

        message = value + strlen(value) + 1;
    }

    return result;
}

//
// NOTE: The space of a "config --space" command, or NULL if the command is for all spaces.
//

static const char *settings_message_space(const char *message)
{
    if (!string_equals(message, "config")) return NULL;
    message += strlen(message) + 1;
    return string_equals(message, "--space") ? message + strlen(message) + 1 : NULL;
}

//
// NOTE: The config file sets its values at the next start, so a change to one of them must go into the file.
// If that is not possible, the setting has a lock. The file can be new or changed since the start, so look in
// its text. It can also run another script, so the mask has the settings that commands changed at the start.
//

static struct settings_control settings_control_of(const char *text, const char *space, uint32_t settings, uint32_t set_at_start)
{
    struct settings_control result = {0};

    for (int i = 0; i < SETTING_COUNT; ++i) {
        uint32_t bit = 1u << i;
        if (!(settings & bit)) continue;

        int offset, length;
        enum config_file_option option = text ? config_file_find_option(text, space, settings_command[i], &offset, &length) : CONFIG_FILE_OPTION_NONE;
        if (option == CONFIG_FILE_OPTION_SIMPLE) {
            result.in_file |= bit;
        } else if (option == CONFIG_FILE_OPTION_COMPLEX || (set_at_start & bit)) {
            result.locked |= bit;
        }
    }

    return result;
}

//
// NOTE: Main thread.
//

//
// NOTE: The event loop thread releases the object.
//

static void settings_post_object(enum settings_action action, id object)
{
    event_loop_post(&g_event_loop, SETTINGS_ACTION, [object retain], action);
}

void settings_begin(void)
{
    settings_post_object(SETTINGS_ACTION_APPLY_SAVED, settings_file_begin());
}

//
// NOTE: The config file runs in another process, and its commands come through the socket. A command is
// from the config file if the process of the config file is a parent of the process that sent the command.
// A command that comes from another process, for example from a shortcut, changes the value only until the
// next start. It does not control the setting.
//

static int g_settings_config_file_pid;

void settings_config_file_started(int pid)
{
    if (pid <= 0) return;
    __atomic_store_n(&g_settings_config_file_pid, pid, __ATOMIC_RELEASE);

    // NOTE: After the exit, macOS can give the number of the process to another process.
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, pid, DISPATCH_PROC_EXIT, dispatch_get_main_queue());
    if (!source) return;

    dispatch_source_set_event_handler(source, ^{
        int expected = pid;
        __atomic_compare_exchange_n(&g_settings_config_file_pid, &expected, 0, false, __ATOMIC_RELEASE, __ATOMIC_RELAXED);
        dispatch_source_cancel(source);
        dispatch_release(source);
    });
    dispatch_resume(source);
}

//
// NOTE: All threads. A process is its own parent here. The config file can start a script that sends the command.
//

#define SETTINGS_MAX_PARENTS 32

static bool settings_process_has_parent(int pid, int parent)
{
    if (parent <= 1) return false;

    for (int i = 0; pid > 1 && i < SETTINGS_MAX_PARENTS; ++i) {
        if (pid == parent) return true;

        struct proc_bsdinfo info;
        if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info)) != (int) sizeof(info)) return false;
        pid = info.pbi_ppid;
    }

    return false;
}

static bool settings_socket_is_from_config_file(int sockfd)
{
    int pid = 0;
    socklen_t size = sizeof(pid);
    if (getsockopt(sockfd, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) != 0) return false;

    return settings_process_has_parent(pid, __atomic_load_n(&g_settings_config_file_pid, __ATOMIC_ACQUIRE));
}

//
// NOTE: Event loop thread.
//

//
// NOTE: The settings that the config file set at the start, for all spaces and for one space.
//

static uint32_t g_settings_set_at_start;
static NSMutableDictionary *g_settings_set_at_start_for_space;

static void settings_keep_config_file_message(const char *message)
{
    uint32_t settings = settings_changed_by_message(message);
    const char *space = settings_message_space(message);

    if (!space) {
        g_settings_set_at_start |= settings;
        return;
    }

    // NOTE: The key is the number of the space, or an empty string for another selector, for example a label.
    int number = atoi(space);
    NSString *key = number > 0 ? [NSString stringWithFormat:@"%d", number] : @"";
    if (!g_settings_set_at_start_for_space) g_settings_set_at_start_for_space = [[NSMutableDictionary alloc] init];
    g_settings_set_at_start_for_space[key] = @([g_settings_set_at_start_for_space[key] unsignedIntValue] | settings);
}

//
// NOTE: The socket is the connection to the process that sent the message.
//

void settings_message_received(const char *message, int sockfd)
{
    if (settings_socket_is_from_config_file(sockfd)) settings_keep_config_file_message(message);
}

uint32_t settings_set_at_start_for_space(int index)
{
    NSString *key = [NSString stringWithFormat:@"%d", index];
    return [g_settings_set_at_start_for_space[key] unsignedIntValue] | [g_settings_set_at_start_for_space[@""] unsignedIntValue];
}

static void settings_run_config(const char *command, const char *value, char *response, int size)
{
    const char *arguments[] = { "config", command, value, NULL };
    command_run(arguments, response, size);
}

//
// NOTE: The values are from the settings file, so tell the user about a value that the command does not accept.
//

static void settings_apply_values(NSDictionary *values, uint32_t except)
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
        if (!value || (except & (1u << i))) continue;

        // NOTE: A command without a value is a query.
        char response[MAXLEN] = {0};
        bool is_accepted = [value length] > 0;
        if (is_accepted) {
            settings_run_config(settings_command[i], [value UTF8String], response, sizeof(response));
            is_accepted = response[0] != FAILURE_MESSAGE[0];
        }
        if (is_accepted) continue;

        warn("yabai: settings file: '%s' is not a value for '%s'\n", [value UTF8String], settings_command[i]);
        NSString *text = [NSString stringWithFormat:@"config.toml: '%@' is not a value for %s", value, settings_command[i]];
        dispatch_async(dispatch_get_main_queue(), ^{ notify("configuration", "%s", [text UTF8String]); });
    }
}

static void settings_load(void)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    uint32_t set_at_start = g_settings_set_at_start;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        char value[SETTINGS_MAX_VALUE] = {0};
        settings_run_config(settings_command[i], "", value, sizeof(value));
        values[@(i)] = @(settings_accepted_value(i, value));
    }

    NSMutableArray *spaces = [NSMutableArray array];
    for (NSDictionary *space in space_list()) {
        NSMutableDictionary *entry = [[space mutableCopy] autorelease];
        entry[@"values"] = space_settings_values([space[@"sid"] unsignedLongLongValue]);
        entry[@"set_at_start"] = @(settings_set_at_start_for_space([space[@"index"] intValue]));
        [spaces addObject:entry];
    }

    NSDictionary *apps = app_rules_all();

    dispatch_async(dispatch_get_main_queue(), ^{
        settings_window_load(values, set_at_start, apps, spaces);
    });
}

static EVENT_HANDLER(SETTINGS_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);

    switch (param1) {
    case SETTINGS_ACTION_APPLY_SAVED: {
        // NOTE: The document of the settings file. The rules for apps go before the rules of the file.
        NSDictionary *document = [(NSDictionary *) context autorelease];
        settings_apply_values(document[SETTINGS_FILE_SETTINGS], 0);
        space_settings_load(document[SETTINGS_FILE_SPACES], nil);
        file_rules_load(document[SETTINGS_FILE_RULES], true);
        app_rules_load(document[SETTINGS_FILE_APPS]);
    } return;
    case SETTINGS_ACTION_APPLY_FILE: {
        // NOTE: The user changed the settings file. The config file still wins until the next start.
        NSDictionary *changes = [(NSDictionary *) context autorelease];
        settings_apply_values(changes[SETTINGS_FILE_SETTINGS], g_settings_set_at_start);
        if (changes[SETTINGS_FILE_SPACES]) space_settings_load(changes[SETTINGS_FILE_SPACES], changes[SETTINGS_FILE_SPACE_CHANGES]);
        if (changes[SETTINGS_FILE_RULES])  file_rules_load(changes[SETTINGS_FILE_RULES], true);
        if (changes[SETTINGS_FILE_APPS])   app_rules_load(changes[SETTINGS_FILE_APPS]);
    } break;
    case SETTINGS_ACTION_MOVED: {
        // NOTE: The settings file now has these settings and rules, and the config file does not. The rules
        // of the config file stay in the list until the next start. A rule with a label can be in the list
        // one time, so the rule of the config file goes out now.
        NSDictionary *moved = [(NSDictionary *) context autorelease];
        g_settings_set_at_start &= ~[moved[@"settings"] unsignedIntValue];

        // NOTE: The spaces have these values from the config file. Now they have them from the settings file.
        NSDictionary *space_values = moved[SETTINGS_FILE_SPACE_CHANGES];
        for (NSNumber *space in space_values) {
            NSString *key = [space stringValue];
            uint32_t mask = 0;
            for (NSNumber *setting in space_values[space]) mask |= 1u << [setting intValue];
            g_settings_set_at_start_for_space[key] = @([g_settings_set_at_start_for_space[key] unsignedIntValue] & ~mask);
        }
        if ([space_values count]) space_settings_load(moved[SETTINGS_FILE_SPACES], space_values);

        for (NSString *label in moved[@"labels"]) rule_remove_by_label((char *) [label UTF8String]);
        if (moved[SETTINGS_FILE_RULES]) file_rules_load(moved[SETTINGS_FILE_RULES], false);
    } break;
    case SETTINGS_ACTION_CHANGE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        settings_run_config(settings_command[[change[@"setting"] intValue]], [change[@"value"] UTF8String], NULL, 0);
    } break;
    case SETTINGS_ACTION_SET_APP: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        app_rules_set(change[@"app"], change[@"entry"]);
    } break;
    case SETTINGS_ACTION_REVERT_APP: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        app_rules_revert(change[@"app"], change[@"entry"]);
    } break;
    case SETTINGS_ACTION_SET_SPACE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        space_settings_set(change[@"space"], [change[@"index"] intValue], [change[@"setting"] intValue], change[@"value"], [change[@"save"] boolValue]);
    } break;
    case SETTINGS_ACTION_RESET_SPACE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        space_settings_reset(change[@"space"], [change[@"index"] intValue]);
    } break;
    }

    settings_load();
}
