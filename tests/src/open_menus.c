static struct window_manager open_menus_test_manager(void)
{
    struct window_manager wm = {0};
    table_init(&wm.application, 4, hash_wm, compare_wm);
    return wm;
}

TEST_FUNC(open_menu_counts_the_menu_of_yabai,
{
    struct window_manager wm = open_menus_test_manager();
    window_manager_menu_opened(&wm, getpid());
    TEST_CHECK(window_manager_is_menu_open(&wm), true);
    window_manager_menu_closed(&wm, getpid());
    TEST_CHECK(window_manager_is_menu_open(&wm), false);
    table_free(&wm.application);
});

TEST_FUNC(open_menu_ignores_a_close_without_an_open,
{
    struct window_manager wm = open_menus_test_manager();
    struct application application = { .pid = 1 };
    window_manager_add_application(&wm, &application);

    window_manager_menu_closed(&wm, 1);
    window_manager_menu_opened(&wm, 1);
    TEST_CHECK(window_manager_is_menu_open(&wm), true);
    table_free(&wm.application);
});

TEST_FUNC(open_menu_goes_away_with_its_application,
{
    struct window_manager wm = open_menus_test_manager();
    struct application application = { .pid = 1 };
    window_manager_add_application(&wm, &application);

    window_manager_menu_opened(&wm, 1);
    TEST_CHECK(window_manager_is_menu_open(&wm), true);
    window_manager_remove_application(&wm, 1);
    TEST_CHECK(window_manager_is_menu_open(&wm), false);

    // A late event of the application does nothing.
    window_manager_menu_opened(&wm, 1);
    TEST_CHECK(window_manager_is_menu_open(&wm), false);
    table_free(&wm.application);
});

TEST_FUNC(open_menus_can_be_cleared,
{
    struct window_manager wm = open_menus_test_manager();
    struct application application = { .pid = 1 };
    window_manager_add_application(&wm, &application);

    window_manager_menu_opened(&wm, 1);
    window_manager_menu_opened(&wm, getpid());
    window_manager_clear_open_menus(&wm);
    TEST_CHECK(window_manager_is_menu_open(&wm), false);
    table_free(&wm.application);
});
