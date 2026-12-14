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
        NSDictionary *values = settings_file_values_in_config_text(text, NULL, SETTINGS_FILE_ALL_SETTINGS, &new_text);
        NSDictionary *expected = (@{ @(SETTING_LAYOUT): @"stack", @(SETTING_TOP_PADDING): @"10", @(SETTING_MOUSE_FOLLOWS_FOCUS): @"off", @(SETTING_SPLIT_RATIO): @"0.50" });
        TEST_CHECK([values isEqual:expected], true);
        TEST_CHECK(string_equals(new_text, "#!/bin/bash\nyabai -m config window_gap $gap\nyabai -m config --space 2 layout float\n# yabai -m config window_shadow on\nyabai -m rule --add app=\"^Mail$\" manage=off\n"), true);
        free(new_text);

        TEST_CHECK(settings_mask(values), (1u << SETTING_LAYOUT) | (1u << SETTING_TOP_PADDING) | (1u << SETTING_MOUSE_FOLLOWS_FOCUS) | (1u << SETTING_SPLIT_RATIO));

        // The window has no lock on these settings. A change to one setting moves only its command.
        TEST_CHECK(settings_file_movable_settings(@(text), 0), settings_mask(values));
        TEST_CHECK(settings_file_movable_settings(@(text), 2), 1u << SETTING_LAYOUT);
        TEST_CHECK(settings_file_movable_settings(@(text), 3), 0);
        TEST_CHECK(settings_file_movable_settings(nil, 0), 0);

        char *text_without_layout = NULL;
        NSDictionary *layout = settings_file_values_in_config_text(text, NULL, 1u << SETTING_LAYOUT, &text_without_layout);
        TEST_CHECK([layout isEqual:(@{ @(SETTING_LAYOUT): @"stack" })], true);
        TEST_CHECK(strstr(text_without_layout, "config layout stack") == NULL && strstr(text_without_layout, "top_padding    10") != NULL, true);
        free(text_without_layout);
        TEST_CHECK(settings_file_values_in_config_text(text, NULL, 1u << SETTING_GAP, NULL) == nil, true);
        struct settings_file_movable movable = settings_file_count_movable(@(text));
        TEST_CHECK(movable.settings, 5);
        TEST_CHECK(movable.rules, 1);
        TEST_CHECK(settings_file_count_movable(@"yabai -m rule --add app=\"^Mail$\" manage=off\n").settings, 0);
        TEST_CHECK(settings_file_count_movable(nil).settings, 0);
        TEST_CHECK(settings_file_find_movable(@"yabai -m config layout $layout\n") == nil, true);

        // The offer and the move have the same result.
        NSDictionary *found = settings_file_find_movable(@(text));
        TEST_CHECK([found[SETTINGS_DOCUMENT_SETTINGS] isEqual:expected], true);
        TEST_CHECK([found[SETTINGS_DOCUMENT_SPACES] isEqual:(@{ @2: @{ @(SETTING_LAYOUT): @"float" } })], true);
        TEST_CHECK([found[SETTINGS_FILE_NEW_CONFIG_TEXT] isEqualToString:@"#!/bin/bash\nyabai -m config window_gap $gap\n# yabai -m config window_shadow on\n"], true);

        NSString *file = settings_document_text_with_values(@"", values);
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

        file = settings_document_text_with_space_values(@"layout = \"bsp\"\n", 2, spaces[@2]);
        TEST_CHECK([file isEqualToString:@"layout = \"bsp\"\n\n[space.2]\nlayout = \"float\"\nwindow_gap = 4\n"], true);
    }
});

TEST_FUNC(settings_file_takes_the_rules_of_the_config_file,
{
    @autoreleasepool {
        NSString *pattern = [@"app=^(" stringByAppendingString:[[@"" stringByPaddingToLength:299 withString:@"Mail|" startingAtIndex:0] stringByAppendingString:@")$"]];
        NSArray *rules = (@[ @[@"app=^Calculator$", @"manage=off"],
                             @[@"label=prefs", @"app=^System \"Settings\"$", @"title!=^Chrome\\.app$", @"space=2", @"grid=4:4:1:1:2:2", @"native-fullscreen=on", @"display=007"],
                             @[pattern] ]);

        NSString *text = settings_document_text_with_rules(@"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n", [rules subarrayWithRange:NSMakeRange(0, 2)]);
        NSString *expected = @"layout = \"bsp\"\n\n[[rule]]\napp = \"Mail\"\n\n"
                             @"[[rule]]\napp = \"^Calculator$\"\nmanage = false\n\n"
                             @"[[rule]]\nlabel = \"prefs\"\napp = \"^System \\\"Settings\\\"$\"\n\"title!\" = \"^Chrome\\\\.app$\"\nspace = 2\ngrid = \"4:4:1:1:2:2\"\nnative-fullscreen = true\ndisplay = \"007\"\n";
        TEST_CHECK([text isEqualToString:expected], true);
        if (![text isEqualToString:expected]) printf("got: %s\n", [text UTF8String]);

        // The file gives the same rules back, also a rule with a long pattern.
        text = settings_document_text_with_rules(@"", rules);
        TEST_CHECK([settings_document_of([text UTF8String], NULL, nil)[SETTINGS_DOCUMENT_RULES] isEqual:rules], true);

        TEST_CHECK([settings_document_text_with_rules(@"layout = \"bsp\"\n", @[]) isEqualToString:@"layout = \"bsp\"\n"], true);
        TEST_CHECK(settings_document_text_with_rules(@"layout = bsp\n", rules) == nil, true);
    }
});
