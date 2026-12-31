TEST_FUNC(view_swap_node_window_single,
{
    struct window_node root = {0};
    struct view view = { .root = &root };
    window_node_set_window(&root, 10);

    TEST_CHECK(view_swap_node_window(&view, 10, 20), true);
    TEST_CHECK(root.window_count, 1);
    TEST_CHECK(root.window_list[0], 20);
    TEST_CHECK(root.window_order[0], 20);

    TEST_CHECK(view_swap_node_window(&view, 10, 30), false);
    TEST_CHECK(root.window_list[0], 20);
});

TEST_FUNC(view_swap_node_window_stack,
{
    struct window_node root = {0};
    struct view view = { .root = &root };
    window_node_reserve(&root, 3);
    root.window_count = 3;
    for (int i = 0; i < 3; ++i) {
        root.window_list[i]  = 10 + i;
        root.window_order[i] = 12 - i;
    }

    TEST_CHECK(view_swap_node_window(&view, 11, 20), true);
    TEST_CHECK(root.window_list[0], 10);
    TEST_CHECK(root.window_list[1], 20);
    TEST_CHECK(root.window_list[2], 12);
    TEST_CHECK(root.window_order[0], 12);
    TEST_CHECK(root.window_order[1], 20);
    TEST_CHECK(root.window_order[2], 10);
});

TEST_FUNC(view_swap_node_window_insertion_point,
{
    struct window_node root = {0};
    struct view view = { .root = &root };
    window_node_reserve(&root, 2);
    root.window_count    = 2;
    root.window_list[0]  = 10;
    root.window_list[1]  = 11;
    root.window_order[0] = 10;
    root.window_order[1] = 11;

    view.insertion_point = 10;
    TEST_CHECK(view_swap_node_window(&view, 11, 20), true);
    TEST_CHECK(view.insertion_point, 10);
    TEST_CHECK(view_swap_node_window(&view, 10, 30), true);
    TEST_CHECK(view.insertion_point, 30);
});
