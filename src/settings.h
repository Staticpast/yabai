#ifndef SETTINGS_H
#define SETTINGS_H

//
// NOTE: The settings window changes a small set of the config commands. yabai keeps the choices in
// its preferences and applies them at the start, before the config file runs. The config file wins.
// If the config file sets an option in a simple way, the window changes the value in the file.
//

enum setting
{
    SETTING_LAYOUT,
    SETTING_GAP,
    SETTING_PADDING,
    SETTING_CENTERED,
    SETTING_COLUMN_WIDTH,
    SETTING_PLACEMENT,
    SETTING_BALANCE,
    SETTING_FOCUS_FOLLOWS_MOUSE,
    SETTING_NATIVE_TABS,
    SETTING_MENU_BAR_ICON,
    SETTING_COUNT
};

enum settings_action
{
    SETTINGS_ACTION_APPLY_SAVED,
    SETTINGS_ACTION_LOAD,
    SETTINGS_ACTION_CHANGE,
    SETTINGS_ACTION_TOGGLE_NEVER_TILE
};

#define SETTINGS_MAX_VALUE 128

struct settings_change
{
    enum setting setting;
    char value[SETTINGS_MAX_VALUE];
};

// Main thread.
void settings_begin(void);
void settings_show(void);
void settings_show_at_first_start(void);
bool settings_has_config_file(void);

// Event loop thread.
void settings_message_received(const char *message);

#endif
