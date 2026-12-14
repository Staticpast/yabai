static struct window window_slot_test_window(uint32_t wid)
{
    struct window window = { .id = wid };
    return window;
}

static void window_slot_test_split(struct window_node *node, enum window_node_split split, float ratio, struct window_node *left, struct window_node *right)
{
    node->window_count = 0;
    node->split = split;
    node->ratio = ratio;
    node->left  = left;
    node->right = right;
    left->parent  = node;
    right->parent = node;
}

//
// 10 | 20
//    | -------
//    | 30 | 40
//

static struct view window_slot_test_view(void)
{
    g_space_manager.split_ratio = 0.5f;
    g_space_manager.window_zoom_persist = true;
    g_window_manager.focused_window_id = 0;

    struct window_node *root  = test_leaf_node(NULL, 0);
    struct window_node *right = test_leaf_node(NULL, 0);
    struct window_node *lower = test_leaf_node(NULL, 0);
    root->area = (struct area) { 0, 0, 1000, 800 };

    window_slot_test_split(lower, SPLIT_Y, 0.4f, test_leaf_node(NULL, 30), test_leaf_node(NULL, 40));
    window_slot_test_split(right, SPLIT_X, 0.7f, test_leaf_node(NULL, 20), lower);
    window_slot_test_split(root,  SPLIT_Y, 0.3f, test_leaf_node(NULL, 10), right);

    struct view view = { .sid = 1, .layout = VIEW_BSP, .root = root };
    window_node_update(&view, root);
    return view;
}

static void window_slot_test_leave(struct view *view, struct window *window)
{
    view_save_window_slot(view, window);
    view_remove_window_node(view, window);
}

static bool window_slot_test_area_is_equal(struct view *a, struct view *b, uint32_t wid)
{
    struct window_node *a_node = view_find_window_node(a, wid);
    struct window_node *b_node = view_find_window_node(b, wid);
    return a_node && b_node && memcmp(&a_node->area, &b_node->area, sizeof(struct area)) == 0;
}

TEST_FUNC(window_slot_restores_the_layout_for_each_window,
{
    struct view expected = window_slot_test_view();

    for (uint32_t wid = 10; wid <= 40; wid += 10) {
        struct view view = window_slot_test_view();
        struct window window = window_slot_test_window(wid);

        window_slot_test_leave(&view, &window);
        bool is_gone = view_find_window_node(&view, wid) == NULL;
        TEST_CHECK(is_gone, true);

        view_add_window_node(&view, &window);
        for (uint32_t other = 10; other <= 40; other += 10) {
            bool is_equal = window_slot_test_area_is_equal(&view, &expected, other);
            TEST_CHECK(is_equal, true);
        }

        bool is_cleared = window.slot.siblings == NULL;
        TEST_CHECK(is_cleared, true);
    }
});

TEST_FUNC(window_slot_restores_the_place_after_the_neighbours_change,
{
    struct view expected = window_slot_test_view();
    struct view view = window_slot_test_view();
    struct window window = window_slot_test_window(10);
    struct window closed = window_slot_test_window(30);
    struct window opened = window_slot_test_window(50);

    window_slot_test_leave(&view, &window);
    view_remove_window_node(&view, &closed);
    view_add_window_node_with_insertion_point(&view, &opened, 20);
    view_add_window_node(&view, &window);

    bool is_equal = window_slot_test_area_is_equal(&view, &expected, 10);
    TEST_CHECK(is_equal, true);
});

TEST_FUNC(window_slot_keeps_the_other_windows_when_a_neighbour_moves_away,
{
    struct view expected = window_slot_test_view();
    struct view view = window_slot_test_view();
    struct window window = window_slot_test_window(20);
    struct window moved  = window_slot_test_window(40);

    window_slot_test_leave(&view, &window);
    view_remove_window_node(&view, &moved);
    view_add_window_node_with_insertion_point(&view, &moved, 10);
    view_add_window_node(&view, &window);

    bool is_equal = window_slot_test_area_is_equal(&view, &expected, 20);
    TEST_CHECK(is_equal, true);
});

TEST_FUNC(window_slot_is_not_used_when_the_neighbours_are_gone_or_the_view_differs,
{
    struct view view = window_slot_test_view();
    struct window window = window_slot_test_window(40);
    struct window closed = window_slot_test_window(30);

    window_slot_test_leave(&view, &window);
    view_remove_window_node(&view, &closed);
    view_add_window_node_with_insertion_point(&view, &window, 10);
    bool is_beside = view_find_window_node(&view, 40)->parent == view_find_window_node(&view, 10)->parent;
    TEST_CHECK(is_beside, true);

    struct view source = window_slot_test_view();
    struct view target = window_slot_test_view();
    struct window moved = window_slot_test_window(40);
    struct window target_window = window_slot_test_window(40);
    target.sid = 2;

    window_slot_test_leave(&source, &moved);
    view_remove_window_node(&target, &target_window);
    view_add_window_node_with_insertion_point(&target, &moved, 10);
    is_beside = view_find_window_node(&target, 40)->parent == view_find_window_node(&target, 10)->parent;
    TEST_CHECK(is_beside, true);
});

TEST_FUNC(window_slot_restores_a_stack,
{
    struct view view = window_slot_test_view();
    struct window window = window_slot_test_window(50);

    view_stack_window_node(view_find_window_node(&view, 20), &window);
    window_slot_test_leave(&view, &window);
    view_add_window_node(&view, &window);

    bool is_stacked = view_find_window_node(&view, 50) == view_find_window_node(&view, 20);
    TEST_CHECK(is_stacked, true);
});

TEST_FUNC(window_slot_keeps_the_zoom_of_the_other_windows,
{
    struct view view = window_slot_test_view();
    struct window window = window_slot_test_window(20);
    struct window_node *node = view_find_window_node(&view, 30);
    node->zoom = node->parent;

    window_slot_test_leave(&view, &window);
    view_add_window_node(&view, &window);
    node = view_find_window_node(&view, 30);
    bool is_parent_zoom = node->zoom == node->parent;
    TEST_CHECK(is_parent_zoom, true);

    node->zoom = view.root;
    window_slot_test_leave(&view, &window);
    view_add_window_node(&view, &window);
    bool is_fullscreen_zoom = view_find_window_node(&view, 30)->zoom == view.root;
    TEST_CHECK(is_fullscreen_zoom, true);
});
