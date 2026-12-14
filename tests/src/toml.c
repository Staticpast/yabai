static bool toml_test_value(const char *text, const char *key, enum toml_type type, const char *expected)
{
    struct toml_document document;
    char value[64] = {0};

    bool result = toml_parse(text, &document);
    struct toml_item *item = result ? toml_find(text, &document, TOML_ROOT, key) : NULL;
    result = item && item->type == type && toml_value_text(text, item, value, sizeof(value)) && string_equals(value, expected);
    if (!result) printf("got: %s (%s)\n", value, document.error ? document.error : "no error");

    toml_free(&document);
    return result;
}

static int toml_test_error_line(const char *text)
{
    struct toml_document document;
    int line = toml_parse(text, &document) ? 0 : document.error_line;
    toml_free(&document);
    return line;
}

static bool toml_test_edit(const char *text, const char *key, const char *value, const char *expected)
{
    char *edited = toml_text_with_value(text, key, value);
    bool result = expected ? edited && string_equals(edited, expected) : edited == NULL;
    if (!result) printf("got: %s\n", edited ? edited : "(null)");
    free(edited);
    return result;
}

TEST_FUNC(toml_reads_the_values_of_the_root_table,
{
    const char *text = "# settings\n"
                       "layout = \"bsp\" # comment\n"
                       "  window_gap=1_0\n"
                       "split_ratio = +0.5\n"
                       "centered_layout = true\r\n"
                       "'quoted key' = 'C:\\path'\n"
                       "escapes = \"a\\tb \\\"c\\\" \\u00e9 # not a comment\"\n"
                       "color = 0xff00ff00\n"
                       "exponent = 1e3\n"
                       "\n"
                       "[space.2]\n"
                       "layout = \"float\"\n";

    TEST_CHECK(toml_test_value(text, "layout", TOML_STRING, "bsp"), true);
    TEST_CHECK(toml_test_value(text, "window_gap", TOML_INTEGER, "10"), true);
    TEST_CHECK(toml_test_value(text, "split_ratio", TOML_FLOAT, "0.5"), true);
    TEST_CHECK(toml_test_value(text, "centered_layout", TOML_BOOLEAN, "true"), true);
    TEST_CHECK(toml_test_value(text, "quoted key", TOML_LITERAL_STRING, "C:\\path"), true);
    TEST_CHECK(toml_test_value(text, "escapes", TOML_STRING, "a\tb \"c\" \xc3\xa9 # not a comment"), true);
    TEST_CHECK(toml_test_value(text, "color", TOML_INTEGER, "0xff00ff00"), true);
    TEST_CHECK(toml_test_value(text, "exponent", TOML_FLOAT, "1e3"), true);

    TEST_CHECK(toml_test_error_line(""), 0);
    TEST_CHECK(toml_test_error_line("a = 1"), 0);
    TEST_CHECK(toml_test_error_line("\n\n# only a comment"), 0);
});

TEST_FUNC(toml_keeps_the_tables_apart,
{
    const char *text = "a = 1\n# rules\n[[rule]]\napp = \"Mail\"\n[[ rule ]]\napp = \"Notes\"\n[space.\"my]space\"]\na = 2\n";
    struct toml_document document;

    TEST_CHECK(toml_parse(text, &document), true);
    TEST_CHECK(buf_len(document.tables), 3);
    TEST_CHECK(buf_len(document.items), 4);
    TEST_CHECK(document.tables[0].is_array, true);
    TEST_CHECK(document.tables[1].name_length, 4);
    TEST_CHECK(document.tables[2].is_array, false);
    TEST_CHECK(document.tables[2].name_length, 16);
    TEST_CHECK(document.tables[0].offset, 14);
    TEST_CHECK(document.items[0].table, TOML_ROOT);
    TEST_CHECK(document.items[1].table, 0);
    TEST_CHECK(document.items[2].table, 1);
    TEST_CHECK(document.items[3].table, 2);
    TEST_CHECK(toml_find(text, &document, 1, "app")->line, 6);
    TEST_CHECK(toml_find(text, &document, 2, "app") == NULL, true);
    toml_free(&document);
});

TEST_FUNC(toml_gives_the_line_of_an_error,
{
    TEST_CHECK(toml_test_error_line("a = 1\nb\n"), 2);
    TEST_CHECK(toml_test_error_line("a = 1\n\n= 2\n"), 3);
    TEST_CHECK(toml_test_error_line("a = \n"), 1);
    TEST_CHECK(toml_test_error_line("a = bsp\n"), 1);
    TEST_CHECK(toml_test_error_line("a = \"bsp\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 'bsp\n"), 1);
    TEST_CHECK(toml_test_error_line("a = \"\\q\"\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 1 2\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 01\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 1_\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 1.\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 1\na = 2\n"), 2);
    TEST_CHECK(toml_test_error_line("[table\n"), 1);
    TEST_CHECK(toml_test_error_line("[[table]\n"), 1);
    TEST_CHECK(toml_test_error_line("[]\n"), 1);

    // Correct TOML that this reader does not support.
    TEST_CHECK(toml_test_error_line("a = [1, 2]\n"), 1);
    TEST_CHECK(toml_test_error_line("a = { b = 1 }\n"), 1);
    TEST_CHECK(toml_test_error_line("a.b = 1\n"), 1);
    TEST_CHECK(toml_test_error_line("a = \"\"\"\ntext\"\"\"\n"), 1);
    TEST_CHECK(toml_test_error_line("a = 2026-12-14\n"), 1);

    // The same key in two tables is correct.
    TEST_CHECK(toml_test_error_line("a = 1\n[b]\na = 2\n[[c]]\na = 3\n[[c]]\na = 4\n"), 0);
});

TEST_FUNC(toml_changes_a_value_and_keeps_the_other_text,
{
    TEST_CHECK(toml_test_edit("# gap\nwindow_gap  =  10   # in points\nlayout = \"bsp\"\n", "window_gap", "8", "# gap\nwindow_gap  =  8   # in points\nlayout = \"bsp\"\n"), true);
    TEST_CHECK(toml_test_edit("layout = 'bsp'", "layout", "\"stack\"", "layout = \"stack\""), true);

    // A key with this name in a table is another key.
    TEST_CHECK(toml_test_edit("[space.2]\nlayout = \"bsp\"\n", "layout", "\"stack\"", "layout = \"stack\"\n\n[space.2]\nlayout = \"bsp\"\n"), true);

    // The text has an error.
    TEST_CHECK(toml_test_edit("layout = bsp\n", "layout", "\"stack\"", NULL), true);
    TEST_CHECK(toml_test_edit("layout = \"bsp\"\n", "not a bare key", "1", NULL), true);
});

TEST_FUNC(toml_adds_a_new_key_to_the_root_table,
{
    TEST_CHECK(toml_test_edit("", "window_gap", "8", "window_gap = 8\n"), true);
    TEST_CHECK(toml_test_edit("# settings\n\n", "window_gap", "8", "# settings\n\nwindow_gap = 8\n"), true);
    TEST_CHECK(toml_test_edit("# settings", "window_gap", "8", "# settings\nwindow_gap = 8\n"), true);
    TEST_CHECK(toml_test_edit("layout = \"bsp\"", "window_gap", "8", "layout = \"bsp\"\nwindow_gap = 8\n"), true);
    TEST_CHECK(toml_test_edit("layout = \"bsp\" # all\n\n# the end\n", "window_gap", "8", "layout = \"bsp\" # all\nwindow_gap = 8\n\n# the end\n"), true);

    // The key goes before the first table. The comment of the table stays with it.
    TEST_CHECK(toml_test_edit("layout = \"bsp\"\n\n# rules\n[[rule]]\napp = \"Mail\"\n", "window_gap", "8", "layout = \"bsp\"\nwindow_gap = 8\n\n# rules\n[[rule]]\napp = \"Mail\"\n"), true);
    TEST_CHECK(toml_test_edit("# settings\n\n# rules\n[[rule]]\napp = \"Mail\"\n", "window_gap", "8", "# settings\n\nwindow_gap = 8\n\n# rules\n[[rule]]\napp = \"Mail\"\n"), true);
    TEST_CHECK(toml_test_edit("[[rule]]\napp = \"Mail\"\n", "window_gap", "8", "window_gap = 8\n\n[[rule]]\napp = \"Mail\"\n"), true);
});

TEST_FUNC(toml_writes_a_string_that_it_can_read,
{
    char quoted[64];
    char text[96];

    TEST_CHECK(toml_quote("bsp", quoted, sizeof(quoted)), true);
    TEST_CHECK(string_equals(quoted, "\"bsp\""), true);

    TEST_CHECK(toml_quote("a \"b\" \\ c\n\td \x01", quoted, sizeof(quoted)), true);
    snprintf(text, sizeof(text), "key = %s\n", quoted);
    TEST_CHECK(toml_test_value(text, "key", TOML_STRING, "a \"b\" \\ c\n\td \x01"), true);

    TEST_CHECK(toml_quote("too long", quoted, 8), false);
});
