#ifndef FILE_RULES_H
#define FILE_RULES_H

//
// NOTE: The rules of the settings file. A rule is a list of "<key>=<value>" texts, with the keys of the rule
// command. A rule without a label gets the label "file:<number>". These rules are after the rules for apps
// and before the rules of the config file, so the config file wins. All functions run on the event loop thread.
//

void file_rules_load(NSArray *rules, bool applies_to_open_windows);

#endif
