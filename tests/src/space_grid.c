TEST_FUNC(space_grid_moves_to_the_next_space,
{
    // 0 1 2
    // 3 4 5
    // 6 7
    TEST_CHECK(space_grid_index_in_direction(8, 3, 4, DIR_EAST),  5);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 4, DIR_WEST),  3);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 4, DIR_NORTH), 1);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 4, DIR_SOUTH), 7);
});

TEST_FUNC(space_grid_wraps_inside_the_row_and_the_column,
{
    TEST_CHECK(space_grid_index_in_direction(8, 3, 2, DIR_EAST),  0);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 3, DIR_WEST),  5);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 0, DIR_NORTH), 6);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 7, DIR_SOUTH), 1);

    // The last row is incomplete.
    TEST_CHECK(space_grid_index_in_direction(8, 3, 7, DIR_EAST),  6);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 6, DIR_WEST),  7);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 2, DIR_NORTH), 5);
    TEST_CHECK(space_grid_index_in_direction(8, 3, 5, DIR_SOUTH), 2);
});

TEST_FUNC(space_grid_stays_when_there_is_no_other_space,
{
    TEST_CHECK(space_grid_index_in_direction(1, 3, 0, DIR_EAST),  0);
    TEST_CHECK(space_grid_index_in_direction(1, 3, 0, DIR_SOUTH), 0);
    TEST_CHECK(space_grid_index_in_direction(2, 3, 1, DIR_NORTH), 1);
    TEST_CHECK(space_grid_index_in_direction(4, 3, 3, DIR_WEST),  3);
    TEST_CHECK(space_grid_index_in_direction(4, 1, 2, DIR_EAST),  2);
    TEST_CHECK(space_grid_index_in_direction(4, 1, 3, DIR_SOUTH), 0);
});
