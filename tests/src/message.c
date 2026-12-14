static struct token message_test_token(char *text)
{
    struct token token = { .text = text, .length = strlen(text) };
    return token;
}

static enum token_type message_test_type(char *text)
{
    return token_to_value(message_test_token(text)).type;
}

static bool message_test_label(char *text, enum label_type type)
{
    char *label = NULL;
    bool result = parse_label(NULL, message_test_token(text), type, &label);
    free(label);
    return result;
}

static bool message_test_pair(const char *text, const char *key, const char *value, bool exclusion)
{
    char buffer[64];
    snprintf(buffer, sizeof(buffer), "%s", text);

    char *parsed_key = NULL;
    char *parsed_value = NULL;
    bool parsed_exclusion = false;
    parse_key_value_pair(buffer, &parsed_key, &parsed_value, &parsed_exclusion);

    if (!key || !value) return !parsed_key || !parsed_value;
    return parsed_key && parsed_value && string_equals(parsed_key, key) && string_equals(parsed_value, value) && parsed_exclusion == exclusion;
}

TEST_FUNC(message_tokens_end_at_the_empty_string,
{
    char message[] = "window\0--focus\0east\0";
    char *cursor = message;

    TEST_CHECK(token_equals(get_token(&cursor), "window"), true);
    TEST_CHECK(token_equals(get_token(&cursor), "--focus"), true);
    TEST_CHECK(token_equals(get_token(&cursor), "east"), true);

    // The cursor stays at the end.
    TEST_CHECK(token_is_valid(get_token(&cursor)), false);
    TEST_CHECK(token_is_valid(get_token(&cursor)), false);
});

TEST_FUNC(message_token_has_the_type_of_its_text,
{
    TEST_CHECK(message_test_type(""), TOKEN_TYPE_INVALID);
    TEST_CHECK(message_test_type("12"), TOKEN_TYPE_INT);
    TEST_CHECK(message_test_type("-12"), TOKEN_TYPE_FLOAT);
    TEST_CHECK(message_test_type("0.5"), TOKEN_TYPE_FLOAT);
    TEST_CHECK(message_test_type("0xff00ff00"), TOKEN_TYPE_U32);
    TEST_CHECK(message_test_type("0xzz"), TOKEN_TYPE_STRING);
    TEST_CHECK(message_test_type("12px"), TOKEN_TYPE_STRING);

    TEST_CHECK(token_to_value(message_test_token("12")).int_value, 12);
    TEST_CHECK(token_to_value(message_test_token("0xFf00ff00")).u32_value, 0xff00ff00);
});

TEST_FUNC(message_key_value_pair_splits_at_the_first_operator,
{
    TEST_CHECK(message_test_pair("app=Notes", "app", "Notes", false), true);
    TEST_CHECK(message_test_pair("app!=Notes", "app", "Notes", true), true);
    TEST_CHECK(message_test_pair("action=x=1 y!=2", "action", "x=1 y!=2", false), true);
    TEST_CHECK(message_test_pair("app", NULL, NULL, false), true);
    TEST_CHECK(message_test_pair("app=", NULL, NULL, false), true);
});

TEST_FUNC(message_label_is_not_a_number_or_a_selector,
{
    TEST_CHECK(message_test_label("web", LABEL_SPACE), true);
    TEST_CHECK(message_test_label("1", LABEL_SPACE), false);
    TEST_CHECK(message_test_label("recent", LABEL_SPACE), false);

    // A label wins over the direction of a space, but not over the direction of a display.
    TEST_CHECK(message_test_label("north", LABEL_DISPLAY), false);
    TEST_CHECK(message_test_label("north", LABEL_SPACE), true);
});

TEST_FUNC(string_escape_gives_valid_json,
{
    TEST_CHECK(ts_string_escape("Notes") == NULL, true);
    TEST_CHECK(string_equals(ts_string_escape("a \"b\" \\ c"), "a \\\"b\\\" \\\\ c"), true);
    TEST_CHECK(string_equals(ts_string_escape("a\nb\tc"), "a\\nb\\tc"), true);
    TEST_CHECK(string_equals(ts_string_escape("a\x01" "b"), "a\\u0001b"), true);
    TEST_CHECK(string_equals(ts_string_escape("\"é\""), "\\\"é\\\""), true);
    ts_reset();
});
