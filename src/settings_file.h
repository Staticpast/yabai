#ifndef SETTINGS_FILE_H
#define SETTINGS_FILE_H

//
// NOTE: The settings file is ~/.config/yabai/config.toml. Its content is in settings_document.h.
//
// yabai applies the file at the start, before the config file runs, so the config file wins. The settings
// window writes a change to the file and keeps all other text. If the user changes the file, yabai applies
// the changes at once. A setting keeps its value until the next start if the user removes its key.
//
// The window does not write to a file with an error, because it cannot keep the text of the user.
//
// All functions run on the main thread.
//

NSDictionary *settings_file_begin(void);
bool settings_file_exists(void);
NSString *settings_file_display_path(void);
NSString *settings_file_error(void);
bool settings_file_space_has_values(int space);
void settings_file_open(void);

// NOTE: Reads the file again if the user changed it. Call this before a change that starts from the content of the file.
void settings_file_refresh(void);

//
// NOTE: Each function writes one change to the file. If it cannot, it returns false, tells the user and loads
// the old values into the window. The caller gives a new value to the event loop thread. The apps go there
// without the caller.
//

bool settings_file_set(enum setting setting, NSString *value);
bool settings_file_set_space(int space, enum setting setting, NSString *value);
bool settings_file_reset_space(int space);
void settings_file_set_app(NSString *app, NSDictionary *entry);
bool settings_file_set_shortcuts(NSDictionary *texts);

//
// NOTE: The settings that the config file sets with commands that the settings file can replace, and the
// number of its rules that the settings file can have.
//

uint32_t settings_file_movable(NSString *config_text);
int settings_file_movable_rules(NSString *config_text);
bool settings_file_move_from_config_file(void);

#endif
