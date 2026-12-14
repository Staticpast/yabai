extern struct space_manager g_space_manager;
extern struct window_manager g_window_manager;

#define FILE_RULES_LABEL_KEY "label="

// NOTE: The rules of the settings file that yabai read last. Each rule that yabai added has the flag RULE_FROM_FILE.
static NSArray *g_file_rules;

// NOTE: The spaces at the time when yabai added the rules.
static NSArray *g_file_rules_spaces;

// NOTE: The problems of the rules. The user gets one message for each problem.
static NSMutableSet *g_file_rules_reported;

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
    NSString *text = [NSString stringWithFormat:@"config.toml: rule '%@': %s", label, reason];
    if ([g_file_rules_reported containsObject:text]) return;

    if (!g_file_rules_reported) g_file_rules_reported = [[NSMutableSet alloc] init];
    [g_file_rules_reported addObject:text];

    warn("yabai: settings file: rule '%s': %s\n", [label UTF8String], reason);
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
// NOTE: Applies the rules at these places to the windows that are open. A later rule wins, so a window that
// matches one of these rules gets the effects of all its rules.
//

static void file_rules_apply_to_open_windows(NSIndexSet *places)
{
    if (![places count]) return;

    table_for (struct window *window, g_window_manager.window, {
        if (!window->is_root) continue;

        char *title = window_title_ts(window);
        char *role = window_role_ts(window);
        char *subrole = window_subrole_ts(window);

        bool is_match = false;
        for (NSUInteger place = [places firstIndex]; !is_match && place != NSNotFound; place = [places indexGreaterThanIndex:place]) {
            is_match = window_manager_rule_matches_window(&g_window_manager.rules[place], window, title, role, subrole);
        }
        if (!is_match) continue;

        window_manager_apply_manage_rules_to_window(&g_space_manager, &g_window_manager, window, title, role, subrole, false);
        if (window_manager_is_window_eligible(window)) {
            window->is_eligible = true;
            window_manager_apply_rules_to_window(&g_space_manager, &g_window_manager, window, title, role, subrole, false);
        }
    })
}

//
// NOTE: Puts the rules in the list in place of the rules that yabai added before. Returns the places of the
// rules that are not in the old rules. A rule of the config file with the label of a file rule replaces it
// and does not have the flag, so it stays.
//

static NSIndexSet *file_rules_replace(NSArray *rules, NSArray *old_rules)
{
    for (int i = buf_len(g_window_manager.rules) - 1; i >= 0; --i) {
        if (rule_check_flag(&g_window_manager.rules[i], RULE_FROM_FILE)) rule_remove_by_index(i);
    }

    NSMutableIndexSet *new_places = [NSMutableIndexSet indexSet];
    int place = file_rules_first_place();
    int number = 0;

    for (NSArray *rule in rules) {
        ++number;
        NSString *label = file_rules_user_label(rule) ?: [NSString stringWithFormat:@RULE_LABEL_FILE "%d", number];
        if (!file_rules_add(rule, label, place)) continue;

        if (![old_rules containsObject:rule]) [new_places addIndex:place];
        ++place;
    }

    [g_file_rules_spaces release];
    g_file_rules_spaces = [space_list() retain];
    return new_places;
}

//
// NOTE: The rules are all rules of the settings file, at the start and after the user changes the file.
// A rule that is new or changed can apply also to the windows that are open. The effect of a rule that the
// user removed stays on the windows that are open.
//

void file_rules_load(NSArray *rules, bool applies_to_open_windows)
{
    [g_file_rules_reported removeAllObjects];

    NSIndexSet *new_places = file_rules_replace(rules, g_file_rules);
    if (applies_to_open_windows) file_rules_apply_to_open_windows(new_places);

    [g_file_rules release];
    g_file_rules = [rules copy];
}

//
// NOTE: The number of a space or a display is a place, and the rule command keeps the space or the display
// that has this place now. The value can start with "^".
//

static bool file_rules_has_place(NSArray *rule)
{
    for (NSString *part in rule) {
        const char *value = [part hasPrefix:@"space="] ? [part UTF8String] + 6 : [part hasPrefix:@"display="] ? [part UTF8String] + 8 : "";
        if (*value == '^') ++value;
        if (config_file_is_number((struct shell_word) { value, strlen(value) })) return true;
    }
    return false;
}

//
// NOTE: A space can get a new number, and a space that was not connected can come back. The windows that are
// open stay at their space.
//

void file_rules_event_handled(enum event_type type)
{
    if (!space_list_event_can_change(type)) return;

    bool has_place = false;
    for (NSArray *rule in g_file_rules) has_place |= file_rules_has_place(rule);
    if (has_place && ![space_list() isEqual:g_file_rules_spaces]) file_rules_replace(g_file_rules, g_file_rules);
}
