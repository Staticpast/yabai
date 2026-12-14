TEST_FUNC(settings_finds_the_settings_that_a_message_changes,
{
    uint32_t layout  = 1u << SETTING_LAYOUT;
    uint32_t padding = 1u << SETTING_TOP_PADDING;

    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0"), layout);
    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0window_shadow\0move\0top_padding\00012\0"), layout | padding);
    TEST_CHECK(settings_changed_by_message("config\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0window_shadow\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0--space\0001\0layout\0bsp\0"), layout);
    TEST_CHECK(string_equals(settings_message_space("config\0--space\0001\0layout\0bsp\0"), "1"), true);
    TEST_CHECK(settings_message_space("config\0layout\0bsp\0") == NULL, true);
    TEST_CHECK(settings_changed_by_message("space\0layout\0bsp\0"), 0);
    TEST_CHECK(settings_changed_by_message(""), 0);
});

TEST_FUNC(settings_config_message_changes_its_setting,
{
    char message[32];
    const char *change[4];
    change[0] = "config";
    change[1] = "window_gap";
    change[2] = "10";
    change[3] = NULL;

    TEST_CHECK(command_message(change, message, sizeof(message)), true);
    TEST_CHECK(settings_changed_by_message(message), 1u << SETTING_GAP);

    change[2] = "";
    TEST_CHECK(command_message(change, message, sizeof(message)), true);
    TEST_CHECK(settings_changed_by_message(message), 0);

    TEST_CHECK(command_message(change, message, 8), false);
});

TEST_FUNC(settings_converts_numbers_and_values,
{
    char value[16];

    settings_value_from_number(SETTING_SPLIT_RATIO, 50, value, sizeof(value));
    TEST_CHECK(string_equals(value, "0.50"), true);
    settings_value_from_number(SETTING_MENUBAR_OPACITY, 100, value, sizeof(value));
    TEST_CHECK(string_equals(value, "1.00"), true);
    settings_value_from_number(SETTING_GAP, 10, value, sizeof(value));
    TEST_CHECK(string_equals(value, "10"), true);

    TEST_CHECK(settings_number_from_value(SETTING_SPLIT_RATIO, "0.3500"), 35);
    TEST_CHECK(settings_number_from_value(SETTING_MENUBAR_OPACITY, "1.0000"), 100);
    TEST_CHECK(settings_number_from_value(SETTING_GAP, "10"), 10);

    TEST_CHECK(string_equals(settings_accepted_value(SETTING_FOCUS_FOLLOWS_MOUSE, "disabled"), "off"), true);
    TEST_CHECK(string_equals(settings_accepted_value(SETTING_BALANCE, "vertical"), "y-axis"), true);
    TEST_CHECK(string_equals(settings_accepted_value(SETTING_SPLIT_TYPE, "vertical"), "vertical"), true);
});

TEST_FUNC(settings_control_uses_the_file_and_the_start,
{
    uint32_t gap    = 1u << SETTING_GAP;
    uint32_t layout = 1u << SETTING_LAYOUT;
    uint32_t all    = gap | layout;

    // The file is new, so its commands did not run.
    struct settings_control control = settings_control_of("yabai -m config window_gap 10\nyabai -m config layout $layout\n", NULL, all, 0);
    TEST_CHECK(control.in_file, gap);
    TEST_CHECK(control.locked, layout);

    // The file runs another script.
    control = settings_control_of("sh other.sh\n", NULL, all, gap);
    TEST_CHECK(control.in_file, 0);
    TEST_CHECK(control.locked, gap);

    // A command for one space has no effect on the other spaces.
    const char *text = "yabai -m config --space 3 layout $layout\n";
    TEST_CHECK(settings_control_of(text, "3", all, 0).locked, layout);
    TEST_CHECK(settings_control_of(text, "4", all, 0).locked, 0);
    TEST_CHECK(settings_control_of(text, NULL, all, 0).locked, 0);

    control = settings_control_of(NULL, NULL, all, 0);
    TEST_CHECK(control.in_file | control.locked, 0);
});
