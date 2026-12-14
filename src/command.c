extern struct event_loop g_event_loop;

//
// NOTE: A message is a list of strings, and an empty string ends it.
//

static bool command_message(const char **arguments, char *buffer, int size)
{
    int length = 0;
    memset(buffer, 0, size);

    for (; *arguments; ++arguments) {
        int argument_length = strlen(*arguments) + 1;
        if (length + argument_length + 1 > size) return false;
        memcpy(buffer + length, *arguments, argument_length);
        length += argument_length;
    }

    return true;
}

void command_run(const char **arguments, char *response, int size)
{
    // NOTE: A rule can have a long pattern, so the message has no fixed size.
    int message_size = 2;
    for (const char **argument = arguments; *argument; ++argument) message_size += strlen(*argument) + 1;

    char *message = malloc(message_size);
    if (!message) return;

    char *output = NULL;
    size_t length = 0;
    FILE *rsp = command_message(arguments, message, message_size) ? open_memstream(&output, &length) : NULL;
    if (!rsp) {
        free(message);
        return;
    }

    handle_message(rsp, message);
    fclose(rsp);
    free(message);

    if (response) {
        snprintf(response, size, "%s", output);
        response[strcspn(response, "\n")] = '\0';
    }
    free(output);
}

void command_post(const char *const *arguments)
{
    event_loop_post(&g_event_loop, RUN_COMMAND, (void *) arguments, 0);
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-parameter"
static EVENT_HANDLER(RUN_COMMAND)
{
    command_run(context, NULL, 0);
}
#pragma clang diagnostic pop
