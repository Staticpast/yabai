static char *unsupported_reply(void (*handler)(FILE *, struct token, char *), char *message)
{
    static char reply[1024];
    memset(reply, 0, sizeof(reply));

    FILE *rsp = fmemopen(reply, sizeof(reply), "w");
    handler(rsp, (struct token) { .text = "test", .length = 4 }, message);
    fclose(rsp);

    return reply;
}

TEST_FUNC(unsupported_config_command_keeps_the_next_command,
{
    g_window_manager.enable_mff = false;

    char message[] = "window_opacity\0on\0window_animation_duration\0""0.2\0mouse_follows_focus\0on\0";
    char *reply = unsupported_reply(handle_domain_config, message);

    TEST_CHECK(strstr(reply, "'window_opacity' is not supported") != NULL, true);
    TEST_CHECK(strstr(reply, "'window_animation_duration' is not supported") != NULL, true);
    TEST_CHECK(strstr(reply, "unknown") == NULL, true);
    TEST_CHECK(g_window_manager.enable_mff, true);

    g_window_manager.enable_mff = false;
});

TEST_FUNC(unsupported_rule_key_keeps_the_other_parts_of_the_rule,
{
    char reply[1024] = {0};
    FILE *rsp = fmemopen(reply, sizeof(reply), "w");

    struct rule rule = {0};
    char text[] = "app=^Music$\0sticky=on\0manage=off\0";
    char *message = text;
    struct token token = get_token(&message);

    TEST_CHECK(parse_rule(rsp, &message, &rule, token), true);
    fclose(rsp);

    TEST_CHECK(strstr(reply, "'sticky' is not supported") != NULL, true);
    TEST_CHECK(string_equals(rule.app, "^Music$"), true);
    TEST_CHECK(rule.effects.manage, RULE_PROP_OFF);

    rule_destroy(&rule);
});

TEST_FUNC(unsupported_commands_give_the_reason,
{
    char reply[1024] = {0};
    FILE *rsp = fmemopen(reply, sizeof(reply), "w");
    char create_text[] = "--create\0";
    char focus_text[]  = "--focus\0";
    char *create_message = create_text;
    char *focus_message  = focus_text;
    struct token create = get_token(&create_message);
    struct token focus  = get_token(&focus_message);

    TEST_CHECK(fail_if_unsupported(rsp, unsupported_space, array_count(unsupported_space), create), true);
    TEST_CHECK(fail_if_unsupported(rsp, unsupported_space, array_count(unsupported_space), focus), false);
    fclose(rsp);

    TEST_CHECK(strstr(reply, "System Integrity Protection") != NULL, true);
});
