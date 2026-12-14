TEST_FUNC(view_find_window_list_full_stack,
{
    struct window_node root = {0};
    struct view view = { .root = &root };

    root.window_count = NODE_MAX_WINDOW_COUNT;
    for (int i = 0; i < NODE_MAX_WINDOW_COUNT; ++i) root.window_list[i] = i + 1;

    int count = 0;
    uint32_t *list = view_find_window_list(&view, &count);

    // NOTE: The next allocation must not overlap the list.
    uint32_t *next = ts_alloc_list(uint32_t, 64);
    memset(next, 0, sizeof(uint32_t) * 64);

    TEST_CHECK(count, NODE_MAX_WINDOW_COUNT);
    for (int i = 0; i < count; ++i) TEST_CHECK(list[i], i + 1);
    ts_reset();
});

TEST_FUNC(view_find_min_depth_leaf_node_large_tree,
{
    // NOTE: A complete tree with 256 leaves. The search queue is full before the first leaf is found.
    static struct window_node node[511];
    memset(node, 0, sizeof(node));

    for (int i = 0; i < 255; ++i) {
        node[i].left  = &node[2*i + 1];
        node[i].right = &node[2*i + 2];
        node[2*i + 1].parent = &node[i];
        node[2*i + 2].parent = &node[i];
    }

    struct window_node *leaf = view_find_min_depth_leaf_node(&node[0]);
    TEST_CHECK(leaf != NULL, true);
    TEST_CHECK(leaf && window_node_is_leaf(leaf), true);
});

TEST_FUNC(process_recovery_delay_has_limit,
{
    for (int i = 0; i < 10; ++i) {
        int expected_ms = min(100 << i, 2000);
        TEST_CHECK((int)(process_recovery_delay(i) / NSEC_PER_MSEC), expected_ms);
    }

    TEST_CHECK((int) process_recovery_delay(10), 0);
});
