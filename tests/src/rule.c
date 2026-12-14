//
// NOTE: The text has the arguments of "rule --add", and a "|" between them.
//

static bool rule_test_parse(const char *text, struct rule *rule)
{
    char message[256] = {0};
    snprintf(message, sizeof(message) - 1, "%s", text);
    for (char *at = message; *at; ++at) if (*at == '|') *at = '\0';

    char *cursor = message;
    memset(rule, 0, sizeof(struct rule));
    return parse_rule(NULL, &cursor, rule, get_token(&cursor));
}

static void rule_test_add(const char *text)
{
    struct rule rule;
    if (rule_test_parse(text, &rule)) rule_add(&rule);
}

static bool rule_test_order_is(const char *expected)
{
    char labels[128] = {0};
    for (int i = 0; i < buf_len(g_window_manager.rules); ++i) {
        if (i > 0) strlcat(labels, " ", sizeof(labels));
        strlcat(labels, g_window_manager.rules[i].label, sizeof(labels));
    }

    bool result = string_equals(labels, expected);
    if (!result) printf("got: %s\n", labels);
    return result;
}

static void rule_test_add_four(void)
{
    while (rule_remove_by_index(0)) {}
    rule_test_add("label=a|app=Notes");
    rule_test_add("label=b|app=Notes");
    rule_test_add("label=c|app=Notes");
    rule_test_add("label=d|app=Notes");
}

TEST_FUNC(rules_keep_their_order_when_one_is_removed,
{
    rule_test_add_four();
    TEST_CHECK(rule_remove_by_label("a"), true);
    TEST_CHECK(rule_test_order_is("b c d"), true);
    TEST_CHECK(rule_remove_by_index(1), true);
    TEST_CHECK(rule_test_order_is("b d"), true);
    TEST_CHECK(rule_remove_by_index(1), true);
    TEST_CHECK(rule_test_order_is("b"), true);

    TEST_CHECK(rule_remove_by_index(1), false);
    TEST_CHECK(rule_remove_by_index(-1), false);
    TEST_CHECK(rule_remove_by_label("a"), false);

    rule_test_add_four();
    rule_set_flag(&g_window_manager.rules[0], RULE_ONE_SHOT_REMOVE);
    rule_set_flag(&g_window_manager.rules[1], RULE_ONE_SHOT_REMOVE);
    rule_remove_used_one_shot_rules();
    TEST_CHECK(rule_test_order_is("c d"), true);

    while (rule_remove_by_index(0)) {}
});
