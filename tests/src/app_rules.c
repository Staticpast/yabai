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
    return @[ @{ @"index": @2, @"sid": @7 } ];
}

TEST_FUNC(app_rules_stay_before_the_rules_of_the_config_file,
{
    @autoreleasepool {
        NSDictionary *entry = [NSDictionary dictionaryWithObject:@2 forKey:APP_RULE_SPACE];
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

TEST_FUNC(file_rules_stay_between_the_rules_for_apps_and_the_rules_of_the_config_file,
{
    @autoreleasepool {
        NSDictionary *entry = [NSDictionary dictionaryWithObject:@2 forKey:APP_RULE_SPACE];
        app_rules_add(@"Notes", entry, app_rules_test_spaces());
        test_add_rule("label=a|app=Notes");

        // A rule with a pattern that is longer than a normal message.
        NSString *pattern = [@"app=^(" stringByAppendingString:[[@"" stringByPaddingToLength:599 withString:@"Mail|" startingAtIndex:0] stringByAppendingString:@")$"]];
        NSArray *rules = (@[ @[@"app=^Mail$", @"manage=off"], @[@"label=mine", @"app!=^Notes$", @"title=^Draft"], @[pattern, @"manage=on"] ]);

        file_rules_load(rules, true);
        TEST_CHECK(test_rule_order_is("app:Notes file:1 mine file:3 a"), true);
        TEST_CHECK(g_window_manager.rules[1].effects.manage == RULE_PROP_OFF, true);
        TEST_CHECK(rule_check_flag(&g_window_manager.rules[2], RULE_APP_EXCLUDE), true);
        TEST_CHECK((int) strlen(g_window_manager.rules[3].app), (int) [pattern length] - 4);

        // The rule with an error is not in the list, and the other rules keep their labels.
        rules = (@[ @[@"app=^Mail$", @"manage=maybe"], @[@"app=^Safari$", @"manage=off"] ]);
        file_rules_load(rules, true);
        TEST_CHECK(test_rule_order_is("app:Notes file:2 a"), true);

        // The rule command keeps a rule with a key that this version does not have. The rule stays at its place.
        rules = (@[ @[@"app=^Mail$", @"opacity=0.5", @"manage=off"], @[@"app=^Safari$"] ]);
        file_rules_load(rules, true);
        TEST_CHECK(test_rule_order_is("app:Notes file:1 file:2 a"), true);
        TEST_CHECK(g_window_manager.rules[1].effects.manage == RULE_PROP_OFF, true);

        // A rule does not replace a rule with the same label, and the labels of yabai are not for the user.
        rules = (@[ @[@"label=mine", @"app=^Mail$"], @[@"label=mine", @"app=^Safari$"], @[@"label=a", @"app=^Safari$"], @[@"label=app:Notes", @"app=^Safari$"], @[@"label=file:9", @"app=^Safari$"], @[@"label=", @"app=^Safari$"], @[@"app=^Music$"] ]);
        file_rules_load(rules, true);
        TEST_CHECK(test_rule_order_is("app:Notes mine file:7 a"), true);
        TEST_CHECK(string_equals(g_window_manager.rules[1].app, "^Mail$"), true);
        TEST_CHECK(string_equals(g_window_manager.rules[3].app, "Notes"), true);

        // The config file runs after the start. Its rule with the label of a file rule replaces it and stays.
        rules = (@[ @[@"label=mine", @"app=^Mail$"], @[@"app=^Music$"] ]);
        file_rules_load(rules, true);
        test_add_rule("label=mine|app=Safari");
        TEST_CHECK(test_rule_order_is("app:Notes file:2 a mine"), true);
        file_rules_load(rules, true);
        TEST_CHECK(test_rule_order_is("app:Notes file:2 a mine"), true);
        TEST_CHECK(string_equals(g_window_manager.rules[3].app, "Safari"), true);

        file_rules_load(@[], true);
        TEST_CHECK(test_rule_order_is("app:Notes a mine"), true);

        while (rule_remove_by_index(0)) {}
    }
});

//
// NOTE: Returns true if the window of Mail floats after yabai loads the rule. The flag of the window stops
// yabai before it puts the window in the layout.
//

static bool file_rules_test_floats(const char *config_rule, NSString *file_rule)
{
    struct application application = { .name = "Mail" };
    struct window window = { .id = 9, .application = &application, .is_root = true, .role = kAXWindowRole, .subrole = kAXStandardWindowSubrole };
    uint32_t wid = window.id;
    window_set_flag(&window, WINDOW_STICKY);

    struct table windows = g_window_manager.window;
    struct table managed_windows = g_window_manager.managed_window;
    table_init(&g_window_manager.window, 4, hash_wm, compare_wm);
    table_init(&g_window_manager.managed_window, 4, hash_wm, compare_wm);
    table_add(&g_window_manager.window, &wid, &window);

    if (config_rule) test_add_rule(config_rule);
    file_rules_load(@[ [file_rule componentsSeparatedByString:@"|"] ], true);

    file_rules_load(@[], true);
    while (rule_remove_by_index(0)) {}
    table_free(&g_window_manager.window);
    table_free(&g_window_manager.managed_window);
    g_window_manager.window = windows;
    g_window_manager.managed_window = managed_windows;
    return window_check_flag(&window, WINDOW_FLOAT);
}

TEST_FUNC(file_rules_do_not_win_over_the_config_file_on_open_windows,
{
    @autoreleasepool {
        TEST_CHECK(file_rules_test_floats(NULL, @"app=^Mail$|manage=off"), true);
        TEST_CHECK(file_rules_test_floats("app=^Notes$|manage=on", @"app=^Mail$|manage=off"), true);
        TEST_CHECK(file_rules_test_floats("app=^Mail$|manage=on", @"app=^Mail$|manage=off"), false);

        // A window that does not match the rule of the file does not change.
        TEST_CHECK(file_rules_test_floats("app=^Mail$|manage=off", @"app=^Notes$|manage=off"), false);
    }
});

TEST_FUNC(file_rules_know_the_rules_that_follow_the_number_of_a_space,
{
    @autoreleasepool {
        TEST_CHECK(file_rules_has_place([@"app=^Mail$|space=2" componentsSeparatedByString:@"|"]), true);
        TEST_CHECK(file_rules_has_place([@"app=^Mail$|space=^12" componentsSeparatedByString:@"|"]), true);
        TEST_CHECK(file_rules_has_place([@"app=^Mail$|display=1" componentsSeparatedByString:@"|"]), true);
        TEST_CHECK(file_rules_has_place([@"app=^Mail$|space=recent" componentsSeparatedByString:@"|"]), false);
        TEST_CHECK(file_rules_has_place([@"app=^Mail$|manage=off" componentsSeparatedByString:@"|"]), false);

        // Yabai adds the rules again, and the place in the list stays.
        NSArray *rules = [NSArray arrayWithObject:[@"app=^Mail$|manage=off" componentsSeparatedByString:@"|"]];
        test_add_rule("label=a|app=Notes");
        file_rules_load(rules, false);
        TEST_CHECK((int) [file_rules_replace(rules, rules) count], 0);
        TEST_CHECK(test_rule_order_is("file:1 a"), true);

        file_rules_load([NSArray array], false);
        while (rule_remove_by_index(0)) {}
    }
});

TEST_FUNC(space_settings_gives_a_space_the_settings_of_its_number,
{
    // The space has no value from the settings file.
    TEST_CHECK(space_settings_step_for(@"float", nil, false, false, false), SPACE_SETTINGS_APPLY);
    TEST_CHECK(space_settings_step_for(nil, nil, false, false, false), SPACE_SETTINGS_KEEP);

    // The config file or a command gave a value to the space, and it wins.
    TEST_CHECK(space_settings_step_for(@"float", nil, false, true, false), SPACE_SETTINGS_KEEP);
    TEST_CHECK(space_settings_step_for(nil, nil, false, true, false), SPACE_SETTINGS_KEEP);

    // The user changed the value in the settings file.
    TEST_CHECK(space_settings_step_for(@"float", nil, false, true, true), SPACE_SETTINGS_APPLY);
    TEST_CHECK(space_settings_step_for(@"float", @"float", true, true, false), SPACE_SETTINGS_KEEP);
    TEST_CHECK(space_settings_step_for(@"stack", @"float", true, true, false), SPACE_SETTINGS_APPLY);

    // The number of the space has no settings anymore, or the space has a new number.
    TEST_CHECK(space_settings_step_for(nil, @"float", true, true, false), SPACE_SETTINGS_CLEAR);
});

