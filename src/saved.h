#ifndef SAVED_H
#define SAVED_H

//
// NOTE: yabai keeps these choices of the user in its own preferences. Each key has a dictionary:
//
//          Spaces:    { <identifier of the space>: { <config command>: <value> } }
//          Apps:      { <name of the app>: { never_tile: <bool>, space: <identifier of the space> } }
//          Shortcuts: { <name of the command>: { key: <code>, modifiers: <flags> } }
//
// The settings for all spaces are in the settings file. Older versions kept them in the preferences. The
// settings file takes them at the first start:
//
//          Settings:  { <config command>: <value> }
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

//
// NOTE: Removes the entry if the value is nil.
//

static inline void saved_set(NSString *key, NSString *name, id value)
{
    NSMutableDictionary *entries = [[saved_dictionary(key) mutableCopy] autorelease];
    entries[name] = value;
    [[NSUserDefaults standardUserDefaults] setObject:entries forKey:key];
}

#endif
