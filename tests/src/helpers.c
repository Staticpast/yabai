static struct window_node *test_leaf_node(struct window_node *parent, uint32_t wid)
{
    struct window_node *node = calloc(1, sizeof(struct window_node));
    node->parent = parent;
    node->window_count    = 1;
    node->window_list[0]  = wid;
    node->window_order[0] = wid;
    return node;
}

static struct window test_window(uint32_t wid)
{
    struct window window = { .id = wid };
    return window;
}

static void test_split_node(struct window_node *node, enum window_node_split split, float ratio, struct window_node *left, struct window_node *right)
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

static struct view test_view(void)
{
    g_space_manager.split_ratio = 0.5f;
    g_space_manager.window_zoom_persist = true;
    g_window_manager.focused_window_id = 0;

    struct window_node *root  = test_leaf_node(NULL, 0);
    struct window_node *right = test_leaf_node(NULL, 0);
    struct window_node *lower = test_leaf_node(NULL, 0);
    root->area = (struct area) { 0, 0, 1000, 800 };

    test_split_node(lower, SPLIT_Y, 0.4f, test_leaf_node(NULL, 30), test_leaf_node(NULL, 40));
    test_split_node(right, SPLIT_X, 0.7f, test_leaf_node(NULL, 20), lower);
    test_split_node(root,  SPLIT_Y, 0.3f, test_leaf_node(NULL, 10), right);

    struct view view = { .sid = 1, .layout = VIEW_BSP, .root = root };
    window_node_update(&view, root);
    return view;
}

//
// NOTE: The text has the arguments of "rule --add", and a "|" between them.
//

static bool test_parse_rule(const char *text, struct rule *rule)
{
    char message[256] = {0};
    snprintf(message, sizeof(message) - 1, "%s", text);
    for (char *at = message; *at; ++at) if (*at == '|') *at = '\0';

    char *cursor = message;
    memset(rule, 0, sizeof(struct rule));
    return parse_rule(NULL, &cursor, rule, get_token(&cursor));
}

static void test_add_rule(const char *text)
{
    struct rule rule;
    if (test_parse_rule(text, &rule)) rule_add(&rule);
}

static bool test_rule_order_is(const char *expected)
{
    char labels[128] = {0};
    for (int i = 0; i < buf_len(g_window_manager.rules); ++i) {
        if (i > 0) strlcat(labels, " ", sizeof(labels));
        strlcat(labels, g_window_manager.rules[i].label, sizeof(labels));
    }

    bool result = string_equals(labels, expected);
    if (!result) printf("got: %s\n", labels);
    return result;
}
