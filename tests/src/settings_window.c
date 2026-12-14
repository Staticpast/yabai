//
// NOTE: These tests make the window, but do not show it.
//

static Settings *settings_window_test_make(void)
{
    [NSApplication sharedApplication];
    Settings *settings = [[Settings alloc] init];
    [settings createWindow];
    return settings;
}

static NSDictionary *settings_window_test_values(void)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (int i = 0; i < SETTING_COUNT; ++i) values[@(i)] = @"off";
    values[@(SETTING_LAYOUT)]       = @"bsp";
    values[@(SETTING_GAP)]          = @"10";
    values[@(SETTING_EXTERNAL_BAR)] = @"off:0:0";
    return values;
}

TEST_FUNC(settings_window_shows_the_values_of_the_selected_space,
{
    @autoreleasepool {
        Settings *settings = settings_window_test_make();
        NSDictionary *space_values = [NSDictionary dictionaryWithObject:@"40" forKey:@(SETTING_GAP)];
        NSMutableDictionary *space = [NSMutableDictionary dictionary];
        space[@"uuid"] = @"a";
        space[@"index"] = @1;
        space[@"display"] = @1;
        space[@"values"] = space_values;

        settings->selected_space = [@"a" copy];
        [settings loadValues:settings_window_test_values() setAtStart:0 apps:[NSDictionary dictionary] spaces:[NSArray arrayWithObject:space]];

        TEST_CHECK([settings->control[SETTING_GAP] intValue], 40);
        TEST_CHECK([settings->values[@(SETTING_GAP)] intValue], 10);

        // The settings are in the settings file, so a new config file has no config commands.
        TEST_CHECK([[settings newConfigFileText] containsString:@"yabai -m config"], false);
    }
});

TEST_FUNC(settings_window_turns_the_shortcuts_on_when_the_user_leaves,
{
    @autoreleasepool {
        Settings *settings = settings_window_test_make();
        [settings->shortcut_button[0] setRecording:true];
        TEST_CHECK(g_shortcuts_paused, true);
        [settings windowDidResignKey:[NSNotification notificationWithName:NSWindowDidResignKeyNotification object:nil]];
        TEST_CHECK(g_shortcuts_paused, false);
    }
});
