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

static bool shortcuts_test_text(const char *text, uint16_t key, uint32_t modifiers)
{
    struct shortcut shortcut;
    char written[64] = {0};

    bool result = shortcuts_from_text(text, &shortcut) && shortcut.key == key && shortcut.modifiers == modifiers;
    result = result && shortcuts_to_text(&shortcut, written, sizeof(written)) && string_equals(written, text);
    if (!result) printf("got: %s\n", written);
    return result;
}

TEST_FUNC(shortcuts_have_a_text_for_the_settings_file,
{
    struct shortcut shortcut;

    TEST_CHECK(shortcuts_test_text("ctrl-alt-left", kVK_LeftArrow, NSEventModifierFlagControl | NSEventModifierFlagOption), true);
    TEST_CHECK(shortcuts_test_text("ctrl-alt-shift-cmd-f", kVK_ANSI_F, NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand), true);
    TEST_CHECK(shortcuts_test_text("cmd-minus", kVK_ANSI_Minus, NSEventModifierFlagCommand), true);
    TEST_CHECK(shortcuts_test_text("alt-0", kVK_ANSI_0, NSEventModifierFlagOption), true);

    // A key without a name is its code.
    TEST_CHECK(shortcuts_test_text("ctrl-0x0a", 0x0a, NSEventModifierFlagControl), true);

    // The modifiers can have each order.
    TEST_CHECK(shortcuts_from_text("alt-ctrl-left", &shortcut), true);
    TEST_CHECK(shortcut.modifiers == (NSEventModifierFlagControl | NSEventModifierFlagOption), true);

    TEST_CHECK(shortcuts_from_text("left", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("ctrl-", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("ctrl-alt", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("ctrl-leftt", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("hyper-left", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("ctrl-0x", &shortcut), false);
    TEST_CHECK(shortcuts_from_text("", &shortcut), false);

    // Each key has one name.
    for (int i = 0; i < array_count(shortcut_keys); ++i) {
        char text[64];
        snprintf(text, sizeof(text), "ctrl-%s", shortcut_keys[i].name);
        TEST_CHECK(shortcuts_test_text(text, shortcut_keys[i].key, NSEventModifierFlagControl), true);
    }

    @autoreleasepool {
        NSDictionary *texts = (@{ @"focus_left": @"ctrl-alt-left", @"wider": @"ctrl-alt-l" });
        TEST_CHECK([shortcuts_texts(shortcuts_from_texts(texts)) isEqual:texts], true);
        TEST_CHECK((int) [shortcuts_from_texts(@{ @"wider": @"l", @"not_a_command": @"ctrl-a" }) count], 0);
    }
});

