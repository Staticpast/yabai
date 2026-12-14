#ifndef SAVED_H
#define SAVED_H

//
// NOTE: Older versions kept the choices of the user in the preferences of yabai. Now they are in the settings
// file. The settings file takes them at the start and removes them here. Each key has a dictionary:
//
//          Settings:  { <config command>: <value> }
//          Spaces:    { <identifier of the space>: { <config command>: <value> } }
//          Apps:      { <name of the app>: { never_tile: <bool>, space: <identifier of the space> } }
//          Shortcuts: { <name of the command>: { key: <code>, modifiers: <flags> } }
//
// The settings file has the number of a space, and not its identifier. The settings and the apps of a space
// that is not connected stay here until a start with that space.
//

#define SAVED_SETTINGS  @"Settings"
#define SAVED_SPACES    @"Spaces"
#define SAVED_APPS      @"Apps"
#define SAVED_SHORTCUTS @"Shortcuts"

static inline NSDictionary *saved_dictionary(NSString *key)
{
    NSDictionary *result = [[NSUserDefaults standardUserDefaults] dictionaryForKey:key];
    return result ? result : @{};
}

#endif
