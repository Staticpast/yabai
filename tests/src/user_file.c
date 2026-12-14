TEST_FUNC(user_file_new_path_matches_the_search_order,
{
    char path[64];

    TEST_CHECK(user_file_new_path("/x", "/home", "yabairc", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/x/yabai/yabairc"), true);

    TEST_CHECK(user_file_new_path("", "/home", "yabairc", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/home/.config/yabai/yabairc"), true);

    TEST_CHECK(user_file_new_path("", "/home", "config.toml", path, sizeof(path)), true);
    TEST_CHECK(string_equals(path, "/home/.config/yabai/config.toml"), true);

    TEST_CHECK(user_file_new_path(NULL, NULL, "yabairc", path, sizeof(path)), false);
    TEST_CHECK(user_file_new_path(NULL, "/home", "yabairc", path, 8), false);
});

TEST_FUNC(user_file_write_makes_the_directory_and_keeps_the_link_and_the_mode,
{
    @autoreleasepool {
        char root[] = "/tmp/yabai-test-XXXXXX";
        TEST_CHECK(mkdtemp(root) != NULL, true);

        NSString *target = [@(root) stringByAppendingPathComponent:@"new/target"];
        NSString *link = [@(root) stringByAppendingPathComponent:@"link"];
        struct stat info;

        TEST_CHECK(user_file_write([target UTF8String], "one"), true);
        TEST_CHECK(chmod([target UTF8String], 0600), 0);
        TEST_CHECK(symlink([target UTF8String], [link UTF8String]), 0);

        TEST_CHECK(user_file_write([link UTF8String], "two"), true);
        TEST_CHECK([[NSString stringWithContentsOfFile:target encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"two"], true);
        TEST_CHECK(lstat([link UTF8String], &info) == 0 && S_ISLNK(info.st_mode), true);
        TEST_CHECK(stat([target UTF8String], &info) == 0 && (info.st_mode & 07777) == 0600, true);

        // A link without a target stays.
        TEST_CHECK(unlink([target UTF8String]), 0);
        TEST_CHECK(user_file_write([link UTF8String], "three"), false);

        [[NSFileManager defaultManager] removeItemAtPath:@(root) error:nil];
    }
});
