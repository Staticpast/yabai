static int shell_test_plain_lines(const char *text)
{
    int count = 0;
    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) count += reader.is_plain;
    return count;
}

TEST_FUNC(shell_reads_the_words_of_a_line,
{
    struct shell_reader reader = { .next = "yabai -m \\\n  config # comment\necho \"two words\"" };

    TEST_CHECK(shell_next_line(&reader), true);
    TEST_CHECK(reader.is_plain, true);
    TEST_CHECK((int) buf_len(reader.words), 3);
    TEST_CHECK(shell_word_equals(reader.words[2], "config"), true);

    // The words in quotes are in the list, but the line is not plain.
    TEST_CHECK(shell_next_line(&reader), true);
    TEST_CHECK(reader.is_plain, false);
    TEST_CHECK((int) buf_len(reader.words), 3);
    TEST_CHECK(shell_next_line(&reader), false);
});

TEST_FUNC(shell_finds_the_end_of_a_block,
{
    TEST_CHECK(shell_test_plain_lines("a\nb 1\n"), 2);
    TEST_CHECK(shell_test_plain_lines("  a\n"), 0);

    // A word that is an argument or a value does not start or end a block.
    TEST_CHECK(shell_test_plain_lines("echo if\na\n"), 2);
    TEST_CHECK(shell_test_plain_lines("if x; then\necho fi\na\nfi\nb\n"), 1);
    TEST_CHECK(shell_test_plain_lines("if=1\na\n"), 1);

    // Blocks in blocks.
    TEST_CHECK(shell_test_plain_lines("if x; then if y; then z; fi\na\nfi\nb\n"), 1);
    TEST_CHECK(shell_test_plain_lines("f() {\ncase $1 in\nx) y;;\nesac\na\n}\nb\n"), 1);
    TEST_CHECK(shell_test_plain_lines("if x; then y; fi\nfor i in 1; do y; done\na\n"), 1);

    // Quotes.
    TEST_CHECK(shell_test_plain_lines("echo it\\'s\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("echo \" # \"\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("# it's a comment\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("echo 'x\na\n'\nb\n"), 1);

    // Only the end of a line can continue a condition.
    TEST_CHECK(shell_test_plain_lines("x &&\na\nb\n"), 1);
    TEST_CHECK(shell_test_plain_lines("x && y\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("x &\na\n"), 1);

    // A string and a number are not here-documents.
    TEST_CHECK(shell_test_plain_lines("cat <<< x\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("echo $((1 << 2))\na\n"), 1);
    TEST_CHECK(shell_test_plain_lines("cat <<X\nit's if {\na\nX\nb\n"), 1);
});

static const struct { const char *text; int count; } shell_test_case[] =
{
    // The line "a" is in the block, and the line "b" is after it.
    { "time if x; then\na\nfi\nb\n", 1 },
    { "time -p if x; then\na\nfi\nb\n", 1 },
    { "f() {\necho }\na\n}\nb\n", 1 },
    { "f() {\necho ${x} {1,2}\na\n}\nb\n", 1 },
    { "{ x; }\nb\n", 1 },
    { "{ (x) }\nb\n", 1 },
    { "(\na\n)\nb\n", 1 },
    { "x=$(\na\n)\nb\n", 1 },

    // An argument after "$(x)" is not a keyword, but a word after "(x)" is.
    { "for i in 1; do\necho $(x) done\na\ndone\nb\n", 1 },
    { "if (x) then if y; then z; fi\na\nfi\nb\n", 1 },

    // The pattern of a "case" can be a keyword.
    { "case $1 in\ndone) x;;\nfi|esac2) if y; then\na\nfi;;\nesac\nb\n", 1 },
    { "(\ncase $1 in\nx) y;;\nesac\na\n)\nb\n", 1 },
    { "case $1 in (x) if y; then\na\nfi;;\nesac\nb\n", 1 },

    // An end that does not match keeps the block open.
    { "if x; then\ndone\na\n", 0 },
    { "${x}\n{1,2}\nb\n", 1 }
};

TEST_FUNC(shell_ends_only_the_inner_block,
{
    for (int i = 0; i < array_count(shell_test_case); ++i) {
        int count = shell_test_plain_lines(shell_test_case[i].text);
        if (count != shell_test_case[i].count) printf("got %d: %s\n", count, shell_test_case[i].text);
        TEST_CHECK(count, shell_test_case[i].count);
    }
});

TEST_FUNC(shell_line_with_quotes_can_be_independent,
{
    struct shell_reader reader = { .next = "x app=\"^Mail$\"\nif y; then\nx app=\"^Mail$\"\nfi\n" };
    bool expected[4];
    expected[0] = true;
    expected[1] = true;
    expected[2] = false;
    expected[3] = false;

    for (int i = 0; i < 4; ++i) {
        TEST_CHECK(shell_next_line(&reader), true);
        TEST_CHECK(reader.is_plain, false);
        TEST_CHECK(reader.is_independent, expected[i]);
    }
    TEST_CHECK(shell_next_line(&reader), false);
});
