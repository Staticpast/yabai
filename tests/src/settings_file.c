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
        NSMutableArray *unknown = [NSMutableArray array];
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

        NSDictionary *values = settings_file_values_of(text, &error, unknown);
        TEST_CHECK((int) [values count], 7);
        TEST_CHECK([values[@(SETTING_LAYOUT)] isEqualToString:@"stack"], true);
        TEST_CHECK([values[@(SETTING_GAP)] isEqualToString:@"10"], true);
        TEST_CHECK([values[@(SETTING_CENTERED)] isEqualToString:@"on"], true);
        TEST_CHECK([values[@(SETTING_DEBUG_OUTPUT)] isEqualToString:@"off"], true);
        TEST_CHECK([values[@(SETTING_BALANCE)] isEqualToString:@"off"], true);
        TEST_CHECK([values[@(SETTING_SPLIT_RATIO)] isEqualToString:@"0.5"], true);
        TEST_CHECK([values[@(SETTING_FEEDBACK_COLOR)] isEqualToString:@"0xffd75f5f"], true);
        TEST_CHECK(error == nil, true);

        // A key in a table is for a later version.
        TEST_CHECK([unknown isEqual:@[@"windw_gap"]], true);

        values = settings_file_values_of("layout = \"bsp\"\nwindow_gap = ten\n", &error, unknown);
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
        TEST_CHECK([settings_file_values_of([text UTF8String], NULL, nil) isEqual:values], true);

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
        NSDictionary *values = settings_file_values_in_config_text(text, &new_text);
        NSDictionary *expected = (@{ @(SETTING_LAYOUT): @"stack", @(SETTING_TOP_PADDING): @"10", @(SETTING_MOUSE_FOLLOWS_FOCUS): @"off", @(SETTING_SPLIT_RATIO): @"0.50" });
        TEST_CHECK([values isEqual:expected], true);
        TEST_CHECK(string_equals(new_text, "#!/bin/bash\nyabai -m config window_gap $gap\nyabai -m config --space 2 layout float\n# yabai -m config window_shadow on\nyabai -m rule --add app=\"^Mail$\" manage=off\n"), true);
        free(new_text);

        TEST_CHECK(settings_file_mask(values), (1u << SETTING_LAYOUT) | (1u << SETTING_TOP_PADDING) | (1u << SETTING_MOUSE_FOLLOWS_FOCUS) | (1u << SETTING_SPLIT_RATIO));
        TEST_CHECK(settings_file_movable(@(text)), settings_file_mask(values));
        TEST_CHECK(settings_file_movable(@"yabai -m rule --add app=\"^Mail$\" manage=off\n"), 0);
        TEST_CHECK(settings_file_movable(nil), 0);

        NSString *file = settings_file_text_with_values(@"", values);
        TEST_CHECK([file isEqualToString:@"layout = \"stack\"\ntop_padding = 10\nsplit_ratio = 0.50\nmouse_follows_focus = false\n"], true);
    }
});

TEST_FUNC(settings_file_example_has_each_setting,
{
    @autoreleasepool {
        NSString *text = [NSString stringWithContentsOfFile:@"../examples/config.toml" encoding:NSUTF8StringEncoding error:nil];
        NSMutableArray *unknown = [NSMutableArray array];
        NSString *error = nil;

        NSDictionary *values = text ? settings_file_values_of([text UTF8String], &error, unknown) : nil;
        TEST_CHECK((int) [values count], SETTING_COUNT);
        TEST_CHECK((int) [unknown count], 0);
        TEST_CHECK(error == nil, true);
    }
});
