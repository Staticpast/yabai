#ifndef APP_RULES_H
#define APP_RULES_H

//
// NOTE: The rules for apps that the user selects in the settings window and the menu. The config file
// belongs to the user, so they are in the preferences of yabai. Each app has a yabai rule with the label
// "app:<name>". These rules are before the rules of the config file, so the config file wins. All functions
// run on the event loop thread.
//

#define APP_RULE_NEVER_TILE @"never_tile"
#define APP_RULE_SPACE      @"space"

void app_rules_begin(void);
void app_rules_event_handled(enum event_type type);

bool app_rules_is_never_tiled(NSString *app);
void app_rules_toggle_never_tile(NSString *app);
void app_rules_set(NSString *app, NSDictionary *entry);

#endif
