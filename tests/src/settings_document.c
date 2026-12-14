static bool settings_document_test_toml(enum setting setting, const char *value, const char *expected)
{
    char toml[64];
    bool result = settings_document_toml_from_value(setting, value, toml, sizeof(toml)) && string_equals(toml, expected);
    if (!result) printf("got: %s\n", toml);
    return result;
}

TEST_FUNC(settings_document_writes_each_setting_with_its_type,
{
    TEST_CHECK(settings_document_test_toml(SETTING_CENTERED, "on", "true"), true);
    TEST_CHECK(settings_document_test_toml(SETTING_CENTERED, "off", "false"), true);
    TEST_CHECK(settings_document_test_toml(SETTING_GAP, "10", "10"), true);
    TEST_CHECK(settings_document_test_toml(SETTING_SPLIT_RATIO, "0.50", "0.50"), true);
    TEST_CHECK(settings_document_test_toml(SETTING_LAYOUT, "bsp", "\"bsp\""), true);
    TEST_CHECK(settings_document_test_toml(SETTING_EXTERNAL_BAR, "all:40:0", "\"all:40:0\""), true);
    TEST_CHECK(settings_document_test_toml(SETTING_FEEDBACK_COLOR, "0xffd75f5f", "\"0xffd75f5f\""), true);

    // A choice is text, also if the value is "off".
    TEST_CHECK(settings_document_test_toml(SETTING_FOCUS_FOLLOWS_MOUSE, "off", "\"off\""), true);
    TEST_CHECK(settings_document_test_toml(SETTING_BALANCE, "on", "\"on\""), true);

    // The config file can have a value that is not a number in TOML.
    TEST_CHECK(settings_document_test_toml(SETTING_GAP, "06", "\"06\""), true);
    TEST_CHECK(settings_document_test_toml(SETTING_CENTERED, "yes", "\"yes\""), true);
});

TEST_FUNC(settings_document_reads_the_values_for_the_config_commands,
{
    @autoreleasepool {
        NSString *error = nil;
        NSMutableArray *problems = [NSMutableArray array];
        const char *text = "layout = \"stack\"\n"
                           "window_gap = 1_0\n"
                           "centered_layout = true\n"
                           "debug_output = false\n"
                           "auto_balance = false\n"
                           "split_ratio = 0.5\n"
                           "insert_feedback_color = 0xffd75f5f\n"
                           "windw_gap = 12\n"
                           "\n"
                           "[space.2]\n"
                           "layout = \"float\"\n"
                           "other = 1\n";

        NSDictionary *values = settings_document_of(text, &error, problems)[SETTINGS_DOCUMENT_SETTINGS];
        TEST_CHECK((int) [values count], 7);
        TEST_CHECK([values[@(SETTING_LAYOUT)] isEqualToString:@"stack"], true);
        TEST_CHECK([values[@(SETTING_GAP)] isEqualToString:@"10"], true);
        TEST_CHECK([values[@(SETTING_CENTERED)] isEqualToString:@"on"], true);
        TEST_CHECK([values[@(SETTING_DEBUG_OUTPUT)] isEqualToString:@"off"], true);
        TEST_CHECK([values[@(SETTING_BALANCE)] isEqualToString:@"off"], true);
        TEST_CHECK([values[@(SETTING_SPLIT_RATIO)] isEqualToString:@"0.5"], true);
        TEST_CHECK([values[@(SETTING_FEEDBACK_COLOR)] isEqualToString:@"0xffd75f5f"], true);
        TEST_CHECK(error == nil, true);

        // A key in the table of a space is not a setting for all spaces.
        NSArray *expected = (@[@"Line 8: 'windw_gap' is not a setting", @"Line 12: 'other' is not a setting of one space"]);
        TEST_CHECK([problems isEqual:expected], true);

        values = settings_document_of("layout = \"bsp\"\nwindow_gap = ten\n", &error, problems)[SETTINGS_DOCUMENT_SETTINGS];
        TEST_CHECK(values == nil, true);
        TEST_CHECK([error isEqualToString:@"Line 2: the value is not a string in quotes, a number, true or false"], true);
    }
});

TEST_FUNC(settings_document_reads_the_values_that_it_writes,
{
    @autoreleasepool {
        NSMutableDictionary *values = [NSMutableDictionary dictionary];
        for (int i = 0; i < SETTING_COUNT; ++i) {
            switch (settings_type[i]) {
            case SETTING_TYPE_TOGGLE:   values[@(i)] = i % 2 ? @"on" : @"off"; break;
            case SETTING_TYPE_INTEGER:  values[@(i)] = @"12";                  break;
            case SETTING_TYPE_FRACTION: values[@(i)] = @"0.76";                break;
            case SETTING_TYPE_TEXT:     values[@(i)] = @"off:40:0 \"x\"";      break;
            }
        }

        NSString *text = settings_document_text_with_values(settings_document_new_text(), values);
        TEST_CHECK([text hasPrefix:settings_document_new_text()], true);
        TEST_CHECK([text containsString:@"\nlayout = \"off:40:0 \\\"x\\\"\"\nwindow_gap = 12\n"], true);
        TEST_CHECK([settings_document_of([text UTF8String], NULL, nil)[SETTINGS_DOCUMENT_SETTINGS] isEqual:values], true);

        // A change keeps the comments and the order.
        NSString *changed = settings_document_text_with_values(@"# mine\nwindow_gap = 10 # gap\nlayout = \"bsp\"\n", @{ @(SETTING_GAP): @"8", @(SETTING_CENTERED): @"on" });
        TEST_CHECK([changed isEqualToString:@"# mine\nwindow_gap = 8 # gap\nlayout = \"bsp\"\ncentered_layout = true\n"], true);

        TEST_CHECK(settings_document_text_with_values(@"window_gap = ten\n", @{ @(SETTING_GAP): @"8" }) == nil, true);
    }
});

TEST_FUNC(settings_document_applies_only_the_values_that_changed,
{
    @autoreleasepool {
        NSDictionary *old_values = (@{ @(SETTING_LAYOUT): @"bsp", @(SETTING_GAP): @"10", @(SETTING_CENTERED): @"on" });
        NSDictionary *new_values = (@{ @(SETTING_LAYOUT): @"bsp", @(SETTING_GAP): @"12", @(SETTING_SPLIT_RATIO): @"0.5" });

        // A setting keeps its value if its key is not in the file anymore.
        NSDictionary *expected = (@{ @(SETTING_GAP): @"12", @(SETTING_SPLIT_RATIO): @"0.5" });
        TEST_CHECK([settings_document_value_changes(old_values, new_values) isEqual:expected], true);
        TEST_CHECK((int) [settings_document_value_changes(old_values, old_values) count], 0);
        TEST_CHECK([settings_document_value_changes(nil, old_values) isEqual:old_values], true);
    }
});

TEST_FUNC(settings_document_example_has_each_setting,
{
    @autoreleasepool {
        NSString *text = [NSString stringWithContentsOfFile:@"../examples/config.toml" encoding:NSUTF8StringEncoding error:nil];
        NSMutableArray *problems = [NSMutableArray array];
        NSString *error = nil;

        NSDictionary *document = text ? settings_document_of([text UTF8String], &error, problems) : nil;
        TEST_CHECK((int) [document[SETTINGS_DOCUMENT_SETTINGS] count], SETTING_COUNT);
        TEST_CHECK((int) [document[SETTINGS_DOCUMENT_SPACES] count], 1);
        TEST_CHECK((int) [document[SETTINGS_DOCUMENT_APPS] count], 1);
        TEST_CHECK((int) [document[SETTINGS_DOCUMENT_RULES] count], 1);
        TEST_CHECK((int) [document[SETTINGS_DOCUMENT_SHORTCUTS] count], 2);
        TEST_CHECK((int) [problems count], 0);
        TEST_CHECK(error == nil, true);
    }
});

TEST_FUNC(settings_document_reads_the_spaces_the_apps_the_rules_and_the_shortcuts,
{
    @autoreleasepool {
        NSMutableArray *problems = [NSMutableArray array];
        const char *text = "[space.2]\n"
                           "layout = \"float\"\n"
                           "window_gap = 4\n"
                           "[ space.\"3\" ]\n"
                           "centered_layout = true\n"
                           "split_ratio = 0.5\n"
                           "[space.0]\n"
                           "[[app]]\n"
                           "name = \"Calculator\"\n"
                           "tile = false\n"
                           "space = 2\n"
                           "[[app]]\n"
                           "name = 'Notes \"2\"'\n"
                           "tile = true\n"
                           "[[app]]\n"
                           "space = 0\n"
                           "[[rule]]\n"
                           "app = \"^(Bitwarden|NordVPN)$\"\n"
                           "\"title!\" = '^Vault'\n"
                           "manage = false\n"
                           "grid = \"4:4:1:1:2:2\"\n"
                           "[[rule]]\n"
                           "label = \"mail\"\n"
                           "space = 3\n"
                           "[shortcuts]\n"
                           "focus_left = \"ctrl-alt-left\"\n"
                           "wider = \"l\"\n"
                           "not_a_command = \"ctrl-a\"\n";

        NSDictionary *document = settings_document_of(text, NULL, problems);

        NSDictionary *spaces = (@{ @2: @{ @(SETTING_LAYOUT): @"float", @(SETTING_GAP): @"4" }, @3: @{ @(SETTING_CENTERED): @"on" } });
        TEST_CHECK([document[SETTINGS_DOCUMENT_SPACES] isEqual:spaces], true);

        // An app that tiles and has no space is in the list of the window.
        NSDictionary *apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }, @"Notes \"2\"": @{} });
        TEST_CHECK([document[SETTINGS_DOCUMENT_APPS] isEqual:apps], true);

        NSArray *rules = (@[ @[@"app=^(Bitwarden|NordVPN)$", @"title!=^Vault", @"manage=off", @"grid=4:4:1:1:2:2"], @[@"label=mail", @"space=3"] ]);
        TEST_CHECK([document[SETTINGS_DOCUMENT_RULES] isEqual:rules], true);

        NSDictionary *shortcuts = (@{ @"focus_left": @"ctrl-alt-left" });
        TEST_CHECK([document[SETTINGS_DOCUMENT_SHORTCUTS] isEqual:shortcuts], true);

        NSArray *expected = (@[ @"Line 7: 'space.0' is not a table of yabai",
                                @"Line 6: 'split_ratio' is not a setting of one space",
                                @"Line 16: 'space' is not correct for an app",
                                @"Line 27: 'wider' does not have a correct shortcut",
                                @"Line 28: 'not_a_command' is not a command with a shortcut",
                                @"Line 15: the app has no name" ]);
        TEST_CHECK([problems isEqual:expected], true);
        if (![problems isEqual:expected]) printf("got: %s\n", [[problems description] UTF8String]);

        // A change to an app goes to one table, so the window does not write to this file.
        NSString *error = nil;
        TEST_CHECK(settings_document_of("[[app]]\nname = \"Notes\"\n[[app]]\nname = \"Mail\"\n[[app]]\nname = \"Notes\"\ntile = false\n", &error, nil) == nil, true);
        TEST_CHECK([error isEqualToString:@"Line 5: the app 'Notes' is in the file two times"], true);
    }
});

TEST_FUNC(settings_document_changes_the_settings_of_one_space,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n";

        text = settings_document_text_with_space_values(text, 2, @{ @(SETTING_LAYOUT): @"float" });
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"float\"\n"], true);

        text = settings_document_text_with_space_values(text, 3, (@{ @(SETTING_GAP): @"4", @(SETTING_CENTERED): @"on" }));
        text = settings_document_text_with_space_values(text, 2, (@{ @(SETTING_LAYOUT): @"stack", @(SETTING_GAP): @"0" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"stack\"\nwindow_gap = 0\n\n[space.3]\nwindow_gap = 4\ncentered_layout = true\n"], true);

        // A setting for all spaces goes before the tables.
        text = settings_document_text_with_values(text, @{ @(SETTING_GAP): @"10" });
        TEST_CHECK([text hasPrefix:@"layout = \"bsp\"\nwindow_gap = 10\n\n[space.2]\n"], true);

        text = settings_document_text_without_space(text, 2);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\nwindow_gap = 10\n\n[space.3]\nwindow_gap = 4\ncentered_layout = true\n"], true);
        TEST_CHECK([settings_document_text_without_space(text, 2) isEqualToString:text], true);
        TEST_CHECK([settings_document_text_without_space(text, 3) isEqualToString:@"layout = \"bsp\"\nwindow_gap = 10\n"], true);

        TEST_CHECK(settings_document_text_with_space_values(@"layout = bsp\n", 2, @{ @(SETTING_GAP): @"4" }) == nil, true);
    }
});

TEST_FUNC(settings_document_changes_an_app,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n";

        text = settings_document_text_with_app(text, @"Calculator", @{ APP_RULE_NEVER_TILE: @YES });
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\ntile = false\n"], true);

        text = settings_document_text_with_app(text, @"Notes \"2\"", @{ APP_RULE_SPACE: @3 });
        text = settings_document_text_with_app(text, @"Calculator", (@{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\ntile = false\nspace = 2\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);

        // The window can have an app that tiles and has no space.
        text = settings_document_text_with_app(text, @"Calculator", @{});
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);

        NSDictionary *apps = (@{ @"Calculator": @{}, @"Notes \"2\"": @{ APP_RULE_SPACE: @3 } });
        TEST_CHECK([settings_document_of([text UTF8String], NULL, nil)[SETTINGS_DOCUMENT_APPS] isEqual:apps], true);

        text = settings_document_text_with_app(text, @"Calculator", nil);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);
        text = settings_document_text_with_app(text, @"Notes \"2\"", nil);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n"], true);
    }
});

TEST_FUNC(settings_document_changes_the_shortcuts,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n";

        text = settings_document_text_with_shortcuts(text, (@{ @"focus_left": @"ctrl-alt-left", @"wider": @"ctrl-alt-l" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n[shortcuts]\nfocus_left = \"ctrl-alt-left\"\nwider = \"ctrl-alt-l\"\n"], true);

        // The text loses the shortcuts that are not in the list.
        text = settings_document_text_with_shortcuts(text, (@{ @"wider": @"ctrl-alt-p", @"focus_right": @"ctrl-alt-right" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n[shortcuts]\nwider = \"ctrl-alt-p\"\nfocus_right = \"ctrl-alt-right\"\n"], true);

        text = settings_document_text_with_shortcuts(text, @{});
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n"], true);
        TEST_CHECK([settings_document_text_with_shortcuts(text, @{}) isEqualToString:text], true);

        // A line of the user that is not a correct shortcut stays until the user gives a shortcut to the command.
        text = @"[shortcuts]\nwider = \"alt-foo\"\nrotate = 4\nnarrower = \"alt-j\"\n";
        TEST_CHECK([settings_document_text_with_shortcuts(text, @{}) isEqualToString:@"[shortcuts]\nwider = \"alt-foo\"\nrotate = 4\n"], true);
        TEST_CHECK([settings_document_text_with_shortcuts(text, @{ @"wider": @"alt-l" }) isEqualToString:@"[shortcuts]\nwider = \"alt-l\"\nrotate = 4\n"], true);
    }
});

TEST_FUNC(settings_document_finds_the_parts_that_changed,
{
    @autoreleasepool {
        NSDictionary *old_document = settings_document_of("layout = \"bsp\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n[space.3]\nlayout = \"stack\"\n[[app]]\nname = \"Notes\"\ntile = false\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        TEST_CHECK((int) [settings_document_changes(old_document, old_document) count], 0);
        TEST_CHECK((int) [settings_document_changes(old_document, settings_document_of("layout = \"bsp\" # all\n\n[space.2]\nwindow_gap = 4\nlayout = \"float\"\n[space.3]\nlayout = \"stack\"\n[[app]]\ntile = false\nname = \"Notes\"\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil)) count], 0);

        // The space 3 has no settings anymore, and the space 2 has a new value.
        NSDictionary *new_document = settings_document_of("layout = \"bsp\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 6\n[[app]]\nname = \"Notes\"\ntile = false\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        NSDictionary *changes = settings_document_changes(old_document, new_document);
        NSDictionary *expected = (@{ SETTINGS_DOCUMENT_SPACES: @{ @2: @{ @(SETTING_LAYOUT): @"float", @(SETTING_GAP): @"6" } }, SETTINGS_DOCUMENT_SPACE_CHANGES: @{ @2: @{ @(SETTING_GAP): @"6" } } });
        TEST_CHECK([changes isEqual:expected], true);

        // A part that is empty now is a change.
        new_document = settings_document_of("layout = \"stack\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n[space.3]\nlayout = \"stack\"\n[[rule]]\napp = \"Mail\"\nmanage = false\n", NULL, nil);
        changes = settings_document_changes(old_document, new_document);
        expected = (@{ SETTINGS_DOCUMENT_SETTINGS: @{ @(SETTING_LAYOUT): @"stack" }, SETTINGS_DOCUMENT_APPS: @{}, SETTINGS_DOCUMENT_RULES: @[ @[@"app=Mail", @"manage=off"] ], SETTINGS_DOCUMENT_SHORTCUTS: @{} });
        TEST_CHECK([changes isEqual:expected], true);
    }
});
