static bool config_file_test_edit(const char *text, const char *option, const char *value, const char *expected)
{
    char *edited = config_file_text_with_option(text, NULL, option, value);
    bool result = expected ? edited && string_equals(edited, expected) : edited == NULL;
    if (!result) printf("got: %s\n", edited ? edited : "(null)");
    free(edited);
    return result;
}

TEST_FUNC(config_file_changes_simple_options,
{
    TEST_CHECK(config_file_test_edit("yabai -m config layout bsp\n", "layout", "float", "yabai -m config layout float\n"), true);
    TEST_CHECK(config_file_test_edit("yabai -m config layout bsp", "layout", "float", "yabai -m config layout float"), true);

    // Comments, spaces and the other lines stay.
    TEST_CHECK(config_file_test_edit("#!/usr/bin/env sh\n# layout bsp\nyabai -m config  window_gap   10 # window_gap 5\necho $HOME\n", "window_gap", "8",
                                  "#!/usr/bin/env sh\n# layout bsp\nyabai -m config  window_gap   8 # window_gap 5\necho $HOME\n"), true);

    // One command with more lines.
    TEST_CHECK(config_file_test_edit("yabai -m config \\\n  external_bar off:40:0 \\\n  layout bsp \\\n  window_gap 06\n", "layout", "stack",
                                  "yabai -m config \\\n  external_bar off:40:0 \\\n  layout stack \\\n  window_gap 06\n"), true);

    // The value can have three parts.
    TEST_CHECK(config_file_test_edit("yabai -m config external_bar off:40:0 layout bsp\n", "external_bar", "all:20:0", "yabai -m config external_bar all:20:0 layout bsp\n"), true);

    // A command for a space has an option with another name.
    TEST_CHECK(config_file_test_edit("yabai -m config layout bsp\nyabai -m space 2 --layout float\n", "layout", "stack",
                                  "yabai -m config layout stack\nyabai -m space 2 --layout float\n"), true);
});

TEST_FUNC(config_file_does_not_change_complex_options,
{
    TEST_CHECK(config_file_test_edit("", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("# yabai -m config window_gap 10\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap $gap\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap \"10\"\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap 10 && echo done\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("if true; then\n    yabai -m config window_gap 10\nfi\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap 10\nyabai -m config window_gap 12\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config window_gap 10\nyabai -m config \"window_gap\" $gap\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config --space 1 window_gap 10\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("yabai -m config mouse_action1 window_gap\n", "window_gap", "8", NULL), true);
    TEST_CHECK(config_file_test_edit("#!/usr/bin/python3\nyabai -m config window_gap 10\n", "window_gap", "8", NULL), true);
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

    char *edited = config_file_text_with_option(text, "3", "window_gap", "5");
    TEST_CHECK(edited && string_equals(edited, "yabai -m config window_gap 10\nyabai -m config --space 3 window_gap 5\n"), true);
    free(edited);

    edited = config_file_text_with_option(text, NULL, "window_gap", "5");
    TEST_CHECK(edited && string_equals(edited, "yabai -m config window_gap 5\nyabai -m config --space 3 window_gap 20\n"), true);
    free(edited);

    // A label or a variable can be each space.
    TEST_CHECK(config_file_test_find_for_space("yabai -m config --space code window_gap 20\n", "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space("for i in 1 2; do yabai -m config --space $i window_gap 20; done\n", "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space("for i in 1 2; do yabai -m config --space $i window_gap 20; done\n", NULL), CONFIG_FILE_OPTION_NONE);

    // One line can have a command for a space and a command for all spaces.
    const char *both = "yabai -m config --space 3 window_gap 20; yabai -m config window_gap 10\n";
    TEST_CHECK(config_file_test_find_for_space(both, "3"), CONFIG_FILE_OPTION_COMPLEX);
    TEST_CHECK(config_file_test_find_for_space(both, NULL), CONFIG_FILE_OPTION_COMPLEX);
});

static bool config_file_test_move(const char *text, const char *expected, const char *gap, const char *layout)
{
    static const char *options[] = { "window_gap", "layout" };
    int offsets[2];
    int lengths[2];
    const char *values[] = { gap, layout };

    char *moved = config_file_text_without_simple_commands(text, options, 2, offsets, lengths);
    bool result = expected ? moved && string_equals(moved, expected) : moved == NULL;
    if (!result) printf("got: %s\n", moved ? moved : "(null)");

    for (int i = 0; moved && i < 2; ++i) {
        bool is_same = values[i] ? (int) strlen(values[i]) == lengths[i] && strncmp(text + offsets[i], values[i], lengths[i]) == 0 : lengths[i] == 0;
        if (!is_same) result = false;
    }

    free(moved);
    return result;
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

    // A line that depends on other lines stays, also at the first column.
    TEST_CHECK(config_file_test_move("if true; then\nyabai -m config window_gap 10\nfi\n", NULL, NULL, NULL), true);
    TEST_CHECK(config_file_test_move("if true; then echo; fi\nyabai -m config window_gap 10\n", "if true; then echo; fi\n", "10", NULL), true);

    // One command moves and the other stays.
    TEST_CHECK(config_file_test_move("yabai -m config layout $layout\nyabai -m config window_gap 10\n", "yabai -m config layout $layout\n", "10", NULL), true);
});

static const char *config_file_test_block[] = {
    "if [ \"$(hostname)\" = work ]; then\nyabai -m config window_gap 10\nfi\n",
    "for i in 1 2; do\nyabai -m config window_gap 10\ndone\n",
    "work() {\nyabai -m config window_gap 10\n}\n",
    "case $1 in\na)\nyabai -m config window_gap 10\n;;\nesac\n",
    "[ -n \"$WORK\" ] &&\n\n# Work\nyabai -m config window_gap 10\n",
    "cat <<-'EOT'\nyabai -m config window_gap 10\n\tEOT\n",
    "echo \"\nyabai -m config window_gap 10\n\"\n"
};

TEST_FUNC(config_file_keeps_the_commands_in_a_block,
{
    for (int i = 0; i < array_count(config_file_test_block); ++i) {
        TEST_CHECK(config_file_test_move(config_file_test_block[i], NULL, NULL, NULL), true);
        TEST_CHECK(config_file_test_find(config_file_test_block[i]), CONFIG_FILE_OPTION_COMPLEX);

        // The block ends, so the next command can move.
        char text[256];
        snprintf(text, sizeof(text), "%syabai -m config layout bsp\n", config_file_test_block[i]);
        TEST_CHECK(config_file_test_move(text, config_file_test_block[i], NULL, "bsp"), true);
    }
});

TEST_FUNC(config_file_copy_has_the_mode_of_the_file,
{
    @autoreleasepool {
        char old_config_file[sizeof(g_config_file)];
        snprintf(old_config_file, sizeof(old_config_file), "%s", g_config_file);

        char root[] = "/tmp/yabai-test-XXXXXX";
        TEST_CHECK(mkdtemp(root) != NULL, true);
        snprintf(g_config_file, sizeof(g_config_file), "%s/yabairc", root);
        TEST_CHECK(user_file_write(g_config_file, "old"), true);
        TEST_CHECK(chmod(g_config_file, 0700), 0);

        TEST_CHECK(config_file_remove_commands("old", "new"), true);

        struct stat info;
        NSString *copy = [@(g_config_file) stringByAppendingString:@".bak"];
        TEST_CHECK(stat([copy UTF8String], &info) == 0 && (info.st_mode & 07777) == 0700, true);
        TEST_CHECK([[NSString stringWithContentsOfFile:copy encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"old"], true);
        TEST_CHECK([config_file_read() isEqualToString:@"new"], true);

        [[NSFileManager defaultManager] removeItemAtPath:@(root) error:nil];
        snprintf(g_config_file, sizeof(g_config_file), "%s", old_config_file);
    }
});

TEST_FUNC(config_file_new_text_has_no_config_commands,
{
    @autoreleasepool {
        TEST_CHECK([config_file_new_text() hasPrefix:@"#!/usr/bin/env sh\n"], true);
        TEST_CHECK([config_file_new_text() containsString:@"yabai -m config"], false);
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

        // The comment of a command does not continue on the next line.
        rules = config_file_plain_rules("yabai -m rule --add app=Mail manage=off # off \\\nyabai -m config layout bsp\n", &new_text);
        TEST_CHECK((int) [rules count], 1);
        TEST_CHECK(string_equals(new_text, "yabai -m config layout bsp\n"), true);
        free(new_text);
        TEST_CHECK(config_file_plain_rules("# old \\\nyabai -m rule --add app=$X\nyabai -m rule --add app=Mail manage=off\n", NULL) == nil, true);

        // The last rule with a label wins in the config file, so the first one does not move.
        TEST_CHECK(config_file_plain_rules("yabai -m rule --add label=a app=One\nyabai -m rule --add label=\"a\" app=Two\n", NULL) == nil, true);
        TEST_CHECK((int) [config_file_plain_rules("yabai -m rule --add label=a app=One\nyabai -m rule --add label=ab app=Two\n", NULL) count], 2);
        TEST_CHECK(config_file_plain_rules("yabai -m rule --add label=app:Mail app=Mail\n", NULL) == nil, true);
        TEST_CHECK(config_file_plain_rules("yabai -m rule --add label=file:1 app=Mail\n", NULL) == nil, true);
    }
});

static bool config_file_test_rule_moves(const char *before, const char *after)
{
    NSString *text = [NSString stringWithFormat:@"%s\nyabai -m rule --add app=Mail manage=off\n%s\n", before, after];
    return config_file_plain_rules([text UTF8String], NULL) != nil;
}

TEST_FUNC(config_file_keeps_a_rule_that_depends_on_other_lines,
{
    @autoreleasepool {
        TEST_CHECK(config_file_test_rule_moves("if true; then", "fi"), false);
        TEST_CHECK(config_file_test_rule_moves("if true\nthen\necho done fi", "fi"), false);
        TEST_CHECK(config_file_test_rule_moves("for x in a b; do", "done"), false);
        TEST_CHECK(config_file_test_rule_moves("while read -r x\ndo", "done < file"), false);
        TEST_CHECK(config_file_test_rule_moves("case $x in\na|b)", ";;\nesac"), false);
        TEST_CHECK(config_file_test_rule_moves("rules() {", "}"), false);
        TEST_CHECK(config_file_test_rule_moves("function rules\n{", "}"), false);
        TEST_CHECK(config_file_test_rule_moves("(cd /tmp", ")"), false);
        TEST_CHECK(config_file_test_rule_moves("x=$(", ")"), false);
        TEST_CHECK(config_file_test_rule_moves("cat <<EOF", "EOF"), false);
        TEST_CHECK(config_file_test_rule_moves("cat <<-'EOF' > file", "\tEOF"), false);
        TEST_CHECK(config_file_test_rule_moves("echo \"text", "\""), false);
        TEST_CHECK(config_file_test_rule_moves("awk '", "'"), false);
        TEST_CHECK(config_file_test_rule_moves("true &&", ""), false);
        TEST_CHECK(config_file_test_rule_moves("false ||\n# comment\n", ""), false);

        // The block ends before the rule.
        TEST_CHECK(config_file_test_rule_moves("if true; then echo; fi", ""), true);
        TEST_CHECK(config_file_test_rule_moves("for x in a; do\n  if true; then\n    echo $x\n  fi\ndone", ""), true);
        TEST_CHECK(config_file_test_rule_moves("case $x in\n  a) echo ;;\n  *) echo ;;\nesac", ""), true);
        TEST_CHECK(config_file_test_rule_moves("rules() { echo; }\nother(){\n  echo\n}", ""), true);
        TEST_CHECK(config_file_test_rule_moves("x=$(yabai -m query --spaces | jq '.[0].index')", ""), true);
        TEST_CHECK(config_file_test_rule_moves("cat <<-EOF\n  if\n\tEOF", ""), true);
        TEST_CHECK(config_file_test_rule_moves("# don't stop if (a)", ""), true);
        TEST_CHECK(config_file_test_rule_moves("echo if; echo \"it's\" ${HOME} >&2", ""), true);
        TEST_CHECK(config_file_test_rule_moves("yabai -m signal --add event=window_focused action=\"echo '{' \\\" if\" &", ""), true);
    }
});
