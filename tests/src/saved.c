TEST_FUNC(saved_gives_the_settings_of_an_older_version,
{
    @autoreleasepool {
        NSDictionary *saved = (@{ @"centered_column_width": @"1700", @"centered_height": @"0.76", @"centered_layout": @"off", @"layout": @"bsp", @"not_a_setting": @"1", @"window_gap": @10 });

        // The file wins over the preferences.
        NSDictionary *values = saved_values(saved, @{ @(SETTING_LAYOUT): @"stack" });
        TEST_CHECK((int) [values count], 3);
        TEST_CHECK([values[@(SETTING_COLUMN_WIDTH)] isEqualToString:@"1700"], true);
        TEST_CHECK(values[@(SETTING_LAYOUT)] == nil, true);

        NSString *text = settings_document_text_with_values(@"layout = \"stack\"\n", values);
        TEST_CHECK([text isEqualToString:@"layout = \"stack\"\ncentered_layout = false\ncentered_column_width = 1700\ncentered_height = 0.76\n"], true);
    }
});

TEST_FUNC(saved_gives_the_spaces_the_apps_and_the_shortcuts_of_an_older_version,
{
    @autoreleasepool {
        NSArray *connected = (@[ @{ @"uuid": @"first", @"index": @1 }, @{ @"uuid": @"B", @"index": @2 }, @{ @"uuid": @"C", @"index": @4 } ]);
        NSDictionary *left = nil;

        // The settings of a space that is not connected stay in the preferences. The file wins.
        NSDictionary *older_spaces = (@{ @"B": @{ @"layout": @"float", @"window_gap": @"4", @"split_ratio": @"0.5" }, @"C": @{ @"layout": @"stack" }, @"D": @{ @"layout": @"bsp" } });
        NSDictionary *spaces = saved_spaces(older_spaces, connected, @{ @2: @{ @(SETTING_LAYOUT): @"bsp" } }, &left);
        NSDictionary *expected_spaces = (@{ @2: @{ @(SETTING_GAP): @"4" }, @4: @{ @(SETTING_LAYOUT): @"stack" } });
        TEST_CHECK([spaces isEqual:expected_spaces], true);
        TEST_CHECK([left isEqual:@{ @"D": @{ @"layout": @"bsp" } }], true);

        // An app that is in the file gets only what its table does not have.
        NSDictionary *older_apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"B" }, @"Notes": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"D" }, @"Mail": @{ APP_RULE_SPACE: @"C" }, @"Music": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @"C" } });
        NSDictionary *apps = saved_apps(older_apps, connected, (@{ @"Mail": @{ APP_RULE_SPACE: @1 }, @"Music": @{ APP_RULE_SPACE: @1 } }), &left);
        NSDictionary *expected_apps = (@{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @2 }, @"Notes": @{ APP_RULE_NEVER_TILE: @YES }, @"Music": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @1 } });
        TEST_CHECK([apps isEqual:expected_apps], true);
        TEST_CHECK([left isEqual:@{ @"Notes": @{ APP_RULE_SPACE: @"D" } }], true);

        // At a later start the space is connected, and the app in the file gets it.
        NSArray *later = (@[ @{ @"uuid": @"D", @"index": @3 } ]);
        apps = saved_apps(left, later, @{ @"Notes": @{ APP_RULE_NEVER_TILE: @YES } }, &left);
        expected_apps = (@{ @"Notes": @{ APP_RULE_NEVER_TILE: @YES, APP_RULE_SPACE: @3 } });
        TEST_CHECK([apps isEqual:expected_apps], true);
        TEST_CHECK((int) [left count], 0);

        NSDictionary *older_shortcuts = (@{ @"focus_left": @{ @"key": @(kVK_LeftArrow), @"modifiers": @(NSEventModifierFlagControl | NSEventModifierFlagOption) }, @"wider": @{ @"key": @(kVK_ANSI_L), @"modifiers": @(NSEventModifierFlagCommand | NSEventModifierFlagShift) } });
        NSDictionary *shortcuts = saved_shortcuts(older_shortcuts, @{ @"wider": @"ctrl-alt-l" });
        TEST_CHECK([shortcuts isEqual:@{ @"focus_left": @"ctrl-alt-left" }], true);

        NSDictionary *document = settings_document_of("layout = \"bsp\"\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", NULL, nil);
        NSMutableDictionary *parts = [NSMutableDictionary dictionary];
        parts[SETTINGS_DOCUMENT_SETTINGS] = @{ @(SETTING_GAP): @"10" };
        parts[SETTINGS_DOCUMENT_SPACES] = expected_spaces;
        parts[SETTINGS_DOCUMENT_APPS] = expected_apps;
        parts[SETTINGS_DOCUMENT_SHORTCUTS] = shortcuts;
        NSDictionary *applied = settings_document_with(document, parts);

        // The text gets all shortcuts.
        NSMutableDictionary *text_parts = [[parts mutableCopy] autorelease];
        text_parts[SETTINGS_DOCUMENT_SHORTCUTS] = applied[SETTINGS_DOCUMENT_SHORTCUTS];
        NSString *text = settings_document_text_with_parts(@"layout = \"bsp\"\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\n", text_parts);
        NSString *expected_text = @"layout = \"bsp\"\nwindow_gap = 10\n\n[shortcuts]\nwider = \"ctrl-alt-l\"\nfocus_left = \"ctrl-alt-left\"\n\n"
                                  @"[space.2]\nwindow_gap = 4\n\n[space.4]\nlayout = \"stack\"\n\n[[app]]\nname = \"Notes\"\ntile = false\nspace = 3\n";
        TEST_CHECK([text isEqualToString:expected_text], true);
        if (![text isEqualToString:expected_text]) printf("got: %s\n", [text UTF8String]);

        // The file has what yabai applies.
        TEST_CHECK([settings_document_of([text UTF8String], NULL, nil) isEqual:applied], true);
    }
});
