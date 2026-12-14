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
    static struct overview_grid grid;
    for (int columns = 1; columns <= 16; ++columns) {
        memset(&grid, 0, sizeof(grid));
        grid.columns = columns;
        grid.count = 16;
        grid.display_count = 1;
        grid.display[0].frame = CGRectMake(0, 0, 1512, 982);
        grid.display[0].count = 16;

        CGSize size = overview_layout(&grid, CGSizeMake(1512, 982));
        TEST_CHECK(grid.space[0].tile.size.width > 1, true);
        TEST_CHECK(size.width <= 1512, true);
        TEST_CHECK(size.height <= 982, true);
    }
});

TEST_FUNC(overview_has_a_grid_for_each_display,
{
    static struct overview_grid grid;
    memset(&grid, 0, sizeof(grid));
    grid.columns = 3;
    grid.count = 9;
    grid.display_count = 3;
    grid.display[0].frame = CGRectMake(0, 0, 1800, 1169);
    grid.display[0].count = 7;
    grid.display[1].frame = CGRectMake(-2560, 0, 2560, 1440);
    grid.display[1].first = 7;
    grid.display[1].count = 1;
    grid.display[2].frame = CGRectMake(1800, 0, 1080, 1920);
    grid.display[2].first = 8;
    grid.display[2].count = 1;

    CGSize size = overview_layout(&grid, CGSizeMake(1800, 1169));
    TEST_CHECK(size.width <= 1800, true);
    TEST_CHECK(size.height <= 1169, true);

    // The grid of a display starts in the first column, below its title and the grid of the last display.
    TEST_CHECK((int) grid.space[7].tile.origin.x, OVERVIEW_MARGIN);
    TEST_CHECK(grid.display[1].title_y > CGRectGetMaxY(grid.space[6].tile), true);
    TEST_CHECK((int)(grid.space[7].tile.origin.y - grid.display[1].title_y), OVERVIEW_TITLE_HEIGHT);

    // A tile has the shape of its display.
    TEST_CHECK(grid.space[7].tile.size.width > grid.space[7].tile.size.height, true);
    TEST_CHECK(grid.space[8].tile.size.width < grid.space[8].tile.size.height, true);
    TEST_CHECK(overview_space_at_point(&grid, CGPointMake(OVERVIEW_MARGIN + 5, grid.space[8].tile.origin.y + 5)), 8);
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
    memset(&grid, 0, sizeof(grid));
    grid.display[0].frame = CGRectMake(0, 0, 2000, 1000);
    grid.count = 4;
    grid.space[3].tile = CGRectMake(20, 200, 200, 100);
    grid.space[3].window_count = 2;
    grid.space[3].window[0].frame = CGRectMake(0, 0, 1000, 1000);
    grid.space[3].window[1].frame = CGRectMake(0, 0, 2000, 1000);

    CGRect rect = grid.space[3].tile;
    CGPoint left  = CGPointMake(rect.origin.x + 50,  rect.origin.y + 50);
    CGPoint right = CGPointMake(rect.origin.x + 150, rect.origin.y + 50);
    CGPoint label = CGPointMake(rect.origin.x + 50,  rect.origin.y + 110);

    TEST_CHECK(overview_space_at_point(&grid, left), 3);
    TEST_CHECK(overview_space_at_point(&grid, label), 3);
    TEST_CHECK(overview_space_at_point(&grid, CGPointMake(1, 1)), -1);
    TEST_CHECK(overview_window_at_point(&grid, 3, left), 0);
    TEST_CHECK(overview_window_at_point(&grid, 3, right), 1);
    TEST_CHECK(overview_window_at_point(&grid, 3, label), -1);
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
