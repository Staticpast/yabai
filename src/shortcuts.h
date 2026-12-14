#ifndef SHORTCUTS_H
#define SHORTCUTS_H

//
// NOTE: Keyboard shortcuts for the most common commands. There are no shortcuts until the user
// selects them, because many users have skhd. The shortcuts are in the settings file. All functions run
// on the main thread.
//

#define SHORTCUTS_MOD_MASK (NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand)

struct shortcut
{
    uint16_t key;
    uint32_t modifiers;
};

struct shortcut_command
{
    const char *name;
    const char *group;
    const char *title;
    const char *arguments[5];
    struct shortcut suggestion;
};

void shortcuts_begin(void);
void shortcuts_load(NSDictionary *texts);
void shortcuts_pause(bool is_paused);
bool shortcuts_is_paused(void);
uint32_t shortcuts_carbon_modifiers(uint32_t modifiers);

bool shortcuts_is_skhd_running(void);
NSString *shortcuts_skhd_file(void);

int shortcuts_count(void);
bool shortcuts_get(int index, struct shortcut *shortcut);
void shortcuts_set(int index, struct shortcut *shortcut);
void shortcuts_use_suggestions(void);
void shortcuts_clear(void);
NSString *shortcuts_description(struct shortcut *shortcut);

#endif
