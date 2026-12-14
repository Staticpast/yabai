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
