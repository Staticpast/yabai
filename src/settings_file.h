#ifndef SETTINGS_FILE_H
#define SETTINGS_FILE_H

//
// NOTE: The settings file is ~/.config/yabai/config.toml. It has the settings for all spaces. A key has the
// name of a config command:
//
//          layout = "bsp"
//          window_gap = 10
//          centered_layout = true
//
// yabai applies the file at the start, before the config file runs, so the config file wins. The settings
// window writes a change to the file and keeps all other text. If the user changes the file, yabai applies
// the changed values at once. A setting keeps its value until the next start if the user removes its key.
//
// The window does not write to a file with an error, because it cannot keep the text of the user.
//
// A dictionary of values has the number of a setting as the key and the value for its config command.
// All functions run on the main thread.
//

NSDictionary *settings_file_begin(void);
bool settings_file_exists(void);
NSString *settings_file_display_path(void);
NSString *settings_file_error(void);
bool settings_file_set(enum setting setting, NSString *value);
void settings_file_open(void);

//
// NOTE: The settings that the config file sets with commands that the settings file can replace.
//

uint32_t settings_file_movable(NSString *config_text);
bool settings_file_move_from_config_file(void);

#endif
