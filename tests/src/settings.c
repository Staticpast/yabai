TEST_FUNC(settings_finds_the_settings_that_a_message_changes,
{
    uint32_t layout  = 1u << SETTING_LAYOUT;
    uint32_t padding = 1u << SETTING_PADDING;

    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0"), layout);
    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0mouse_action1\0move\0top_padding\00012\0"), layout | padding);
    TEST_CHECK(settings_changed_by_message("config\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0mouse_action1\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0--space\0001\0layout\0bsp\0"), 0);
    TEST_CHECK(settings_changed_by_message("space\0layout\0bsp\0"), 0);
    TEST_CHECK(settings_changed_by_message(""), 0);
});

TEST_FUNC(settings_config_message_changes_its_setting,
{
    char message[32];

    TEST_CHECK(settings_config_message("window_gap", "10", message, sizeof(message)), true);
    TEST_CHECK(settings_changed_by_message(message), 1u << SETTING_GAP);

    TEST_CHECK(settings_config_message("window_gap", "", message, sizeof(message)), true);
    TEST_CHECK(settings_changed_by_message(message), 0);

    TEST_CHECK(settings_config_message("window_gap", "10", message, 8), false);
});

static bool settings_test_edit(const char *text, enum setting setting, const char *value, const char *expected)
{
    char *edited = settings_edit_config(text, setting, value);
    bool result = expected ? edited && string_equals(edited, expected) : edited == NULL;
    if (!result) printf("got: %s\n", edited ? edited : "(null)");
    free(edited);
    return result;
}

TEST_FUNC(settings_edits_plain_values_in_the_config_file,
{
    TEST_CHECK(settings_test_edit("yabai -m config layout bsp\n", SETTING_LAYOUT, "float", "yabai -m config layout float\n"), true);
    TEST_CHECK(settings_test_edit("yabai -m config layout bsp", SETTING_LAYOUT, "float", "yabai -m config layout float"), true);

    // Comments, spaces and the other lines stay.
    TEST_CHECK(settings_test_edit("#!/usr/bin/env sh\n# layout bsp\nyabai -m config  window_gap   10 # window_gap 5\necho $HOME\n", SETTING_GAP, "8",
                                  "#!/usr/bin/env sh\n# layout bsp\nyabai -m config  window_gap   8 # window_gap 5\necho $HOME\n"), true);

    // One command with more lines.
    TEST_CHECK(settings_test_edit("yabai -m config \\\n  external_bar off:40:0 \\\n  layout bsp \\\n  window_gap 06\n", SETTING_LAYOUT, "stack",
                                  "yabai -m config \\\n  external_bar off:40:0 \\\n  layout stack \\\n  window_gap 06\n"), true);

    // The padding has four options.
    TEST_CHECK(settings_test_edit("yabai -m config top_padding 1\nyabai -m config bottom_padding 2\nyabai -m config left_padding 3\nyabai -m config right_padding 4\n", SETTING_PADDING, "12",
                                  "yabai -m config top_padding 12\nyabai -m config bottom_padding 12\nyabai -m config left_padding 12\nyabai -m config right_padding 12\n"), true);

    // A command for a space has an option with another name.
    TEST_CHECK(settings_test_edit("yabai -m config layout bsp\nyabai -m space 2 --layout float\n", SETTING_LAYOUT, "stack",
                                  "yabai -m config layout stack\nyabai -m space 2 --layout float\n"), true);
});

TEST_FUNC(settings_does_not_edit_values_that_are_not_plain,
{
    TEST_CHECK(settings_test_edit("", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("# yabai -m config window_gap 10\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap $gap\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap \"10\"\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap 10 && echo done\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("if true; then\n    yabai -m config window_gap 10\nfi\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap 10\nyabai -m config window_gap 12\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config window_gap 10\nyabai -m config \"window_gap\" $gap\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config --space 1 window_gap 10\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config mouse_action1 window_gap\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("#!/usr/bin/python3\nyabai -m config window_gap 10\n", SETTING_GAP, "8", NULL), true);
    TEST_CHECK(settings_test_edit("yabai -m config top_padding 10\n", SETTING_PADDING, "8", NULL), true);
});
