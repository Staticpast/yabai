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
