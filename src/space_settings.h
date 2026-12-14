#ifndef SPACE_SETTINGS_H
#define SPACE_SETTINGS_H

//
// NOTE: The settings that the user selects for one space. They win over the settings for all spaces. All
// functions run on the event loop thread.
//

void space_settings_apply_saved(void);
void space_settings_event_handled(enum event_type type);

NSDictionary *space_settings_values(uint64_t sid);
void space_settings_set(NSString *uuid, enum setting setting, NSString *value);
void space_settings_reset(NSString *uuid);

#endif
