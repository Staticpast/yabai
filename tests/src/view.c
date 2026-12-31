static bool view_test_order_is(struct view *view, uint32_t a, uint32_t b, uint32_t c, uint32_t d)
{
    uint32_t expected[] = { a, b, c, d };
    int count = 0;
    uint32_t *list = view_find_window_list(view, &count);
    bool result = count == 4 && memcmp(list, expected, sizeof(expected)) == 0;
    ts_reset();
    return result;
}

static struct area view_test_area(struct view *view, uint32_t wid)
{
    window_node_update(view, view->root);
    return view_find_window_node(view, wid)->area;
}

static bool view_test_ratio_is(struct window_node *node, float ratio)
{
    return fabsf(node->ratio - ratio) < 0.001f;
}

static struct window_node *view_test_add(struct view *view, uint32_t wid)
{
    struct window window = test_window(wid);
    return view_add_window_node(view, &window);
}

static uint32_t view_test_split_window(enum window_insertion_point insertion_point, uint32_t focused_wid)
{
    struct view view = test_view();
    g_space_manager.window_insertion_point = insertion_point;
    g_window_manager.focused_window_id = focused_wid;

    struct window_node *node = view_test_add(&view, 50);
    g_space_manager.window_insertion_point = INSERT_FOCUSED;
    g_window_manager.focused_window_id = 0;
    return node->left->window_list[0] == 50 ? node->right->window_list[0] : node->left->window_list[0];
}

TEST_FUNC(view_leafs_are_in_the_same_order_in_both_directions,
{
    // The mirror puts the nested nodes at the left.
    struct view view = test_view();
    window_node_mirror(view.root, SPLIT_Y);

    int count = 0;
    uint32_t *list = view_find_window_list(&view, &count);
    TEST_CHECK(count, 4);

    struct window_node *node = window_node_find_last_leaf(view.root);
    for (int i = count - 1; i >= 0; --i) {
        TEST_CHECK(node->window_list[0], list[i]);
        node = window_node_find_prev_leaf(node);
    }
    TEST_CHECK(node == NULL, true);
    ts_reset();
});

TEST_FUNC(view_rotate_turns_the_layout,
{
    struct view view = test_view();

    // The window at the left moves to the bottom and keeps its part of the space.
    window_node_rotate(view.root, 90);
    struct area area = view_test_area(&view, 10);
    TEST_CHECK((int) area.w, 1000);
    TEST_CHECK((int) area.y, 560);
    TEST_CHECK((int) area.h, 240);

    window_node_rotate(view.root, 270);
    TEST_CHECK(view_test_order_is(&view, 10, 20, 30, 40), true);
    TEST_CHECK(view.root->split, SPLIT_Y);
    TEST_CHECK(view_test_ratio_is(view.root, 0.3f), true);

    window_node_rotate(view.root, 180);
    TEST_CHECK(view_test_order_is(&view, 40, 30, 20, 10), true);
    TEST_CHECK(view.root->split, SPLIT_Y);
    TEST_CHECK(view_test_ratio_is(view.root, 0.7f), true);
});

TEST_FUNC(view_mirror_changes_one_axis,
{
    struct view view = test_view();
    window_node_mirror(view.root, SPLIT_Y);
    TEST_CHECK(view_test_order_is(&view, 20, 40, 30, 10), true);

    view = test_view();
    window_node_mirror(view.root, SPLIT_X);
    TEST_CHECK(view_test_order_is(&view, 10, 30, 40, 20), true);
});

TEST_FUNC(view_balance_gives_each_column_the_same_width,
{
    // Three columns. The last column has 30 above 40.
    struct view view = test_view();
    view.root->right->split = SPLIT_Y;
    view.root->right->right->split = SPLIT_X;
    window_node_balance(view.root, SPLIT_Y);

    TEST_CHECK(view_test_ratio_is(view.root, 1.0f / 3.0f), true);
    TEST_CHECK(view_test_ratio_is(view.root->right, 0.5f), true);

    // The other axis stays.
    TEST_CHECK(view_test_ratio_is(view.root->right->right, 0.4f), true);
});

TEST_FUNC(view_equalize_changes_one_axis,
{
    struct view view = test_view();
    window_node_equalize(view.root, SPLIT_Y);
    TEST_CHECK(view_test_ratio_is(view.root, 0.5f), true);
    TEST_CHECK(view_test_ratio_is(view.root->right, 0.7f), true);
    TEST_CHECK(view_test_ratio_is(view.root->right->right, 0.5f), true);
});

TEST_FUNC(view_gap_is_between_the_windows,
{
    struct view view = test_view();
    view.window_gap = 10;
    view_set_flag(&view, VIEW_ENABLE_GAP);

    struct area left  = view_test_area(&view, 10);
    struct area right = view_test_area(&view, 20);
    TEST_CHECK((int) left.x, 0);
    TEST_CHECK((int) (right.x - (left.x + left.w)), 10);
    TEST_CHECK((int) (right.x + right.w), 1000);
});

TEST_FUNC(view_splits_the_window_at_the_insertion_point,
{
    TEST_CHECK(view_test_split_window(INSERT_FIRST, 30), 10);
    TEST_CHECK(view_test_split_window(INSERT_LAST, 30), 40);
    TEST_CHECK(view_test_split_window(INSERT_FOCUSED, 30), 30);

    // The view does not have the focused window, so it splits the leaf nearest to the root.
    TEST_CHECK(view_test_split_window(INSERT_FOCUSED, 99), 10);
});

static struct view view_test_stack(uint32_t wid)
{
    return (struct view) { .layout = VIEW_STACK, .root = test_leaf_node(NULL, wid) };
}

TEST_FUNC(view_stack_adds_a_window_after_the_active_window,
{
    struct view view = view_test_stack(10);
    view_test_add(&view, 20);
    view_test_add(&view, 30);

    // Select the first window.
    view.root->window_order[0] = 10;
    view.root->window_order[1] = 30;
    view.root->window_order[2] = 20;
    view_test_add(&view, 40);

    TEST_CHECK(view_test_order_is(&view, 10, 40, 20, 30), true);
    TEST_CHECK(view.root->window_order[0], 40);
});

TEST_FUNC(view_stack_has_no_window_limit,
{
    struct view view = view_test_stack(1);
    for (uint32_t wid = 2; wid <= 100; ++wid) view_test_add(&view, wid);

    TEST_CHECK(view.root->window_count, 100);
    for (int i = 0; i < 100; ++i) {
        TEST_CHECK(view.root->window_list[i], i + 1);
        TEST_CHECK(view.root->window_order[i], 100 - i);
    }

    // A split moves the stack to a child, and the removal of the new window moves it back.
    view.layout = VIEW_BSP;
    view_test_add(&view, 101);
    TEST_CHECK(view.root->window_count, 0);

    struct window window = test_window(101);
    view_remove_window_node(&view, &window);
    TEST_CHECK(view.root->window_count, 100);
    TEST_CHECK(view.root->window_list[99], 100);
});
