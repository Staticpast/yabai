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
    view.available_width = 1400;
    TEST_CHECK(window_node_get_split(&view, view.root), SPLIT_X);
});
