TEST_FUNC(centered_width_grows_with_the_columns,
{
    // One column width for a laptop, a large display and an ultrawide display.
    TEST_CHECK(view_centered_width(1800, 1, 1400, 10), 1400);
    TEST_CHECK(view_centered_width(1800, 2, 1400, 10), 1800);
    TEST_CHECK(view_centered_width(2560, 1, 1400, 10), 1400);
    TEST_CHECK(view_centered_width(2560, 2, 1400, 10), 2560);
    TEST_CHECK(view_centered_width(3840, 1, 1400, 10), 1400);
    TEST_CHECK(view_centered_width(3840, 2, 1400, 10), 2810);
    TEST_CHECK(view_centered_width(3840, 3, 1400, 10), 3840);
    TEST_CHECK(view_centered_width(1200, 1, 1400, 10), 1200);
    TEST_CHECK(view_centered_width(1800, 1, 0, 10), 1800);
});

TEST_FUNC(centered_layout_counts_the_columns_side_by_side,
{
    struct window_node *root = test_leaf_node(NULL, 1);
    TEST_CHECK(window_node_column_count(root), 1);

    root->split = SPLIT_Y;
    root->left  = test_leaf_node(root, 1);
    root->right = test_leaf_node(root, 2);
    TEST_CHECK(window_node_column_count(root), 2);

    // Two windows on top of each other are one column.
    root->right->split = SPLIT_X;
    root->right->left  = test_leaf_node(root->right, 2);
    root->right->right = test_leaf_node(root->right, 3);
    TEST_CHECK(window_node_column_count(root), 2);

    root->right->split = SPLIT_Y;
    TEST_CHECK(window_node_column_count(root), 3);
});

TEST_FUNC(centered_layout_adds_a_column_while_it_has_space,
{
    g_space_manager.split_type = SPLIT_AUTO;
    g_space_manager.centered_column_width = 1400;
    struct view view = {0};
    view.is_centered = true;
    view.available_width = 3840;
    view.root = test_leaf_node(NULL, 1);

    // The column is higher than it is wide.
    view.root->area.w = 1400;
    view.root->area.h = 1600;
    TEST_CHECK(window_node_get_split(&view, view.root), SPLIT_Y);

    view.is_centered = false;
    TEST_CHECK(window_node_get_split(&view, view.root), SPLIT_X);

    view.is_centered = true;
    view.is_centered_by_user = true;
    view.available_width = 1400;
    TEST_CHECK(window_node_get_split(&view, view.root), SPLIT_X);
});

TEST_FUNC(centered_layout_needs_a_wide_display,
{
    g_space_manager.centered_column_width = 1400;
    struct view view = {0};
    view.is_centered = true;

    view.available_width = 1800;
    TEST_CHECK(view_is_centered(&view), false);
    view.available_width = 2560;
    TEST_CHECK(view_is_centered(&view), true);

    // A display of 2560 points has 2540 points between the edges.
    g_space_manager.centered_column_width = 1700;
    view.available_width = 2540;
    TEST_CHECK(view_is_centered(&view), true);
    g_space_manager.centered_column_width = 1400;

    view.available_width = 1800;
    view.is_centered_by_user = true;
    TEST_CHECK(view_is_centered(&view), true);

    view.is_centered = false;
    TEST_CHECK(view_is_centered(&view), false);
});

TEST_FUNC(centered_layout_has_equal_columns,
{
    g_space_manager.centered_column_width = 1400;
    struct view view = {0};
    view.is_centered = true;
    view.available_width = 3840;

    struct window_node *root = test_leaf_node(NULL, 1);
    root->split = SPLIT_Y;
    root->left  = test_leaf_node(root, 1);
    root->right = test_leaf_node(root, 2);
    root->right->split = SPLIT_Y;
    root->right->left  = test_leaf_node(root->right, 2);
    root->right->right = test_leaf_node(root->right, 3);
    view.root = root;

    root->area.w = view_layout_width(&view);
    root->area.h = 1600;
    TEST_CHECK((int) root->area.w, 3840);

    window_node_balance(root, SPLIT_Y);
    window_node_update(&view, root);
    TEST_CHECK(abs((int) root->left->area.w - 1280) <= 1, true);
    TEST_CHECK(abs((int) root->right->left->area.w - 1280) <= 1, true);
    TEST_CHECK(abs((int) root->right->right->area.w - 1280) <= 1, true);
});

static int centered_test_parse(char *text)
{
    int width = -1;
    struct token token = { .text = text, .length = strlen(text) };
    return parse_centered_column_width(token, 1400, &width) ? width : -1;
}

TEST_FUNC(centered_column_width_can_change_by_a_step,
{
    TEST_CHECK(centered_test_parse("1200"), 1200);
    TEST_CHECK(centered_test_parse("+100"), 1500);
    TEST_CHECK(centered_test_parse("-100"), 1300);
    TEST_CHECK(centered_test_parse("+"), -1);
    TEST_CHECK(centered_test_parse("wide"), -1);
    TEST_CHECK(centered_test_parse("9999999999"), -1);
});

TEST_FUNC(centered_layout_has_space_on_all_sides,
{
    struct area area = {0};
    area.x = 10;
    area.y = 50;
    area.w = 2540;
    area.h = 1000;

    view_center_area(&area, 1400, 0.8f);
    TEST_CHECK((int) area.x, 580);
    TEST_CHECK((int) area.w, 1400);
    TEST_CHECK(abs((int) area.y - 150) <= 1, true);
    TEST_CHECK(abs((int) area.h - 800) <= 1, true);

    // A layout that fills the display.
    area.x = 10;
    area.y = 50;
    area.w = 2540;
    area.h = 1000;
    view_center_area(&area, 2540, 0.8f);
    TEST_CHECK((int) area.y, 50);
    TEST_CHECK((int) area.h, 1000);
});
