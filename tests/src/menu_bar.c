TEST_FUNC(menu_bar_kind_uses_fullscreen_before_the_layout,
{
    struct view view = { .layout = VIEW_FLOAT };
    TEST_CHECK(menu_bar_kind_for_space(false, true, &view), MENU_BAR_KIND_FULLSCREEN);
    TEST_CHECK(menu_bar_kind_for_space(true, false, &view), MENU_BAR_KIND_FLOAT);

    view.layout = VIEW_BSP;
    TEST_CHECK(menu_bar_kind_for_space(true, false, &view), MENU_BAR_KIND_BSP);

    view.layout = VIEW_STACK;
    TEST_CHECK(menu_bar_kind_for_space(true, false, &view), MENU_BAR_KIND_STACK);

    TEST_CHECK(menu_bar_kind_for_space(true, false, NULL), MENU_BAR_KIND_UNKNOWN);
    TEST_CHECK(menu_bar_kind_for_space(false, false, &view), MENU_BAR_KIND_UNKNOWN);
});

TEST_FUNC(menu_bar_space_falls_back_to_the_active_display,
{
    struct menu_bar_state state = { 0 };
    TEST_CHECK((int) menu_bar_space_for_display(&state, 1).sid, 0);

    state.count = 2;
    state.active = 1;
    state.space[0].did = 1;
    state.space[0].sid = 10;
    state.space[1].did = 2;
    state.space[1].sid = 20;

    TEST_CHECK((int) menu_bar_space_for_display(&state, 1).sid, 10);
    TEST_CHECK((int) menu_bar_space_for_display(&state, 0).sid, 20);
    TEST_CHECK((int) menu_bar_space_for_display(&state, 3).sid, 20);
});
