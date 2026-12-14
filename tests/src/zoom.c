static void zoom_test_add_leafs(struct window_node *node, uint32_t left_wid, uint32_t right_wid)
{
    node->window_count = 0;
    node->left  = test_leaf_node(node, left_wid);
    node->right = test_leaf_node(node, right_wid);
}

static struct window_node *zoom_test_split(struct window_node *root, struct window_node *node, struct window_node *zoom)
{
    g_space_manager.window_zoom_persist = true;
    g_space_manager.split_ratio = 0.5f;

    struct view view = { .root = root };
    struct window window = { .id = 40 };
    uint32_t wid = node->window_list[0];
    node->zoom = zoom;
    window_node_split(&view, node, &window, CHILD_SECOND);
    return view_find_window_node(&view, wid)->zoom;
}

TEST_FUNC(fullscreen_zoom_stays_when_a_child_of_the_root_splits,
{
    struct window_node root = {0};
    zoom_test_add_leafs(&root, 10, 20);
    struct window_node *zoom = zoom_test_split(&root, root.left, &root);
    TEST_CHECK(zoom == &root, true);
});

TEST_FUNC(fullscreen_zoom_stays_when_a_deeper_node_splits,
{
    struct window_node root = {0};
    zoom_test_add_leafs(&root, 10, 20);
    zoom_test_add_leafs(root.right, 20, 30);
    struct window_node *zoom = zoom_test_split(&root, root.right->left, &root);
    TEST_CHECK(zoom == &root, true);
});

TEST_FUNC(parent_zoom_moves_to_the_new_parent_when_a_deeper_node_splits,
{
    struct window_node root = {0};
    zoom_test_add_leafs(&root, 10, 20);
    zoom_test_add_leafs(root.right, 20, 30);
    struct window_node *node = root.right->left;
    struct window_node *zoom = zoom_test_split(&root, node, root.right);
    TEST_CHECK(zoom == node, true);
});
