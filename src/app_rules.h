#ifndef APP_RULES_H
#define APP_RULES_H

//
// NOTE: The rules for apps that the user selects in the settings window and the menu. They are in the
// settings file. Each app has a yabai rule with the label "app:<name>". These rules are before all other
// rules, so the rules of the settings file and of the config file win. All functions run on the event
// loop thread.
//
// The entry of an app has the keys below. The space is the number of the space in Mission Control.
//

#define APP_RULE_NEVER_TILE @"never_tile"
#define APP_RULE_SPACE      @"space"

void app_rules_load(NSDictionary *apps);
void app_rules_event_handled(enum event_type type);

NSDictionary *app_rules_all(void);
bool app_rules_is_never_tiled(NSString *app);
void app_rules_toggle_never_tile(NSString *app);
void app_rules_set(NSString *app, NSDictionary *entry);
void app_rules_revert(NSString *app, NSDictionary *entry);

#endif
