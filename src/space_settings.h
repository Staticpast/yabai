#ifndef SPACE_SETTINGS_H
#define SPACE_SETTINGS_H

//
// NOTE: The settings that the user selects for one space. They win over the settings for all spaces. They
// are in the settings file, in a table for the number of the space. The number is the place of the space
// in Mission Control, so the settings stay at that place if the user changes the order of the spaces.
//

// All threads. One space can have this setting for itself.
bool space_settings_has(int setting);

// Event loop thread.
void space_settings_load(NSDictionary *spaces, NSDictionary *changes);
void space_settings_event_handled(enum event_type type);

NSDictionary *space_settings_values(uint64_t sid);
void space_settings_set(NSString *uuid, int index, enum setting setting, NSString *value, bool save);
void space_settings_reset(NSString *uuid, int index);

#endif
