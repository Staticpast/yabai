TEST_FUNC(updates_compares_versions_as_numbers,
{
    TEST_CHECK(updates_is_newer("v8.3.0", "8.2.0"), true);
    TEST_CHECK(updates_is_newer("8.10.0", "8.9.9"), true);
    TEST_CHECK(updates_is_newer("9.0.0", "8.9.9"), true);
    TEST_CHECK(updates_is_newer("v8.2.0", "8.2.0"), false);
    TEST_CHECK(updates_is_newer("v8.1.9", "8.2.0"), false);

    TEST_CHECK(updates_is_newer(NULL, "8.2.0"), false);
    TEST_CHECK(updates_is_newer("", "8.2.0"), false);
    TEST_CHECK(updates_is_newer("v9.0", "8.2.0"), false);
    TEST_CHECK(updates_is_newer("v9.0.0-beta", "8.2.0"), false);
    TEST_CHECK(updates_is_newer("v7.1.25-staticpast.1", "7.1.0"), false);
    TEST_CHECK(updates_is_newer("v9.0.0.1", "8.2.0"), false);
});
