static void mouse_drag_test_remove(struct window_node *root, uint32_t wid)
{
    struct view view = { .root = root };
    struct window window = { .id = wid };
    view_remove_window_node(&view, &window);
}

TEST_FUNC(drag_feedback_node_resets_when_its_window_is_removed,
{
    struct window_node root = {0};
    root.left  = test_leaf_node(&root, 10);
    root.right = test_leaf_node(&root, 20);
    root.left->insert_dir = DIR_EAST;
    g_mouse_state.feedback_node = root.left;

    mouse_drag_test_remove(&root, 10);
    TEST_CHECK(g_mouse_state.feedback_node == NULL, true);
    TEST_CHECK(root.window_list[0], 20);
    g_mouse_state.feedback_node = NULL;
});

TEST_FUNC(drag_feedback_node_resets_when_its_content_moves_to_the_parent,
{
    struct window_node root = {0};
    root.left  = test_leaf_node(&root, 10);
    root.right = test_leaf_node(&root, 20);
    g_mouse_state.feedback_node = root.left;

    mouse_drag_test_remove(&root, 20);
    TEST_CHECK(g_mouse_state.feedback_node == NULL, true);
    TEST_CHECK(root.window_list[0], 10);
    g_mouse_state.feedback_node = NULL;
});

TEST_FUNC(drag_feedback_node_resets_when_it_splits,
{
    struct view view = {0};
    view.layout = VIEW_BSP;
    view.root = test_leaf_node(NULL, 10);
    struct window window = test_window(20);
    view.root->insert_dir = DIR_EAST;
    g_mouse_state.feedback_node = view.root;

    view_add_window_node(&view, &window);
    TEST_CHECK(g_mouse_state.feedback_node == NULL, true);
    TEST_CHECK(view.root->insert_dir, 0);
    g_mouse_state.feedback_node = NULL;
});

static enum mouse_drop_action mouse_drag_test_drop(enum mouse_mode mode, int window_count, float x, float y)
{
    struct mouse_state state = { .drop_action = mode };
    struct window_node node = { .window_count = window_count };
    struct window window = { .frame = {{ 100, 50 }, { 400, 200 }} };
    return mouse_determine_drop_action(&state, &node, &window, CGPointMake(100 + x, 50 + y));
}

TEST_FUNC(drop_action_depends_on_the_part_of_the_window,
{
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 1, 200, 100), MOUSE_DROP_ACTION_SWAP);
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_STACK, 1, 200, 100), MOUSE_DROP_ACTION_STACK);

    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 1, 200, 10), MOUSE_DROP_ACTION_WARP_TOP);
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 1, 390, 100), MOUSE_DROP_ACTION_WARP_RIGHT);
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 1, 200, 190), MOUSE_DROP_ACTION_WARP_BOTTOM);
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 1, 10, 100), MOUSE_DROP_ACTION_WARP_LEFT);

    // A window from a stack can not swap.
    TEST_CHECK(mouse_drag_test_drop(MOUSE_MODE_SWAP, 2, 200, 60), MOUSE_DROP_ACTION_WARP_TOP);
});
