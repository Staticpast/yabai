//
// Makes <temporary directory>/<target> and a link to it, then resolves the link.
// Returns true if the result is the target, and false if it is still the link.
//

static bool service_test_link_is_resolved(const char *target)
{
    char dir[] = "/tmp/yabai_test_XXXXXX";
    mkdtemp(dir);

    char *real_dir = realpath(dir, NULL);
    NSString *root = [NSString stringWithUTF8String:real_dir];
    NSString *file = [root stringByAppendingPathComponent:[NSString stringWithUTF8String:target]];
    NSString *link = [root stringByAppendingPathComponent:@"link"];
    NSFileManager *manager = [NSFileManager defaultManager];

    [manager createDirectoryAtPath:[file stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
    [manager createFileAtPath:file contents:nil attributes:nil];
    [manager createSymbolicLinkAtPath:link withDestinationPath:file error:nil];

    char path[4096];
    snprintf(path, sizeof(path), "%s", [link UTF8String]);
    resolve_app_executable_path(path, sizeof(path));
    bool resolved = string_equals(path, [file UTF8String]);

    [manager removeItemAtPath:root error:nil];
    free(real_dir);
    return resolved;
}

TEST_FUNC(service_path_follows_a_link_into_an_app,
{
    TEST_CHECK(service_test_link_is_resolved("yabai.app/Contents/MacOS/yabai"), true);
});

TEST_FUNC(service_path_keeps_a_link_to_a_plain_binary,
{
    TEST_CHECK(service_test_link_is_resolved("Cellar/yabai/8.1.0/bin/yabai"), false);
});

TEST_FUNC(service_job_name_tells_the_service_from_the_app,
{
    TEST_CHECK(service_job_is_service("com.staticpast.yabai"), true);
    TEST_CHECK(service_job_is_service("application.com.staticpast.yabai.1.2"), false);
    TEST_CHECK(service_job_is_service(NULL), false);

    TEST_CHECK(service_job_is_app("application.com.staticpast.yabai.1.2"), true);
    TEST_CHECK(service_job_is_app("application.com.staticpast.yabai-other.1.2"), false);
    TEST_CHECK(service_job_is_app("com.staticpast.yabai"), false);
    TEST_CHECK(service_job_is_app(NULL), false);
});
