extern struct window_manager g_window_manager;

#define FILE_RULES_LABEL_KEY "label="

// NOTE: The rules of the settings file that yabai read last. Each rule that yabai added has the flag RULE_FROM_FILE.
static NSArray *g_file_rules;

NSString *file_rules_user_label(NSArray *rule)
{
    for (NSString *part in rule) {
        if ([part hasPrefix:@FILE_RULES_LABEL_KEY]) return [part substringFromIndex:strlen(FILE_RULES_LABEL_KEY)];
    }
    return nil;
}

const char *file_rules_label_problem(NSString *label)
{
    if (![label length])                                                     return "the label is empty";
    if ([label hasPrefix:@RULE_LABEL_APP] || [label hasPrefix:@RULE_LABEL_FILE]) return "a label cannot start with '" RULE_LABEL_APP "' or '" RULE_LABEL_FILE "'";
    return NULL;
}

//
// NOTE: The arguments of the rule command for a rule. A rule without a label from the user gets this label.
// Free the result, and not the texts in it.
//

static const char **file_rules_arguments(NSArray *rule, NSString *label)
{
    const char **arguments = malloc(sizeof(char *) * ([rule count] + 4));
    if (!arguments) return NULL;

    int count = 0;
    arguments[count++] = "rule";
    arguments[count++] = "--add";

    for (NSString *part in rule) arguments[count++] = [part UTF8String];
    if (!file_rules_user_label(rule)) arguments[count++] = [[@FILE_RULES_LABEL_KEY stringByAppendingString:label] UTF8String];
    arguments[count] = NULL;
    return arguments;
}

//
// NOTE: The rules for apps are first in the list, and the rules of the settings file are after them.
//

static int file_rules_first_place(void)
{
    int place = 0;
    while (place < buf_len(g_window_manager.rules) && g_window_manager.rules[place].label && strncmp(g_window_manager.rules[place].label, RULE_LABEL_APP, strlen(RULE_LABEL_APP)) == 0) ++place;
    return place;
}

static void file_rules_move_last_to(int place)
{
    int last = buf_len(g_window_manager.rules) - 1;
    if (place >= last) return;

    struct rule rule = g_window_manager.rules[last];
    memmove(g_window_manager.rules + place + 1, g_window_manager.rules + place, sizeof(struct rule) * (last - place));
    g_window_manager.rules[place] = rule;
}

static void file_rules_report(NSString *label, const char *reason)
{
    warn("yabai: settings file: rule '%s': %s\n", [label UTF8String], reason);
    NSString *text = [NSString stringWithFormat:@"config.toml: rule '%@': %s", label, reason];
    dispatch_async(dispatch_get_main_queue(), ^{ notify("configuration", "%s", [text UTF8String]); });
}

static bool file_rules_has_label(const char *label)
{
    for (int i = 0; i < buf_len(g_window_manager.rules); ++i) {
        if (g_window_manager.rules[i].label && string_equals(g_window_manager.rules[i].label, label)) return true;
    }
    return false;
}

//
// NOTE: Returns false and tells the user if the rule command does not accept the rule. The rule command
// keeps a rule with a key that this version does not have, and it gives a message about the key.
//

static bool file_rules_add(NSArray *rule, NSString *label, int place)
{
    // NOTE: A rule with the label of another rule replaces that rule.
    NSString *user_label = file_rules_user_label(rule);
    const char *problem = user_label ? file_rules_label_problem(user_label) : NULL;
    if (!problem && file_rules_has_label([label UTF8String])) problem = "another rule has this label";
    if (problem) {
        file_rules_report(label, problem);
        return false;
    }

    char response[MAXLEN] = {0};
    const char **arguments = file_rules_arguments(rule, label);
    if (!arguments) return false;

    command_run(arguments, response, sizeof(response));
    free(arguments);

    int last = buf_len(g_window_manager.rules) - 1;
    bool is_added = last >= 0 && g_window_manager.rules[last].label && string_equals(g_window_manager.rules[last].label, [label UTF8String]);
    bool has_message = response[0] == FAILURE_MESSAGE[0];

    if (is_added) {
        rule_set_flag(&g_window_manager.rules[last], RULE_FROM_FILE);
        file_rules_move_last_to(place);
    }
    if (has_message || !is_added) file_rules_report(label, has_message ? response + 1 : "the rule is not correct");
    return is_added;
}

//
// NOTE: The rules are all rules of the settings file, at the start and after the user changes the file.
// A rule that is new or changed can apply also to the windows that are open. The effect of a rule that the
// user removed stays on the windows that are open.
//
// A rule of the config file with the label of a file rule replaces it and does not have the flag, so it stays.
//

void file_rules_load(NSArray *rules, bool applies_to_open_windows)
{
    for (int i = buf_len(g_window_manager.rules) - 1; i >= 0; --i) {
        if (rule_check_flag(&g_window_manager.rules[i], RULE_FROM_FILE)) rule_remove_by_index(i);
    }

    NSMutableArray *new_labels = [NSMutableArray array];
    int place = file_rules_first_place();
    int number = 0;

    for (NSArray *rule in rules) {
        ++number;
        NSString *label = file_rules_user_label(rule) ?: [NSString stringWithFormat:@RULE_LABEL_FILE "%d", number];
        if (!file_rules_add(rule, label, place)) continue;

        ++place;
        if (![g_file_rules containsObject:rule]) [new_labels addObject:label];
    }

    if (applies_to_open_windows) {
        for (NSString *label in new_labels) rule_reapply_by_label((char *) [label UTF8String]);
    }

    [g_file_rules release];
    g_file_rules = [rules copy];
}
