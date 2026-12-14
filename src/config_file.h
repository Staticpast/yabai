#ifndef CONFIG_FILE_H
#define CONFIG_FILE_H

//
// NOTE: The config file is a shell script. This module changes only a value that is safe to change, and
// keeps all other text. An option is simple if:
//
//          1. The command starts at the first column, so it is not in a condition or a loop.
//          2. The command has only plain words. It has no variables, quotes or other commands.
//          3. The option is in the file one time.
//
// A command can use a backslash to continue on the next line.
//
// The settings file can replace a command that sets only simple options, for all spaces or for one space. It
// can also replace a command that adds a rule, if the command starts at the first column and each word is
// plain text or a string in quotes without variables, commands and escapes. The settings window offers to
// move these commands. yabai keeps a copy of the old file with the extension ".bak".
//
// A command with "--space" is for one space. The argument "space" is the number of the space, or NULL for
// the commands for all spaces. All functions run on the main thread.
//

enum config_file_option
{
    CONFIG_FILE_OPTION_NONE,
    CONFIG_FILE_OPTION_SIMPLE,
    CONFIG_FILE_OPTION_COMPLEX
};

bool config_file_exists(void);
NSString *config_file_display_path(void);
NSString *config_file_read(void);
bool config_file_create(const char *text);
bool config_file_set_option(const char *space, const char *option, const char *value);
bool config_file_remove_commands(const char *old_text, const char *new_text);
void config_file_open(void);

enum config_file_option config_file_find_option(const char *text, const char *space, const char *option, int *offset, int *length);

#endif
