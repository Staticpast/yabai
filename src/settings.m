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
    [SETTING_FEEDBACK_COLOR]      = "insert_feedback_color",
    [SETTING_DEBUG_OUTPUT]        = "debug_output"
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
    return setting == SETTING_SPLIT_RATIO || setting == SETTING_MENUBAR_OPACITY || setting == SETTING_CENTERED_HEIGHT;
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

static bool settings_message_is_for_space(const char *message)
{
    return string_equals(message, "config") && string_equals(message + strlen(message) + 1, "--space");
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
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_APPLY_SAVED);
}

//
// NOTE: Event loop thread.
//

//
// NOTE: The config file runs in another process, and its commands come through the socket. A command
// that comes later, for example from a shortcut, changes the value only until the next start. It is
// not from the config file, so it does not control the setting.
//

#define SETTINGS_CONFIG_FILE_SECONDS 10

static uint32_t g_settings_locked;
static uint32_t g_settings_locked_for_spaces;
static uint64_t g_settings_start_time;

void settings_message_received(const char *message)
{
    if (read_os_timer() - g_settings_start_time > SETTINGS_CONFIG_FILE_SECONDS * read_os_freq()) return;

    if (settings_message_is_for_space(message)) {
        g_settings_locked_for_spaces |= settings_changed_by_message(message);
    } else {
        g_settings_locked |= settings_changed_by_message(message);
    }
}

static void settings_run_config(const char *command, const char *value, char *response, int size)
{
    const char *arguments[] = { "config", command, value, NULL };
    command_run(arguments, response, size);
}

static void settings_apply_saved(void)
{
    NSDictionary *saved = saved_dictionary(SAVED_SETTINGS);

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = saved[@(settings_command[i])];
        if ([value isKindOfClass:[NSString class]]) settings_run_config(settings_command[i], [value UTF8String], NULL, 0);
    }
}

static void settings_load(void)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    uint32_t locked = g_settings_locked;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        char value[SETTINGS_MAX_VALUE] = {0};
        settings_run_config(settings_command[i], "", value, sizeof(value));
        values[@(i)] = @(settings_accepted_value(i, value));
    }

    NSMutableArray *spaces = [NSMutableArray array];
    for (NSDictionary *space in space_list()) {
        NSMutableDictionary *entry = [[space mutableCopy] autorelease];
        entry[@"values"] = space_settings_values([space[@"sid"] unsignedLongLongValue]);
        [spaces addObject:entry];
    }

    NSDictionary *apps = saved_dictionary(SAVED_APPS);
    uint32_t locked_for_spaces = g_settings_locked_for_spaces;

    dispatch_async(dispatch_get_main_queue(), ^{
        settings_window_load(values, locked, locked_for_spaces, apps, spaces);
    });
}

static EVENT_HANDLER(SETTINGS_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);

    switch (param1) {
    case SETTINGS_ACTION_APPLY_SAVED:
        g_settings_start_time = read_os_timer();
        settings_apply_saved();
        space_settings_apply_saved();
        app_rules_begin();
        return;
    case SETTINGS_ACTION_CHANGE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        settings_run_config(settings_command[[change[@"setting"] intValue]], [change[@"value"] UTF8String], NULL, 0);
    } break;
    case SETTINGS_ACTION_SET_APP: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        app_rules_set(change[@"app"], change[@"entry"]);
    } break;
    case SETTINGS_ACTION_SET_SPACE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        space_settings_set(change[@"space"], [change[@"setting"] intValue], change[@"value"]);
    } break;
    case SETTINGS_ACTION_RESET_SPACE: {
        NSString *space = [(NSString *) context autorelease];
        space_settings_reset(space);
    } break;
    }

    settings_load();
}
