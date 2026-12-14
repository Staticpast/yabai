TEST_FUNC(space_gesture_has_a_velocity_only_in_the_last_phase,
{
    struct space_gesture_data data;

    TEST_CHECK(space_gesture_data(&data, 1, SPACE_GESTURE_PHASE_BEGAN, 1.0), 68);
    TEST_CHECK(data.event_count, 1);
    TEST_CHECK(data.swipe.progress, 1);

    TEST_CHECK(space_gesture_data(&data, 1, SPACE_GESTURE_PHASE_ENDED, -1.0), 96);
    TEST_CHECK(data.event_count, 2);
    TEST_CHECK(data.swipe.progress, -1);
    TEST_CHECK(data.swipe.options, 4 << 24);
    TEST_CHECK(data.velocity.velocity[0], -9999 * 65536);
});

TEST_FUNC(space_gesture_event_accepts_the_raw_data,
{
    CGEventRef event = space_gesture_create_event(SPACE_GESTURE_PHASE_ENDED, 1.0);
    TEST_CHECK(event != NULL, true);
    if (event) CFRelease(event);
});

TEST_FUNC(space_gesture_waits_only_for_a_limited_time,
{
    TEST_CHECK(space_gesture_is_active(), false);

    g_space_gesture_sid  = UINT64_MAX;
    g_space_gesture_time = read_os_timer();
    TEST_CHECK(space_gesture_is_active(), true);

    // The event of another space does not end the switch.
    space_gesture_space_changed();
    TEST_CHECK(space_gesture_is_active(), true);

    g_space_gesture_time = read_os_timer() - 2 * read_os_freq();
    TEST_CHECK(space_gesture_is_active(), false);
    TEST_CHECK(g_space_gesture_sid == 0, true);
});
