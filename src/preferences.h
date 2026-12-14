#ifndef PREFERENCES_H
#define PREFERENCES_H

//
// NOTE: The rules for apps and the settings for one space that the user selects in the settings
// window. They are in the preferences of yabai, because the config file belongs to the user. All
// functions run on the event loop thread.
//
//          Apps:   { <name of the app>:  { never_tile: <bool>, space: <identifier of the space> } }
//          Spaces: { <identifier of the space>: { <config command>: <value> } }
//
// macOS keeps the identifier of a space when the order of the spaces or the displays changes.
//

#define PREFERENCES_APPS_KEY   @"Apps"
#define PREFERENCES_SPACES_KEY @"Spaces"
#define PREFERENCES_NEVER_TILE @"never_tile"
#define PREFERENCES_SPACE      @"space"

NSArray *preferences_spaces(void);
NSDictionary *preferences_dictionary(NSString *key);

void preferences_begin(void);
void preferences_apply_spaces(void);
void preferences_event_handled(enum event_type type);

bool preferences_is_never_tiled(NSString *app);
void preferences_toggle_never_tile(NSString *app);
void preferences_set_app(NSString *app, NSDictionary *entry);

NSDictionary *preferences_space_values(uint64_t sid);
void preferences_set_space_value(NSString *space, enum setting setting, NSString *value);
void preferences_reset_space(NSString *space);

#endif
