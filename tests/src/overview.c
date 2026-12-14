TEST_FUNC(overview_opens_only_for_the_selected_keys,
{
    uint32_t ctrl  = NSEventModifierFlagControl;
    uint32_t shift = NSEventModifierFlagShift;
    uint32_t keys  = NSEventModifierFlagControl | NSEventModifierFlagOption;

    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_IDLE, ctrl, keys), OVERVIEW_STATE_IDLE);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_IDLE, keys, keys), OVERVIEW_STATE_WAITING);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_OPEN, keys, keys), OVERVIEW_STATE_OPEN);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_OPEN, ctrl, keys), OVERVIEW_STATE_BLOCKED);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_OPEN, 0, keys), OVERVIEW_STATE_IDLE);

    // A shortcut with more keys blocks the overview until all keys are up.
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_WAITING, keys | shift, keys), OVERVIEW_STATE_BLOCKED);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_BLOCKED, keys, keys), OVERVIEW_STATE_BLOCKED);
    TEST_CHECK(overview_state_for_modifiers(OVERVIEW_STATE_BLOCKED, 0, keys), OVERVIEW_STATE_IDLE);
});

TEST_FUNC(overview_grid_fits_on_the_display,
{
    for (int columns = 1; columns <= 16; ++columns) {
        CGSize tile = overview_tile_size(16, columns, CGSizeMake(1512, 982));
        CGRect last = overview_tile_rect(15, columns, tile);
        CGRect edge = overview_tile_rect(columns - 1, columns, tile);
        TEST_CHECK(tile.width > 0, true);
        TEST_CHECK(CGRectGetMaxX(edge) + OVERVIEW_MARGIN <= 1512, true);
        TEST_CHECK(CGRectGetMaxY(last) + OVERVIEW_LABEL_HEIGHT + OVERVIEW_MARGIN <= 982, true);
    }
});

TEST_FUNC(overview_window_keeps_its_place_on_the_display,
{
    // The display is on the left of the main display.
    CGRect rect = overview_window_rect(CGRectMake(-500, 250, 500, 250), CGRectMake(-1000, 0, 1000, 500), CGRectMake(20, 20, 200, 100));
    TEST_CHECK((int) rect.origin.x, 120);
    TEST_CHECK((int) rect.origin.y, 70);
    TEST_CHECK((int) rect.size.width, 100);
    TEST_CHECK((int) rect.size.height, 50);
});

TEST_FUNC(overview_finds_the_front_window_at_a_point,
{
    static struct overview_grid grid;
    CGSize tile = CGSizeMake(200, 100);
    memset(&grid, 0, sizeof(grid));
    grid.display = CGRectMake(0, 0, 2000, 1000);
    grid.count = 4;
    grid.space[3].window_count = 2;
    grid.space[3].window[0].frame = CGRectMake(0, 0, 1000, 1000);
    grid.space[3].window[1].frame = CGRectMake(0, 0, 2000, 1000);

    CGRect rect = overview_tile_rect(3, 3, tile);
    CGPoint left  = CGPointMake(rect.origin.x + 50,  rect.origin.y + 50);
    CGPoint right = CGPointMake(rect.origin.x + 150, rect.origin.y + 50);
    CGPoint label = CGPointMake(rect.origin.x + 50,  rect.origin.y + 110);

    TEST_CHECK(overview_space_at_point(&grid, 3, tile, left), 3);
    TEST_CHECK(overview_space_at_point(&grid, 3, tile, label), 3);
    TEST_CHECK(overview_space_at_point(&grid, 3, tile, CGPointMake(1, 1)), -1);
    TEST_CHECK(overview_window_at_point(&grid, 3, 3, tile, left), 0);
    TEST_CHECK(overview_window_at_point(&grid, 3, 3, tile, right), 1);
    TEST_CHECK(overview_window_at_point(&grid, 3, 3, tile, label), -1);
});

TEST_FUNC(overview_moves_a_window_only_to_another_user_space,
{
    static struct overview_grid grid;
    memset(&grid, 0, sizeof(grid));
    grid.count = 3;
    grid.space[0].is_user = true;
    grid.space[1].is_user = true;

    TEST_CHECK(overview_can_move(&grid, 0, 1), true);
    TEST_CHECK(overview_can_move(&grid, 0, 0), false);
    TEST_CHECK(overview_can_move(&grid, 0, 2), false);
    TEST_CHECK(overview_can_move(&grid, 2, 0), false);
    TEST_CHECK(overview_can_move(&grid, 0, -1), false);
});
