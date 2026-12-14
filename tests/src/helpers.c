static struct window_node *test_leaf_node(struct window_node *parent, uint32_t wid)
{
    struct window_node *node = calloc(1, sizeof(struct window_node));
    node->parent = parent;
    node->window_count    = 1;
    node->window_list[0]  = wid;
    node->window_order[0] = wid;
    return node;
}
