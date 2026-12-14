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

static bool rule_test_is_valid(const char *text)
{
    struct rule rule;
    bool result = rule_test_parse(text, &rule);
    rule_destroy(&rule);
    return result;
}

static bool rule_test_matches(const char *text, char *app, char *title)
{
    struct rule rule;
    struct application application = { .name = app };
    struct window window = { .application = &application };

    bool result = rule_test_parse(text, &rule) && window_manager_rule_matches_window(&rule, &window, title, "AXWindow", "AXStandardWindow");
    rule_destroy(&rule);
    return result;
}

static void rule_test_combine(const char *text, struct rule_effects *effects)
{
    struct rule rule;
    if (rule_test_parse(text, &rule)) rule_combine_effects(&rule.effects, effects);
    rule_destroy(&rule);
}

TEST_FUNC(rule_needs_a_filter_and_valid_values,
{
    TEST_CHECK(rule_test_is_valid("app=^Notes$|manage=off"), true);
    TEST_CHECK(rule_test_is_valid("title!=Settings|grid=4:4:1:1:2:2|opacity=0.5"), true);

    TEST_CHECK(rule_test_is_valid("manage=off"), false);
    TEST_CHECK(rule_test_is_valid("app=(|manage=off"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|manage=maybe"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|manage!=off"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|grid=4:4:1"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|opacity=1.5"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|scratchpad=recover"), false);
    TEST_CHECK(rule_test_is_valid("app=Notes|color=red"), false);
});

TEST_FUNC(rule_matches_when_all_filters_match,
{
    TEST_CHECK(rule_test_matches("app=^Notes$", "Notes", "List"), true);
    TEST_CHECK(rule_test_matches("app=^Notes$", "Notes Helper", "List"), false);
    TEST_CHECK(rule_test_matches("app=^Notes$|title=List", "Notes", "Settings"), false);
    TEST_CHECK(rule_test_matches("app=^Notes$|title!=Settings", "Notes", "List"), true);
    TEST_CHECK(rule_test_matches("app=^Notes$|title!=Settings", "Notes", "Settings"), false);
    TEST_CHECK(rule_test_matches("app!=^Notes$", "Mail", "List"), true);
    TEST_CHECK(rule_test_matches("app=Notes|subrole=AXDialog", "Notes", "List"), false);
});

TEST_FUNC(rule_effects_of_a_later_rule_win,
{
    struct rule_effects effects = {0};
    rule_test_combine("app=Notes|manage=off|sticky=on|opacity=0.5|grid=4:4:1:1:2:2", &effects);
    rule_test_combine("app=Notes|manage=on|sub-layer=above", &effects);

    TEST_CHECK(effects.manage, RULE_PROP_ON);
    TEST_CHECK(effects.layer, LAYER_ABOVE);

    // A property that the later rule does not have stays.
    TEST_CHECK(effects.sticky, RULE_PROP_ON);
    TEST_CHECK(effects.opacity == 0.5f, true);
    TEST_CHECK(effects.grid[4], 2);
});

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
