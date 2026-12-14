static enum mission_control_mode mission_control_mode_for(NSArray *window_list)
{
    return mission_control_mode_from_window_list((__bridge CFArrayRef) window_list);
}

static NSDictionary *window_info(NSString *owner, int layer)
{
    return @{ (__bridge NSString *) kCGWindowOwnerName: owner, (__bridge NSString *) kCGWindowLayer: @(layer) };
}

TEST_FUNC(mission_control_mode_needs_the_overlay,
{
    @autoreleasepool {
        NSDictionary *overlay = window_info(@"WindowManager", 19);
        NSDictionary *spaces_bar = window_info(@"WindowManager", 14);
        NSArray *both = (@[spaces_bar, overlay]);
        NSArray *overlay_only = (@[overlay]);
        NSArray *spaces_bar_only = (@[spaces_bar]);

        TEST_CHECK(mission_control_mode_for(both), MISSION_CONTROL_MODE_SHOW_ALL_WINDOWS);
        TEST_CHECK(mission_control_mode_for(overlay_only), MISSION_CONTROL_MODE_SHOW_FRONT_WINDOWS);
        TEST_CHECK(mission_control_mode_for(spaces_bar_only), MISSION_CONTROL_MODE_INACTIVE);
    }
});

TEST_FUNC(mission_control_mode_ignores_other_windows,
{
    @autoreleasepool {
        NSDictionary *dock = window_info(@"Dock", 20);
        NSDictionary *other_app = window_info(@"Finder", 19);
        NSDictionary *window_manager = window_info(@"WindowManager", 0);
        NSDictionary *no_owner = @{};
        NSArray *others = (@[dock, other_app, window_manager, no_owner]);

        TEST_CHECK(mission_control_mode_for(others), MISSION_CONTROL_MODE_INACTIVE);
        TEST_CHECK(mission_control_mode_for(nil), MISSION_CONTROL_MODE_INACTIVE);
    }
});
