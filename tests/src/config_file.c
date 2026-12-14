//
// The value is the text that a simple option has in the file, or NULL for an option that is not simple.
//

static bool config_file_test_value(const char *text, const char *option, const char *value)
{
    int offset = 0, length = 0;
    bool is_simple = config_file_find_option(text, NULL, option, &offset, &length) == CONFIG_FILE_OPTION_SIMPLE;
    if (!value) return !is_simple;

    bool is_equal = is_simple && (int) strlen(value) == length && strncmp(text + offset, value, length) == 0;
    if (!is_equal) printf("got: %.*s\n", length, text + offset);
    return is_equal;
}

TEST_FUNC(config_file_finds_the_value_of_a_simple_option,
{
    TEST_CHECK(config_file_test_value("yabai -m config layout bsp\n", "layout", "bsp"), true);
    TEST_CHECK(config_file_test_value("yabai -m config layout bsp", "layout", "bsp"), true);

    // Comments and spaces are not a part of the value.
    TEST_CHECK(config_file_test_value("#!/usr/bin/env sh\n# layout bsp\nyabai -m config  window_gap   10 # window_gap 5\necho $HOME\n", "window_gap", "10"), true);

    // One command with more lines.
    TEST_CHECK(config_file_test_value("yabai -m config \\\n  external_bar off:40:0 \\\n  layout bsp \\\n  window_gap 06\n", "layout", "bsp"), true);
    TEST_CHECK(config_file_test_value("yabai -m config \\\n  external_bar off:40:0 \\\n  layout bsp \\\n  window_gap 06\n", "window_gap", "06"), true);

    // The value can have three parts.
    TEST_CHECK(config_file_test_value("yabai -m config external_bar off:40:0 layout bsp\n", "external_bar", "off:40:0"), true);

    // A command for a space has an option with another name.
    TEST_CHECK(config_file_test_value("yabai -m config layout bsp\nyabai -m space 2 --layout float\n", "layout", "bsp"), true);
});

TEST_FUNC(config_file_finds_no_value_for_an_option_that_is_not_simple,
{
    TEST_CHECK(config_file_test_value("", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("# yabai -m config window_gap 10\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap $gap\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap \"10\"\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap 10 && echo done\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("if true; then\n    yabai -m config window_gap 10\nfi\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap 10\nyabai -m config window_gap 12\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config window_gap 10\nyabai -m config \"window_gap\" $gap\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config --space 1 window_gap 10\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("yabai -m config mouse_action1 window_gap\n", "window_gap", NULL), true);
    TEST_CHECK(config_file_test_value("#!/usr/bin/python3\nyabai -m config window_gap 10\n", "window_gap", NULL), true);
});

TEST_FUNC(config_file_new_path_matches_the_search_order,
{
    char path[64];

    TEST_CHECK(config_file_new_path("/x", "/home", "yabairc", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/x/yabai/yabairc"), true);

    TEST_CHECK(config_file_new_path("", "/home", "yabairc", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/home/.config/yabai/yabairc"), true);

    TEST_CHECK(config_file_new_path("", "/home", "config.toml", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/home/.config/yabai/config.toml"), true);

    TEST_CHECK(config_file_new_path(NULL, NULL, "yabairc", path, sizeof(path)), false);
    TEST_CHECK(config_file_new_path(NULL, "/home", "yabairc", path, 8), false);
});

static enum config_file_option config_file_test_find(const char *text)
{
    int offset, length;
    return config_file_find_option(text, NULL, "window_gap", &offset, &length);
}

TEST_FUNC(config_file_finds_options_that_the_window_cannot_change,
{
    TEST_CHECK(config_file_test_find(""), CONFIG_FILE_OPTION_NONE);
    TEST_CHECK(config_file_test_find("# yabai -m config window_gap 10\n"), CONFIG_FILE_OPTION_NONE);
    TEST_CHECK(config_file_test_find("yabai -m config window_gap 10\n"), CONFIG_FILE_OPTION_SIMPLE);
    TEST_CHECK(config_file_test_find("yabai -m config window_gap $gap\n"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find("  yabai -m config window_gap 10\n"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find("yabai -m config window_gap 10\nyabai -m config window_gap 12\n"), CONFIG_FILE_OPTION_COMPLEX);

    // A command for one space is a different option.
    TEST_CHECK(config_file_test_find("yabai -m config --space 1 window_gap 10\n"), CONFIG_FILE_OPTION_NONE);
    TEST_CHECK(config_file_test_find("yabai -m config window_gap 10\nyabai -m config --space 1 window_gap 12\n"), CONFIG_FILE_OPTION_SIMPLE);
});

static enum config_file_option config_file_test_find_for_space(const char *text, const char *space)
{
    int offset, length;
    return config_file_find_option(text, space, "window_gap", &offset, &length);
}

TEST_FUNC(config_file_finds_the_options_of_one_space,
{
    const char *text = "yabai -m config window_gap 10\nyabai -m config --space 3 window_gap 20\n";
    TEST_CHECK(config_file_test_find_for_space(text, "3"), CONFIG_FILE_OPTION_SIMPLE);
    TEST_CHECK(config_file_test_find_for_space(text, "1"), CONFIG_FILE_OPTION_NONE);
    TEST_CHECK(config_file_test_find_for_space(text, NULL), CONFIG_FILE_OPTION_SIMPLE);

    // Each one has its own value.
    int offset = 0;
    int length = 0;
    config_file_find_option(text, "3", "window_gap", &offset, &length);
    TEST_CHECK(strncmp(text + offset, "20\n", 3), 0);
    config_file_find_option(text, NULL, "window_gap", &offset, &length);
    TEST_CHECK(strncmp(text + offset, "10\n", 3), 0);

    // A label or a variable can be each space.
    TEST_CHECK(config_file_test_find_for_space("yabai -m config --space code window_gap 20\n", "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space("for i in 1 2; do yabai -m config --space $i window_gap 20; done\n", "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space("for i in 1 2; do yabai -m config --space $i window_gap 20; done\n", NULL), CONFIG_FILE_OPTION_NONE);

    // One line can have a command for a space and a command for all spaces.
    const char *both = "yabai -m config --space 3 window_gap 20; yabai -m config window_gap 10\n";
    TEST_CHECK(config_file_test_find_for_space(both, "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space(both, NULL), CONFIG_FILE_OPTION_COMPLEX);
});

static bool config_file_test_move_for(const char *text, const char *space, const char *expected, const char *gap, const char *layout)
{
    static const char *options[] = { "window_gap", "layout" };
    int offsets[2];
    int lengths[2];
    const char *values[] = { gap, layout };

    char *moved = config_file_text_without_simple_commands(text, space, options, 2, offsets, lengths);
    bool result = expected ? moved && string_equals(moved, expected) : moved == NULL;
    if (!result) printf("got: %s\n", moved ? moved : "(null)");

    for (int i = 0; moved && i < 2; ++i) {
        bool is_same = values[i] ? (int) strlen(values[i]) == lengths[i] && strncmp(text + offsets[i], values[i], lengths[i]) == 0 : lengths[i] == 0;
        if (!is_same) result = false;
    }

    free(moved);
    return result;
}

static bool config_file_test_move(const char *text, const char *expected, const char *gap, const char *layout)
{
    return config_file_test_move_for(text, NULL, expected, gap, layout);
}

TEST_FUNC(config_file_removes_the_commands_that_the_settings_file_can_have,
{
    TEST_CHECK(config_file_test_move("yabai -m config window_gap 10\n", "", "10", NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config window_gap 10", "", "10", NULL), true);

    // The other lines stay, and a comment at the end of a command goes with it.
    TEST_CHECK(config_file_test_move("#!/bin/bash\n\n# Basics\nyabai -m config layout stack # all\n\nyabai -m config window_gap     10\nyabai -m rule --add app=\"^Mail$\" manage=off\n",
                                     "#!/bin/bash\n\n# Basics\n\nyabai -m rule --add app=\"^Mail$\" manage=off\n", "10", "stack"), true);

    // One command with more options and more lines.
    TEST_CHECK(config_file_test_move("yabai -m config \\\n  layout bsp \\\n  window_gap 06\necho done\n", "echo done\n", "06", "bsp"), true);

    // A command stays if one of its options stays.
    TEST_CHECK(config_file_test_move("yabai -m config layout bsp window_gap $gap\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config layout bsp window_shadow on\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config layout bsp window_gap 10\nyabai -m config window_gap 12\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config layout bsp window_gap 10\nyabai -m config --space 2 window_gap 12\n", "yabai -m config --space 2 window_gap 12\n", "10", "bsp"), true);

    // Only a plain command for all spaces moves.
    TEST_CHECK(config_file_test_move("yabai -m config --space 2 layout float\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("if true; then\n    yabai -m config window_gap 10\nfi\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config window_gap 10 && echo done\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("yabai -m config window_gap\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("#!/usr/bin/python3\nyabai -m config window_gap 10\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("# yabai -m config window_gap 10\n", NULL, NULL, NULL), true);

    // One command moves and the other stays.
    TEST_CHECK(config_file_test_move("yabai -m config layout $layout\nyabai -m config window_gap 10\n", "yabai -m config layout $layout\n", "10", NULL), true);
});

TEST_FUNC(config_file_removes_the_commands_for_one_space,
{
    const char *text = "yabai -m config layout bsp\nyabai -m config --space 2 layout float window_gap 4 # two\nyabai -m config --space 12 layout stack\n";
    TEST_CHECK(config_file_test_move_for(text, "2", "yabai -m config layout bsp\nyabai -m config --space 12 layout stack\n", "4", "float"), true);
    TEST_CHECK(config_file_test_move_for(text, "12", "yabai -m config layout bsp\nyabai -m config --space 2 layout float window_gap 4 # two\n", NULL, "stack"), true);
    TEST_CHECK(config_file_test_move_for(text, "1", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move_for(text, NULL, "yabai -m config --space 2 layout float window_gap 4 # two\nyabai -m config --space 12 layout stack\n", NULL, "bsp"), true);

    TEST_CHECK(config_file_test_move_for("yabai -m config --space \\\n  2 layout float\n", "2", "", NULL, "float"), true);

    // A label, a variable and a second command for the space keep the command in the config file.
    TEST_CHECK(config_file_test_move_for("yabai -m config --space code layout float\n", "2", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move_for("yabai -m config --space $i layout float\n", "2", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move_for("yabai -m config --space 2 layout float\nyabai -m config --space 2 layout bsp\n", "2", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move_for("yabai -m config --space 2 layout float; yabai -m config window_gap 4\n", "2", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move_for("yabai -m config --space 2\n", "2", NULL, NULL, NULL), true);

    @autoreleasepool {
        NSArray *numbers = config_file_space_numbers("yabai -m config --space 2 layout float\nyabai -m config --space 12 window_gap 4; yabai -m config --space 2 window_gap 3\n"
                                                     "yabai -m config --space code layout bsp\nyabai -m config --space $i layout bsp\nyabai -m config --space 03 layout bsp\n"
                                                     "yabai -m space --focus 7\nyabai -m config --space\n9\n");
        NSArray *expected = (@[@"2", @"12"]);
        TEST_CHECK([numbers isEqual:expected], true);
        TEST_CHECK((int) [config_file_space_numbers("") count], 0);

        // A command can continue on the next line. A comment has no commands.
        TEST_CHECK([config_file_space_numbers("yabai -m config --space \\\n  2 layout float\n# yabai -m config --space 4 layout float\n") isEqual:@[@"2"]], true);
    }
});

static const char *config_file_test_other_commands[] =
{
    "  yabai -m rule --add app=Mail manage=off\n",
    "yabai -m rule --add --one-shot app=Mail manage=off\n",
    "yabai -m rule --add app=Mail manage=off && yabai -m rule --apply\n",
    "yabai -m rule --add app=Mail manage=off; echo done\n",
    "yabai -m rule --add app=^Mail$ manage=off\n",
    "yabai -m rule --add app=\"$(cat name)\" manage=off\n",
    "yabai -m rule --add app=\"`cat name`\" manage=off\n",
    "yabai -m rule --add app=\"a\\\"b\" manage=off\n",
    "yabai -m rule --add app=\"${NAME}$\" manage=off\n",
    "yabai -m rule --add app=Mail* manage=off\n",
    "yabai -m rule --add app=\"Mail manage=off\n",
    "yabai -m rule --add =Mail\n",
    "yabai -m rule --add\n",
    "yabai -m rule --remove mail\n",
    "yabai -m signal --add event=window_created action=\"echo\"\n",
    "$YABAI -m rule --add app=Mail manage=off\n"
};

TEST_FUNC(config_file_finds_the_rules_that_the_settings_file_can_have,
{
    @autoreleasepool {
        char *new_text = NULL;
        const char *text = "#!/usr/bin/env sh\n"
                           "yabai -m config layout bsp\n"
                           "# yabai -m rule --add app=\"^Old$\" manage=off\n"
                           "yabai -m rule --add app=\"^Calculator$\" manage=off # float\n"
                           "yabai -m rule --add label=prefs app='^System (Settings|Preferences)$' \\\n"
                           "    title!=\"^Chrome\\.app (a|b)$\" space=2 grid=4:4:1:1:2:2\n"
                           "yabai -m rule --add app=Finder native-fullscreen=on\n"
                           "yabai -m rule --add app=\"$BROWSER\" space=3\n"
                           "yabai -m rule --add app=Mail manage=off\n"
                           "yabai -m rule --apply\n";

        // The commands after the first command that stays do not move, so the order of the rules stays.
        NSArray *rules = config_file_plain_rules(text, &new_text);
        NSArray *expected = (@[ @[@"app=^Calculator$", @"manage=off"],
                                @[@"label=prefs", @"app=^System (Settings|Preferences)$", @"title!=^Chrome\\.app (a|b)$", @"space=2", @"grid=4:4:1:1:2:2"],
                                @[@"app=Finder", @"native-fullscreen=on"] ]);
        TEST_CHECK([rules isEqual:expected], true);
        if (![rules isEqual:expected]) printf("got: %s\n", [[rules description] UTF8String]);

        const char *expected_text = "#!/usr/bin/env sh\n"
                                    "yabai -m config layout bsp\n"
                                    "# yabai -m rule --add app=\"^Old$\" manage=off\n"
                                    "yabai -m rule --add app=\"$BROWSER\" space=3\n"
                                    "yabai -m rule --add app=Mail manage=off\n"
                                    "yabai -m rule --apply\n";
        TEST_CHECK(new_text && string_equals(new_text, expected_text), true);
        free(new_text);

        // These commands are not plain.
        for (int i = 0; i < array_count(config_file_test_other_commands); ++i) {
            TEST_CHECK(config_file_plain_rules(config_file_test_other_commands[i], NULL) == nil, true);
        }

        TEST_CHECK((int) [config_file_plain_rules("yabai -m rule --add app=Mail manage=off", NULL) count], 1);
    }
});
