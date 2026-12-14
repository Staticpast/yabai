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

TEST_FUNC(settings_knows_the_commands_of_the_config_file,
{
    int layout = 1u << SETTING_LAYOUT;
    int gap = 1u << SETTING_GAP;
    int sockets[2];
    TEST_CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, sockets), 0);

    TEST_CHECK(settings_process_has_parent(getpid(), getpid()), true);
    TEST_CHECK(settings_process_has_parent(getpid(), getppid()), true);
    TEST_CHECK(settings_process_has_parent(getppid(), getpid()), false);
    TEST_CHECK(settings_process_has_parent(getpid(), 0), false);
    TEST_CHECK(settings_process_has_parent(getpid(), 1), false);

    // The config file does not run, so the command is from another process.
    g_settings_set_at_start = 0;
    settings_message_received("config\0layout\0bsp\0", sockets[0]);
    TEST_CHECK((int) g_settings_set_at_start, 0);

    // The process at the other end of the socket is this process.
    __atomic_store_n(&g_settings_config_file_pid, getpid(), __ATOMIC_RELEASE);
    settings_message_received("config\0layout\0bsp\0", sockets[0]);
    settings_message_received("config\0--space\0003\0window_gap\0004\0", sockets[0]);
    TEST_CHECK((int) g_settings_set_at_start, layout);
    TEST_CHECK((int) settings_set_at_start_for_space(3), gap);
    TEST_CHECK((int) settings_set_at_start_for_space(4), 0);

    // A label can be each space.
    settings_message_received("config\0--space\0code\0layout\0bsp\0", sockets[0]);
    TEST_CHECK((int) settings_set_at_start_for_space(3), gap | layout);
    TEST_CHECK((int) settings_set_at_start_for_space(4), layout);

    // A socket that is not open has no process.
    close(sockets[0]);
    close(sockets[1]);
    settings_message_received("config\0window_gap\0004\0", sockets[0]);
    TEST_CHECK((int) g_settings_set_at_start, layout);

    __atomic_store_n(&g_settings_config_file_pid, 0, __ATOMIC_RELEASE);
    g_settings_set_at_start = 0;
    [g_settings_set_at_start_for_space removeAllObjects];
});

TEST_FUNC(settings_locks_the_options_of_the_config_file,
{
    uint32_t gap    = 1u << SETTING_GAP;
    uint32_t layout = 1u << SETTING_LAYOUT;
    uint32_t all    = gap | layout;

    // A plain line and a line with a variable give a lock.
    TEST_CHECK(settings_locked("yabai -m config window_gap 10\nyabai -m config layout $layout\n", NULL, all, 0), all);
    TEST_CHECK(settings_locked("yabai -m config window_gap 10\n", NULL, all, 0), gap);
    TEST_CHECK(settings_locked("yabai -m config window_gap 10\n", NULL, layout, 0), 0);

    // Another script of the config file set the option at the start.
    TEST_CHECK(settings_locked("sh other.sh\n", NULL, all, gap), gap);
    TEST_CHECK(settings_locked("sh other.sh\n", NULL, layout, gap), 0);

    // A command for one space gives a lock only for that space.
    const char *text = "yabai -m config --space 3 layout float\n";
    TEST_CHECK(settings_locked(text, "3", all, 0), layout);
    TEST_CHECK(settings_locked(text, "4", all, 0), 0);
    TEST_CHECK(settings_locked(text, NULL, all, 0), 0);

    // There is no config file.
    TEST_CHECK(settings_locked(NULL, NULL, all, 0), 0);
    TEST_CHECK(settings_locked(NULL, NULL, all, layout), layout);
});

TEST_FUNC(settings_applies_the_values_of_the_settings_file,
{
    @autoreleasepool {
        bool was_verbose = g_verbose;
        bool had_mouse_follows_focus = g_window_manager.enable_mff;

        // The config file controls the second setting, so a change to the settings file does not apply.
        g_verbose = false;
        g_window_manager.enable_mff = false;
        settings_apply_values((@{ @(SETTING_DEBUG_OUTPUT): @"on", @(SETTING_MOUSE_FOLLOWS_FOCUS): @"on" }), 1u << SETTING_MOUSE_FOLLOWS_FOCUS);
        TEST_CHECK(g_verbose, true);
        TEST_CHECK(g_window_manager.enable_mff, false);

        // A value that the command does not accept changes nothing. An empty value is not a query.
        settings_apply_values((@{ @(SETTING_DEBUG_OUTPUT): @"maybe" }), 0);
        TEST_CHECK(g_verbose, true);
        settings_apply_values((@{ @(SETTING_DEBUG_OUTPUT): @"" }), 0);
        TEST_CHECK(g_verbose, true);

        g_verbose = was_verbose;
        g_window_manager.enable_mff = had_mouse_follows_focus;
    }
});
