static bool settings_file_test_toml(enum setting setting, const char *value, const char *expected)
{
    char toml[64];
    bool result = settings_file_toml_from_value(setting, value, toml, sizeof(toml)) && string_equals(toml, expected);
    if (!result) printf("got: %s\n", toml);
    return result;
}

TEST_FUNC(settings_file_writes_each_setting_with_its_type,
{
    TEST_CHECK(settings_file_test_toml(SETTING_CENTERED, "on", "true"), true);
    TEST_CHECK(settings_file_test_toml(SETTING_CENTERED, "off", "false"), true);
    TEST_CHECK(settings_file_test_toml(SETTING_GAP, "10", "10"), true);
    TEST_CHECK(settings_file_test_toml(SETTING_SPLIT_RATIO, "0.50", "0.50"), true);
    TEST_CHECK(settings_file_test_toml(SETTING_LAYOUT, "bsp", "\"bsp\""), true);
    TEST_CHECK(settings_file_test_toml(SETTING_EXTERNAL_BAR, "all:40:0", "\"all:40:0\""), true);
    TEST_CHECK(settings_file_test_toml(SETTING_FEEDBACK_COLOR, "0xffd75f5f", "\"0xffd75f5f\""), true);

    // A choice is text, also if the value is "off".
    TEST_CHECK(settings_file_test_toml(SETTING_FOCUS_FOLLOWS_MOUSE, "off", "\"off\""), true);
    TEST_CHECK(settings_file_test_toml(SETTING_BALANCE, "on", "\"on\""), true);

    // The config file can have a value that is not a number in TOML.
    TEST_CHECK(settings_file_test_toml(SETTING_GAP, "06", "\"06\""), true);
    TEST_CHECK(settings_file_test_toml(SETTING_CENTERED, "yes", "\"yes\""), true);
});

TEST_FUNC(settings_file_reads_the_values_for_the_config_commands,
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

        NSDictionary *values = settings_file_document_of(text, &error, problems)[SETTINGS_FILE_SETTINGS];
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

        values = settings_file_document_of("layout = \"bsp\"\nwindow_gap = ten\n", &error, problems)[SETTINGS_FILE_SETTINGS];
        TEST_CHECK(values == nil, true);
        TEST_CHECK([error isEqualToString:@"Line 2: the value is not a string in quotes, a number, true or false"], true);
    }
});

TEST_FUNC(settings_file_reads_the_values_that_it_writes,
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

        NSString *text = settings_file_text_with_values(settings_file_new_text(), values);
        TEST_CHECK([text hasPrefix:settings_file_new_text()], true);
        TEST_CHECK([text containsString:@"\nlayout = \"off:40:0 \\\"x\\\"\"\nwindow_gap = 12\n"], true);
        TEST_CHECK([settings_file_document_of([text UTF8String], NULL, nil)[SETTINGS_FILE_SETTINGS] isEqual:values], true);

        // A change keeps the comments and the order.
        NSString *changed = settings_file_text_with_values(@"# mine\nwindow_gap = 10 # gap\nlayout = \"bsp\"\n", @{ @(SETTING_GAP): @"8", @(SETTING_CENTERED): @"on" });
        TEST_CHECK([changed isEqualToString:@"# mine\nwindow_gap = 8 # gap\nlayout = \"bsp\"\ncentered_layout = true\n"], true);

        TEST_CHECK(settings_file_text_with_values(@"window_gap = ten\n", @{ @(SETTING_GAP): @"8" }) == nil, true);
    }
});

TEST_FUNC(settings_file_takes_the_settings_of_an_older_version,
{
    @autoreleasepool {
        NSDictionary *saved = (@{ @"centered_column_width": @"1700", @"centered_height": @"0.76", @"centered_layout": @"off", @"layout": @"bsp", @"not_a_setting": @"1", @"window_gap": @10 });

        // The file wins over the preferences.
        NSDictionary *values = settings_file_values_from_saved(saved, @{ @(SETTING_LAYOUT): @"stack" });
        TEST_CHECK((int) [values count], 3);
        TEST_CHECK([values[@(SETTING_COLUMN_WIDTH)] isEqualToString:@"1700"], true);
        TEST_CHECK(values[@(SETTING_LAYOUT)] == nil, true);

        NSString *text = settings_file_text_with_values(@"layout = \"stack\"\n", values);
        TEST_CHECK([text isEqualToString:@"layout = \"stack\"\ncentered_layout = false\ncentered_column_width = 1700\ncentered_height = 0.76\n"], true);
    }
});

TEST_FUNC(settings_file_applies_only_the_values_that_changed,
{
    @autoreleasepool {
        NSDictionary *old_values = (@{ @(SETTING_LAYOUT): @"bsp", @(SETTING_GAP): @"10", @(SETTING_CENTERED): @"on" });
        NSDictionary *new_values = (@{ @(SETTING_LAYOUT): @"bsp", @(SETTING_GAP): @"12", @(SETTING_SPLIT_RATIO): @"0.5" });

        // A setting keeps its value if its key is not in the file anymore.
        NSDictionary *expected = (@{ @(SETTING_GAP): @"12", @(SETTING_SPLIT_RATIO): @"0.5" });
        TEST_CHECK([settings_file_changes(old_values, new_values) isEqual:expected], true);
        TEST_CHECK((int) [settings_file_changes(old_values, old_values) count], 0);
        TEST_CHECK([settings_file_changes(nil, old_values) isEqual:old_values], true);
    }
});

TEST_FUNC(settings_file_takes_the_plain_commands_of_the_config_file,
{
    @autoreleasepool {
        const char *text = "#!/bin/bash\n"
                           "yabai -m config layout stack\n"
                           "yabai -m config top_padding    10\n"
                           "yabai -m config mouse_follows_focus off\n"
                           "yabai -m config split_ratio 0.50\n"
                           "yabai -m config window_gap $gap\n"
                           "yabai -m config --space 2 layout float\n"
                           "# yabai -m config window_shadow on\n"
                           "yabai -m rule --add app=\"^Mail$\" manage=off\n";

        char *new_text = NULL;
        NSDictionary *values = settings_file_values_in_config_text(text, NULL, &new_text);
        NSDictionary *expected = (@{ @(SETTING_LAYOUT): @"stack", @(SETTING_TOP_PADDING): @"10", @(SETTING_MOUSE_FOLLOWS_FOCUS): @"off", @(SETTING_SPLIT_RATIO): @"0.50" });
        TEST_CHECK([values isEqual:expected], true);
        TEST_CHECK(string_equals(new_text, "#!/bin/bash\nyabai -m config window_gap $gap\nyabai -m config --space 2 layout float\n# yabai -m config window_shadow on\nyabai -m rule --add app=\"^Mail$\" manage=off\n"), true);
        free(new_text);

        TEST_CHECK(settings_mask(values), (1u << SETTING_LAYOUT) | (1u << SETTING_TOP_PADDING) | (1u << SETTING_MOUSE_FOLLOWS_FOCUS) | (1u << SETTING_SPLIT_RATIO));
        struct settings_file_movable movable = settings_file_count_movable(@(text));
        TEST_CHECK(movable.settings, 5);
        TEST_CHECK(movable.rules, 1);
        TEST_CHECK(settings_file_count_movable(@"yabai -m rule --add app=\"^Mail$\" manage=off\n").settings, 0);
        TEST_CHECK(settings_file_count_movable(nil).settings, 0);
        TEST_CHECK(settings_file_find_movable(@"yabai -m config layout $layout\n") == nil, true);

        // The offer and the move have the same result.
        NSDictionary *found = settings_file_find_movable(@(text));
        TEST_CHECK([found[SETTINGS_FILE_SETTINGS] isEqual:expected], true);
        TEST_CHECK([found[SETTINGS_FILE_SPACES] isEqual:(@{ @2: @{ @(SETTING_LAYOUT): @"float" } })], true);
        TEST_CHECK([found[SETTINGS_FILE_NEW_CONFIG_TEXT] isEqualToString:@"#!/bin/bash\nyabai -m config window_gap $gap\n# yabai -m config window_shadow on\n"], true);

        NSString *file = settings_file_text_with_values(@"", values);
        TEST_CHECK([file isEqualToString:@"layout = \"stack\"\ntop_padding = 10\nsplit_ratio = 0.50\nmouse_follows_focus = false\n"], true);

        // The commands for one space move to the table of the space. A space has only some of the settings.
        // A label can be each space, so the option of that command stays for each space.
        const char *for_spaces = "yabai -m config layout bsp\n"
                                 "yabai -m config --space 2 layout float window_gap 4\n"
                                 "yabai -m config --space 3 mouse_follows_focus on\n"
                                 "yabai -m config --space 5 top_padding 20\n"
                                 "yabai -m config --space code bottom_padding 9\n";

        NSDictionary *spaces = settings_file_space_values_in_config_text(for_spaces, &new_text);
        NSDictionary *expected_spaces = (@{ @2: @{ @(SETTING_LAYOUT): @"float", @(SETTING_GAP): @"4" }, @5: @{ @(SETTING_TOP_PADDING): @"20" } });
        TEST_CHECK([spaces isEqual:expected_spaces], true);
        TEST_CHECK(string_equals(new_text, "yabai -m config layout bsp\nyabai -m config --space 3 mouse_follows_focus on\nyabai -m config --space code bottom_padding 9\n"), true);
        free(new_text);

        // The count has the option for all spaces and the three options for one space.
        TEST_CHECK(settings_file_count_movable(@(for_spaces)).settings, 4);
        TEST_CHECK(settings_file_count_movable(@"yabai -m config --space 2 layout float\nyabai -m config --space code layout stack\n").settings, 0);

        new_text = "";
        TEST_CHECK((int) [settings_file_space_values_in_config_text("yabai -m config layout bsp\n", &new_text) count], 0);
        TEST_CHECK(new_text == NULL, true);

        file = settings_file_text_with_space_values(@"layout = \"bsp\"\n", 2, spaces[@2]);
        TEST_CHECK([file isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n"], true);
    }
});

TEST_FUNC(settings_file_example_has_each_setting,
{
    @autoreleasepool {
        NSString *text = [NSString stringWithContentsOfFile:@"../examples/config.toml" encoding:NSUTF8StringEncoding error:nil];
        NSMutableArray *problems = [NSMutableArray array];
        NSString *error = nil;

        NSDictionary *document = text ? settings_file_document_of([text UTF8String], &error, problems) : nil;
        TEST_CHECK((int) [document[SETTINGS_FILE_SETTINGS] count], SETTING_COUNT);
        TEST_CHECK((int) [document[SETTINGS_FILE_SPACES] count], 1);
        TEST_CHECK((int) [document[SETTINGS_FILE_APPS] count], 1);
        TEST_CHECK((int) [document[SETTINGS_FILE_RULES] count], 1);
        TEST_CHECK((int) [document[SETTINGS_FILE_SHORTCUTS] count], 2);
        TEST_CHECK((int) [problems count], 0);
        TEST_CHECK(error == nil, true);
    }
});

TEST_FUNC(settings_file_reads_the_spaces_the_apps_the_rules_and_the_shortcuts,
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

        NSDictionary *document = settings_file_document_of(text, NULL, problems);

        NSDictionary *spaces = (@{ @2: @{ @(SETTING_LAYOUT): @"float", @(SETTING_GAP): @"4" }, @3: @{ @(SETTING_CENTERED): @"on" } });
        TEST_CHECK([document[SETTINGS_FILE_SPACES] isEqual:spaces], true);

        // An app that tiles and has no space is in the list of the window.
        NSDictionary *apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }, @"Notes \"2\"": @{} });
        TEST_CHECK([document[SETTINGS_FILE_APPS] isEqual:apps], true);

        NSArray *rules = (@[ @[@"app=^(Bitwarden|NordVPN)$", @"title!=^Vault", @"manage=off", @"grid=4:4:1:1:2:2"], @[@"label=mail", @"space=3"] ]);
        TEST_CHECK([document[SETTINGS_FILE_RULES] isEqual:rules], true);

        NSDictionary *shortcuts = (@{ @"focus_left": @"ctrl-alt-left" });
        TEST_CHECK([document[SETTINGS_FILE_SHORTCUTS] isEqual:shortcuts], true);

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
        TEST_CHECK(settings_file_document_of("[[app]]\nname = \"Notes\"\n[[app]]\nname = \"Mail\"\n[[app]]\nname = \"Notes\"\ntile = false\n", &error, nil) == nil, true);
        TEST_CHECK([error isEqualToString:@"Line 5: the app 'Notes' is in the file two times"], true);
    }
});

TEST_FUNC(settings_file_changes_the_settings_of_one_space,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n";

        text = settings_file_text_with_space_values(text, 2, @{ @(SETTING_LAYOUT): @"float" });
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"float\"\n"], true);

        text = settings_file_text_with_space_values(text, 3, (@{ @(SETTING_GAP): @"4", @(SETTING_CENTERED): @"on" }));
        text = settings_file_text_with_space_values(text, 2, (@{ @(SETTING_LAYOUT): @"stack", @(SETTING_GAP): @"0" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"stack\"\nwindow_gap = 0\n\n[space.3]\nwindow_gap = 4\ncentered_layout = true\n"], true);

        // A setting for all spaces goes before the tables.
        text = settings_file_text_with_values(text, @{ @(SETTING_GAP): @"10" });
        TEST_CHECK([text hasPrefix:@"layout = \"bsp\"\nwindow_gap = 10\n\n[space.2]\n"], true);

        text = settings_file_text_without_space(text, 2);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\nwindow_gap = 10\n\n[space.3]\nwindow_gap = 4\ncentered_layout = true\n"], true);
        TEST_CHECK([settings_file_text_without_space(text, 2) isEqualToString:text], true);
        TEST_CHECK([settings_file_text_without_space(text, 3) isEqualToString:@"layout = \"bsp\"\nwindow_gap = 10\n"], true);

        TEST_CHECK(settings_file_text_with_space_values(@"layout = bsp\n", 2, @{ @(SETTING_GAP): @"4" }) == nil, true);
    }
});

TEST_FUNC(settings_file_changes_an_app,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n";

        text = settings_file_text_with_app(text, @"Calculator", @{ APP_RULE_NEVER_TILE: @YES });
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\ntile = false\n"], true);

        text = settings_file_text_with_app(text, @"Notes \"2\"", @{ APP_RULE_SPACE: @3 });
        text = settings_file_text_with_app(text, @"Calculator", (@{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\ntile = false\nspace = 2\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);

        // The window can have an app that tiles and has no space.
        text = settings_file_text_with_app(text, @"Calculator", @{});
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Calculator\"\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);

        NSDictionary *apps = (@{ @"Calculator": @{}, @"Notes \"2\"": @{ APP_RULE_SPACE: @3 } });
        TEST_CHECK([settings_file_document_of([text UTF8String], NULL, nil)[SETTINGS_FILE_APPS] isEqual:apps], true);

        text = settings_file_text_with_app(text, @"Calculator", nil);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[app]]\nname = \"Notes \\\"2\\\"\"\nspace = 3\n"], true);
        text = settings_file_text_with_app(text, @"Notes \"2\"", nil);
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n"], true);
    }
});

TEST_FUNC(settings_file_changes_the_shortcuts,
{
    @autoreleasepool {
        NSString *text = @"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n";

        text = settings_file_text_with_shortcuts(text, (@{ @"focus_left": @"ctrl-alt-left", @"wider": @"ctrl-alt-l" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n[shortcuts]\nfocus_left = \"ctrl-alt-left\"\nwider = \"ctrl-alt-l\"\n"], true);

        // The text loses the shortcuts that are not in the list.
        text = settings_file_text_with_shortcuts(text, (@{ @"wider": @"ctrl-alt-p", @"focus_right": @"ctrl-alt-right" }));
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n[shortcuts]\nwider = \"ctrl-alt-p\"\nfocus_right = \"ctrl-alt-right\"\n"], true);

        text = settings_file_text_with_shortcuts(text, @{});
        TEST_CHECK([text isEqualToString:@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n"], true);
        TEST_CHECK([settings_file_text_with_shortcuts(text, @{}) isEqualToString:text], true);

        // A line of the user that is not a correct shortcut stays until the user gives a shortcut to the command.
        text = @"[shortcuts]\nwider = \"alt-foo\"\nrotate = 4\nnarrower = \"alt-j\"\n";
        TEST_CHECK([settings_file_text_with_shortcuts(text, @{}) isEqualToString:@"[shortcuts]\nwider = \"alt-foo\"\nrotate = 4\n"], true);
        TEST_CHECK([settings_file_text_with_shortcuts(text, @{ @"wider": @"alt-l" }) isEqualToString:@"[shortcuts]\nwider = \"alt-l\"\nrotate = 4\n"], true);
    }
});

TEST_FUNC(settings_file_takes_the_spaces_the_apps_and_the_shortcuts_of_an_older_version,
{
    @autoreleasepool {
        NSArray *connected = (@[ @{ @"uuid": @"first", @"index": @1 }, @{ @"uuid": @"B", @"index": @2 }, @{ @"uuid": @"C", @"index": @4 } ]);
        NSDictionary *left = nil;

        // The settings of a space that is not connected stay in the preferences. The file wins.
        NSDictionary *saved_spaces = (@{ @"B": @{ @"layout": @"float", @"window_gap": @"4", @"split_ratio": @"0.5" }, @"C": @{ @"layout": @"stack" }, @"D": @{ @"layout": @"bsp" } });
        NSDictionary *spaces = settings_file_spaces_from_saved(saved_spaces, connected, @{ @2: @{ @(SETTING_LAYOUT): @"bsp" } }, &left);
        NSDictionary *expected_spaces = (@{ @2: @{ @(SETTING_GAP): @"4" }, @4: @{ @(SETTING_LAYOUT): @"stack" } });
        TEST_CHECK([spaces isEqual:expected_spaces], true);
        TEST_CHECK([left isEqual:@{ @"D": @{ @"layout": @"bsp" } }], true);

        // An app that is in the file gets only what its table does not have.
        NSDictionary *saved_apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"B" }, @"Notes": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"D" }, @"Mail": @{ APP_RULE_SPACE: @"C" }, @"Music": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"C" } });
        NSDictionary *apps = settings_file_apps_from_saved(saved_apps, connected, (@{ @"Mail": @{ APP_RULE_SPACE: @1 }, @"Music": @{ APP_RULE_SPACE: @1 } }), &left);
        NSDictionary *expected_apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }, @"Notes": @{ APP_RULE_NEVER_TILE: @YES }, @"Music": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @1 } });
        TEST_CHECK([apps isEqual:expected_apps], true);
        TEST_CHECK([left isEqual:@{ @"Notes": @{ APP_RULE_SPACE: @"D" } }], true);

        // At a later start the space is connected, and the app in the file gets it.
        NSArray *later = (@[ @{ @"uuid": @"D", @"index": @3 } ]);
        apps = settings_file_apps_from_saved(left, later, @{ @"Notes": @{ APP_RULE_NEVER_TILE: @YES } }, &left);
        expected_apps = (@{ @"Notes": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @3 } });
        TEST_CHECK([apps isEqual:expected_apps], true);
        TEST_CHECK((int) [left count], 0);

        NSDictionary *saved_shortcuts = (@{ @"focus_left": @{ @"key": @(kVK_LeftArrow), @"modifiers": @(NSEventModifierFlagControl | NSEventModifierFlagOption) }, @"wider": @{ @"key": @(kVK_ANSI_L), @"modifiers": @(NSEventModifierFlagCommand | NSEventModifierFlagShift) } });
        NSDictionary *shortcuts = settings_file_shortcuts_from_saved(saved_shortcuts, @{ @"wider": @"ctrl-alt-l" });
        TEST_CHECK([shortcuts isEqual:@{ @"focus_left": @"ctrl-alt-left" }], true);

        NSDictionary *document = settings_file_document_of("layout = \"bsp\"\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        NSDictionary *applied = settings_file_document_with(document, @{ @(SETTING_GAP): @"10" }, expected_spaces, expected_apps, shortcuts);
        NSString *text = settings_file_text_with_parts(@"layout = \"bsp\"\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", @{ @(SETTING_GAP): @"10" }, expected_spaces, expected_apps, applied[SETTINGS_FILE_SHORTCUTS]);
        NSString *expected_text = @"layout = \"bsp\"\nwindow_gap = 10\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\nfocus_left = \"ctrl-alt-left\"\n\n"
                                  @"[space.2]\nwindow_gap = 4\n\n[space.4]\nlayout = \"stack\"\n\n[[app]]\nname = \"Notes\"\ntile = false\nspace = 3\n";
        TEST_CHECK([text isEqualToString:expected_text], true);
        if (![text isEqualToString:expected_text]) printf("got: %s\n", [text UTF8String]);

        // The file has what yabai applies.
        TEST_CHECK([settings_file_document_of([text UTF8String], NULL, nil) isEqual:applied], true);
    }
});

TEST_FUNC(settings_file_finds_the_parts_that_changed,
{
    @autoreleasepool {
        NSDictionary *old_document = settings_file_document_of("layout = \"bsp\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n[space.3]\nlayout = \"stack\"\n[[app]]\nname = \"Notes\"\ntile = false\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        TEST_CHECK((int) [settings_file_document_changes(old_document, old_document) count], 0);
        TEST_CHECK((int) [settings_file_document_changes(old_document, settings_file_document_of("layout = \"bsp\" # all\n\n[space.2]\nwindow_gap = 4\nlayout = \"float\"\n[space.3]\nlayout = \"stack\"\n[[app]]\ntile = false\nname = \"Notes\"\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil)) count], 0);

        // The space 3 has no settings anymore, and the space 2 has a new value.
        NSDictionary *new_document = settings_file_document_of("layout = \"bsp\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 6\n[[app]]\nname = \"Notes\"\ntile = false\n[[rule]]\napp = \"Mail\"\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        NSDictionary *changes = settings_file_document_changes(old_document, new_document);
        NSDictionary *expected = (@{ SETTINGS_FILE_SPACES: @{ @2: @{ @(SETTING_LAYOUT): @"float", @(SETTING_GAP): @"6" } }, SETTINGS_FILE_SPACE_CHANGES: @{ @2: @{ @(SETTING_GAP): @"6" } } });
        TEST_CHECK([changes isEqual:expected], true);

        // A part that is empty now is a change.
        new_document = settings_file_document_of("layout = \"stack\"\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n[space.3]\nlayout = \"stack\"\n[[rule]]\napp = \"Mail\"\nmanage = false\n", NULL, nil);
        changes = settings_file_document_changes(old_document, new_document);
        expected = (@{ SETTINGS_FILE_SETTINGS: @{ @(SETTING_LAYOUT): @"stack" }, SETTINGS_FILE_APPS: @{}, SETTINGS_FILE_RULES: @[ @[@"app=Mail", @"manage=off"] ], SETTINGS_FILE_SHORTCUTS: @{} });
        TEST_CHECK([changes isEqual:expected], true);
    }
});

TEST_FUNC(settings_file_takes_the_rules_of_the_config_file,
{
    @autoreleasepool {
        NSString *pattern = [@"app=^(" stringByAppendingString:[[@"" stringByPaddingToLength:299 withString:@"Mail|" startingAtIndex:0] stringByAppendingString:@")$"]];
        NSArray *rules = (@[ @[@"app=^Calculator$", @"manage=off"],
                             @[@"label=prefs", @"app=^System \"Settings\"$", @"title!=^Chrome\\.app$", @"space=2", @"grid=4:4:1:1:2:2", @"native-fullscreen=on", @"display=007"],
                             @[pattern] ]);

        NSString *text = settings_file_text_with_rules(@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n", [rules subarrayWithRange:NSMakeRange(0, 2)]);
        NSString *expected = @"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n"
                             @"[[rule]]\napp = \"^Calculator$\"\nmanage = false\n\n"
                             @"[[rule]]\nlabel = \"prefs\"\napp = \"^System \\\"Settings\\\"$\"\n\"title!\" = \"^Chrome\\\\.app$\"\nspace = 2\ngrid = \"4:4:1:1:2:2\"\nnative-fullscreen = true\ndisplay = \"007\"\n";
        TEST_CHECK([text isEqualToString:expected], true);
        if (![text isEqualToString:expected]) printf("got: %s\n", [text UTF8String]);

        // The file gives the same rules back, also a rule with a long pattern.
        text = settings_file_text_with_rules(@"", rules);
        TEST_CHECK([settings_file_document_of([text UTF8String], NULL, nil)[SETTINGS_FILE_RULES] isEqual:rules], true);

        TEST_CHECK([settings_file_text_with_rules(@"layout = \"bsp\"\n", @[]) isEqualToString:@"layout = \"bsp\"\n"], true);
        TEST_CHECK(settings_file_text_with_rules(@"layout = bsp\n", rules) == nil, true);
    }
});
