#ifndef SETTINGS_H
#define SETTINGS_H

//
// NOTE: The settings window has all the config commands. yabai keeps the choices for all spaces in the
// settings file and applies them at the start, before the config file runs. The config file wins. The
// window changes the config file only when the user moves commands to the settings file. An option that
// the config file sets has a lock in the window.
//

enum setting
{
    SETTING_LAYOUT,
    SETTING_GAP,
    SETTING_TOP_PADDING,
    SETTING_BOTTOM_PADDING,
    SETTING_LEFT_PADDING,
    SETTING_RIGHT_PADDING,
    SETTING_CENTERED,
    SETTING_COLUMN_WIDTH,
    SETTING_CENTERED_HEIGHT,
    SETTING_PLACEMENT,
    SETTING_INSERTION_POINT,
    SETTING_SPLIT_TYPE,
    SETTING_SPLIT_RATIO,
    SETTING_ORIGIN_DISPLAY,
    SETTING_BALANCE,
    SETTING_NATIVE_TABS,
    SETTING_ZOOM_PERSIST,
    SETTING_FOCUS_FOLLOWS_MOUSE,
    SETTING_MOUSE_FOLLOWS_FOCUS,
    SETTING_MOUSE_MODIFIER,
    SETTING_MOUSE_ACTION1,
    SETTING_MOUSE_ACTION2,
    SETTING_MOUSE_DROP_ACTION,
    SETTING_MENU_BAR_ICON,
    SETTING_EXTERNAL_BAR,
    SETTING_DISPLAY_ORDER,
    SETTING_MENUBAR_OPACITY,
    SETTING_SKIP_ANIMATION,
    SETTING_GRID_COLUMNS,
    SETTING_OVERVIEW,
    SETTING_FEEDBACK_COLOR,
    SETTING_DEBUG_OUTPUT,
    SETTING_COUNT,

    // NOTE: One control that changes the padding at all edges.
    SETTING_ALL_EDGES = SETTING_COUNT,
    SETTING_CONTROL_COUNT
};

//
// NOTE: The type of the value in the settings file. A choice is text, also if one of the choices is "off".
//

enum setting_type
{
    SETTING_TYPE_TEXT,
    SETTING_TYPE_TOGGLE,
    SETTING_TYPE_INTEGER,
    SETTING_TYPE_FRACTION
};

enum settings_action
{
    SETTINGS_ACTION_START,
    SETTINGS_ACTION_APPLY_FILE,
    SETTINGS_ACTION_MOVED,
    SETTINGS_ACTION_LOAD,
    SETTINGS_ACTION_CHANGE,
    SETTINGS_ACTION_SET_SPACE,
    SETTINGS_ACTION_RESET_SPACE
};

#define SETTINGS_MAX_VALUE 128

// Main thread.
void settings_begin(void);
void settings_config_file_started(int pid);
void settings_show(void);
void settings_show_general(void);
void settings_bring_to_front(void);
void settings_show_at_first_start(void);

// Main thread. The config file can have settings and rules that the settings file can have. The title is nil if
// it has none. The notice shows one time. The move asks the user first.
NSString *settings_move_title(void);
void settings_notify_move(void);
void settings_ask_to_move(void);
void settings_window_load(NSDictionary *values, uint32_t set_at_start, NSDictionary *apps, NSArray *spaces);

// Event loop thread.
void settings_message_received(const char *message, int sockfd);

// Event loop thread. The settings that the config file set for the space with this number.
uint32_t settings_set_at_start_for_space(int index);

#endif
