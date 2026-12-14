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
