#ifndef FILE_RULES_H
#define FILE_RULES_H

//
// NOTE: The rules of the settings file. A rule is a list of "<key>=<value>" texts, with the keys of the rule
// command. A rule without a label gets the label "file:<number>". These rules are after the rules for apps
// and before the rules of the config file, so the config file wins.
//
// The labels with the prefixes below are for yabai: "app:<name>" for an app and "file:<number>" for a rule
// of the settings file without a label.
//

#define RULE_LABEL_APP  "app:"
#define RULE_LABEL_FILE "file:"

// All threads. The label that the user gave to the rule, or nil.
NSString *file_rules_user_label(NSArray *rule);

// All threads. The reason why the user cannot use this label, or NULL.
const char *file_rules_label_problem(NSString *label);

// Event loop thread.
void file_rules_event_handled(enum event_type type);
void file_rules_load(NSArray *rules, bool applies_to_open_windows);

#endif
