TEST_FUNC(settings_finds_the_settings_that_a_message_changes,
{
    uint32_t layout  = 1u << SETTING_LAYOUT;
    uint32_t padding = 1u << SETTING_TOP_PADDING;

    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0"), layout);
    TEST_CHECK(settings_changed_by_message("config\0layout\0bsp\0window_shadow\0move\0top_padding\00012\0"), layout | padding);
    TEST_CHECK(settings_changed_by_message("config\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0window_shadow\0layout\0"), 0);
    TEST_CHECK(settings_changed_by_message("config\0--space\0001\0layout\0bsp\0"), layout);
    TEST_CHECK(settings_message_is_for_space("config\0--space\0001\0layout\0bsp\0"), true);
    TEST_CHECK(settings_message_is_for_space("config\0layout\0bsp\0"), false);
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
