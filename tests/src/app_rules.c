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

static NSArray *app_rules_test_spaces(void)
{
    return @[ @{ @"uuid": @"one", @"sid": @7 } ];
}

TEST_FUNC(app_rules_stay_before_the_rules_of_the_config_file,
{
    @autoreleasepool {
        NSDictionary *entry = [NSDictionary dictionaryWithObject:@"one" forKey:APP_RULE_SPACE];
        NSArray *spaces = app_rules_test_spaces();

        app_rules_add(@"Notes", entry, spaces);
        test_add_rule("label=a|app=Notes");
        test_add_rule("label=b|app=Notes");

        app_rules_add(@"Notes", entry, spaces);
        TEST_CHECK(test_rule_order_is("app:Notes a b"), true);
        TEST_CHECK((int) g_window_manager.rules[0].effects.sid, 7);

        // The display of the space disconnects and connects.
        app_rules_add(@"Notes", entry, [NSArray array]);
        TEST_CHECK(test_rule_order_is("a b"), true);
        app_rules_add(@"Notes", entry, spaces);
        TEST_CHECK(test_rule_order_is("app:Notes a b"), true);

        while (rule_remove_by_index(0)) {}
    }
});
