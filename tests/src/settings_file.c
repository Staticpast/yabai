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

        NSString *file = settings_document_text_with_values(@"", values);
        TEST_CHECK([file isEqualToString:@"layout = \"stack\"\ntop_padding = 10\nsplit_ratio = 0.50\nmouse_follows_focus = false\n"], true);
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
