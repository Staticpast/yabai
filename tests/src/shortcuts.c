TEST_FUNC(shortcuts_have_one_command,
{
    @autoreleasepool {
        struct shortcut shortcut;
        struct shortcut saved;
        shortcut.key = kVK_ANSI_C;
        shortcut.modifiers = NSEventModifierFlagControl | NSEventModifierFlagOption;

        NSDictionary *empty = [NSDictionary dictionary];
        NSDictionary *list = shortcuts_list_with(empty, 0, &shortcut);
        TEST_CHECK(shortcuts_read(list, 0, &saved), true);
        TEST_CHECK(saved.key, shortcut.key);
        TEST_CHECK(saved.modifiers, shortcut.modifiers);

        list = shortcuts_list_with(list, 1, &shortcut);
        TEST_CHECK(shortcuts_read(list, 0, &saved), false);
        TEST_CHECK(shortcuts_read(list, 1, &saved), true);

        list = shortcuts_list_with(list, 1, NULL);
        TEST_CHECK((int) [list count], 0);
    }
});

TEST_FUNC(shortcuts_need_a_modifier,
{
    struct shortcut shortcut;
    shortcut.key = kVK_ANSI_C;

    shortcut.modifiers = 0;
    TEST_CHECK(shortcuts_is_valid(&shortcut), false);
    shortcut.modifiers = NSEventModifierFlagShift;
    TEST_CHECK(shortcuts_is_valid(&shortcut), false);
    shortcut.modifiers = NSEventModifierFlagCommand;
    TEST_CHECK(shortcuts_is_valid(&shortcut), true);

    shortcut.key = kVK_F5;
    shortcut.modifiers = 0;
    TEST_CHECK(shortcuts_is_valid(&shortcut), true);
});

TEST_FUNC(shortcuts_suggestions_are_valid_and_different,
{
    @autoreleasepool {
        NSDictionary *list = [NSDictionary dictionary];
        for (int i = 0; i < array_count(shortcut_commands); ++i) {
            struct shortcut shortcut = shortcut_commands[i].suggestion;
            TEST_CHECK(shortcuts_is_valid(&shortcut), true);
            list = shortcuts_list_with(list, i, &shortcut);
        }
        TEST_CHECK((int) [list count], array_count(shortcut_commands));
    }
});
