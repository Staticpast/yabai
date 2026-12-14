static struct window_node *mouse_drag_test_leaf(struct window_node *parent, uint32_t wid)
{
    struct window_node *node = calloc(1, sizeof(struct window_node));
    node->parent = parent;
    node->window_count    = 1;
    node->window_list[0]  = wid;
    node->window_order[0] = wid;
    return node;
}

static void mouse_drag_test_remove(struct window_node *root, uint32_t wid)
{
    struct view view = { .root = root };
    struct window window = { .id = wid };
    view_remove_window_node(&view, &window);
}

TEST_FUNC(drag_feedback_node_resets_when_its_window_is_removed,
{
    struct window_node root = {0};
    root.left  = mouse_drag_test_leaf(&root, 10);
    root.right = mouse_drag_test_leaf(&root, 20);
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
    root.left  = mouse_drag_test_leaf(&root, 10);
    root.right = mouse_drag_test_leaf(&root, 20);
    g_mouse_state.feedback_node = root.left;

    mouse_drag_test_remove(&root, 20);
    TEST_CHECK(g_mouse_state.feedback_node == NULL, true);
    TEST_CHECK(root.window_list[0], 10);
    g_mouse_state.feedback_node = NULL;
});
