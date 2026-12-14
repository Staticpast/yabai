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

TEST_FUNC(menu_bar_new_config_path_matches_the_search_order,
{
    char path[64];

    TEST_CHECK(menu_bar_new_config_path("/x", "/home", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/x/yabai/yabairc"), true);

    TEST_CHECK(menu_bar_new_config_path("", "/home", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/home/.config/yabai/yabairc"), true);

    TEST_CHECK(menu_bar_new_config_path(NULL, NULL, path, sizeof(path)), false);
    TEST_CHECK(menu_bar_new_config_path(NULL, "/home", path, 8), false);
});

static bool menu_bar_test_pattern_matches(const char *app, const char *name)
{
    char pattern[MAXLEN];
    regex_t regex;
    if (!preferences_app_pattern(app, pattern, sizeof(pattern))) return false;
    if (regcomp(&regex, pattern, REG_EXTENDED) != 0) return false;

    bool result = regex_match(true, &regex, name) == REGEX_MATCH_YES;
    regfree(&regex);
    return result;
}

TEST_FUNC(menu_bar_app_pattern_matches_only_the_name,
{
    TEST_CHECK(menu_bar_test_pattern_matches("Notes", "Notes"), true);
    TEST_CHECK(menu_bar_test_pattern_matches("Notes", "Notes Helper"), false);
    TEST_CHECK(menu_bar_test_pattern_matches("a.b", "aXb"), false);

    const char *special = "A\\B (1) [2] {3} ^$.*+?|";
    TEST_CHECK(menu_bar_test_pattern_matches(special, special), true);

    char pattern[6];
    TEST_CHECK(preferences_app_pattern("Notes", pattern, sizeof(pattern)), false);
});
