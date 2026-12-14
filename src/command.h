#ifndef COMMAND_H
#define COMMAND_H

//
// NOTE: Runs the same commands as "yabai -m" from inside yabai. A list of arguments ends with NULL.
//

// Event loop thread. The response can be NULL.
void command_run(const char **arguments, char *response, int size);

// All threads. The arguments must stay valid, for example in a static list.
void command_post(const char *const *arguments);

#endif
