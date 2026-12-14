static bool app_rules_test_pattern_matches(const char *app, const char *name)
{
    char pattern[MAXLEN];
    regex_t regex;
    if (!app_rules_pattern(app, pattern, sizeof(pattern))) return false;
    if (regcomp(&regex, pattern, REG_EXTENDED) != 0) return false;

    bool result = regex_match(true, &regex, name) == REGEX_MATCH_YES;
    regfree(&regex);
    return result;
}

TEST_FUNC(app_rules_pattern_matches_only_the_name,
{
    TEST_CHECK(app_rules_test_pattern_matches("Notes", "Notes"), true);
    TEST_CHECK(app_rules_test_pattern_matches("Notes", "Notes Helper"), false);
    TEST_CHECK(app_rules_test_pattern_matches("a.b", "aXb"), false);

    const char *special = "A\\B (1) [2] {3} ^$.*+?|";
    TEST_CHECK(app_rules_test_pattern_matches(special, special), true);

    char pattern[6];
    TEST_CHECK(app_rules_pattern("Notes", pattern, sizeof(pattern)), false);
});

static struct rule app_rules_test_rule(const char *app, uint64_t sid)
{
    struct rule rule;
    app_rules_make(app, false, sid, &rule);
    return rule;
}

TEST_FUNC(app_rules_stay_before_the_rules_of_the_config_file,
{
    struct rule *rules = g_window_manager.rules;
    g_window_manager.rules = NULL;

    struct rule config = {0};
    config.app = string_copy("^Notes$");
    rule_add(&config);

    struct rule notes = app_rules_test_rule("Notes", 3);
    struct rule music = app_rules_test_rule("Music", 4);
    app_rules_put(&notes);
    app_rules_put(&music);
    TEST_CHECK(buf_len(g_window_manager.rules), 3);
    TEST_CHECK(g_window_manager.rules[2].label == NULL, true);

    // The space has a new number, for example after the user connects a display.
    notes = app_rules_test_rule("Notes", 5);
    app_rules_put(&notes);
    TEST_CHECK(buf_len(g_window_manager.rules), 3);
    TEST_CHECK(g_window_manager.rules[2].label == NULL, true);
    TEST_CHECK(string_equals(g_window_manager.rules[1].label, "app:Notes"), true);
    TEST_CHECK((int) g_window_manager.rules[1].effects.sid, 5);

    buf_free(g_window_manager.rules);
    g_window_manager.rules = rules;
});
