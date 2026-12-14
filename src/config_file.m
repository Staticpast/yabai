extern char g_config_file[4096];

//
// NOTE: Functions without files. The tests use them.
//

static bool config_file_is_number(struct shell_word word)
{
    for (int i = 0; i < word.length; ++i) {
        if (!isdigit((unsigned char) word.text[i])) return false;
    }
    return word.length > 0;
}

//
// NOTE: The words after the prefix are the space and the pairs of an option and a value.
//

#define CONFIG_FILE_PREFIX_COUNT 3

static bool config_file_is_plain_config(struct shell_reader *reader)
{
    static const char *prefix[CONFIG_FILE_PREFIX_COUNT] = { "yabai", "-m", "config" };

    if (!reader->is_plain || (int) buf_len(reader->words) < CONFIG_FILE_PREFIX_COUNT) return false;
    for (int i = 0; i < CONFIG_FILE_PREFIX_COUNT; ++i) {
        if (!shell_word_equals(reader->words[i], prefix[i])) return false;
    }
    return true;
}

//
// NOTE: An option is simple if the settings file can replace its command. Then the offset and the length are
// the place of its value in the text.
//

enum config_file_option
{
    CONFIG_FILE_OPTION_NONE,
    CONFIG_FILE_OPTION_SIMPLE,
    CONFIG_FILE_OPTION_COMPLEX
};

static enum config_file_option config_file_find_option(const char *text, const char *space, const char *option, int *offset, int *length)
{
    int option_count = 0;
    bool is_simple = true;
    bool has_value = false;

    // NOTE: The file can be a script for another program.
    if (strncmp(text, "#!", 2) == 0) {
        int end = strcspn(text, "\n");
        if (end < 4 || strncmp(text + end - 2, "sh", 2) != 0) is_simple = false;
    }

    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) {
        struct shell_word value = {0};
        bool is_plain = config_file_is_plain_config(&reader);
        bool is_for_this_space = false;
        int line_count = 0;
        int config_count = 0;
        int space_count = 0;
        int option_start = CONFIG_FILE_PREFIX_COUNT;

        for (int i = 0; i < (int) buf_len(reader.words); ++i) {
            struct shell_word word = reader.words[i];
            if (shell_word_equals(word, "config")) ++config_count;

            if (i > 0 && shell_word_equals(reader.words[i - 1], "config") && shell_word_equals(word, "--space")) {
                ++space_count;
                option_start += 2;
            }

            // NOTE: A space can have another selector, for example a label. It can be the space that the caller looks for.
            if (i > 0 && shell_word_equals(reader.words[i - 1], "--space")) {
                bool is_number = config_file_is_number(word);
                if (!is_number) is_plain = false;
                if (space && (!is_number || shell_word_equals(word, space))) is_for_this_space = true;
            }

            if (!shell_word_equals(word, option)) continue;
            ++line_count;

            bool is_option = i >= option_start && (i - option_start) % 2 == 0;
            if (is_option && i + 1 < (int) buf_len(reader.words)) value = reader.words[i + 1];
        }

        // NOTE: A line can have more than one command. Then it can be for all spaces and for one space.
        bool is_for_caller = space ? is_for_this_space : space_count == 0 || space_count < config_count;
        if (!line_count || !is_for_caller) continue;

        option_count += line_count;
        if (!is_plain || !value.length) is_simple = false;

        if (value.length) {
            *offset = value.text - text;
            *length = value.length;
            has_value = true;
        }
    }

    if (!option_count) return CONFIG_FILE_OPTION_NONE;
    return option_count == 1 && has_value && is_simple ? CONFIG_FILE_OPTION_SIMPLE : CONFIG_FILE_OPTION_COMPLEX;
}

bool config_file_has_option(const char *text, const char *space, const char *option)
{
    int offset, length;
    return config_file_find_option(text, space, option, &offset, &length) != CONFIG_FILE_OPTION_NONE;
}

//
// NOTE: Finds the commands that the settings file can replace. Such a command sets only options, each one
// in a simple way, for all spaces or for the space with this number. Returns the text without these commands,
// or NULL if there are none. Each moved option gets the place of its value in the old text. The other options
// get a length of 0. Free the result.
//
// The caller can want only some of the options. Then a command moves only if it sets one of them. The other
// options of that command move with it.
//

static char *config_file_text_without_simple_commands(const char *text, const char *space, const char *const *options, const bool *is_wanted, int option_count, int *offsets, int *lengths)
{
    // NOTE: A command for one space has "--space" and the number of the space after the prefix.
    int prefix_count = CONFIG_FILE_PREFIX_COUNT + (space ? 2 : 0);

    bool is_simple[option_count];
    bool is_moved[option_count];
    bool has_moved = false;

    for (int i = 0; i < option_count; ++i) {
        is_simple[i] = config_file_find_option(text, space, options[i], &offsets[i], &lengths[i]) == CONFIG_FILE_OPTION_SIMPLE;
        is_moved[i] = false;
    }

    char *result = malloc(strlen(text) + 1);
    int used = 0;
    if (!result) return NULL;

    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) {
        int word_count = buf_len(reader.words);
        int simple_count = 0;
        int wanted_count = 0;
        bool is_in_line[option_count];

        // NOTE: A simple option is in the file one time, so its value is in this line or in no other line.
        for (int i = 0; i < option_count; ++i) {
            is_in_line[i] = is_simple[i] && offsets[i] >= reader.line - text && offsets[i] < reader.next - text;
            simple_count += is_in_line[i];
            wanted_count += is_in_line[i] && (!is_wanted || is_wanted[i]);
        }

        bool is_for_caller = config_file_is_plain_config(&reader) && word_count >= prefix_count;
        if (is_for_caller && space) {
            is_for_caller = shell_word_equals(reader.words[CONFIG_FILE_PREFIX_COUNT], "--space") && shell_word_equals(reader.words[CONFIG_FILE_PREFIX_COUNT + 1], space);
        }

        // NOTE: Each option of the command must be simple.
        if (is_for_caller && wanted_count && word_count == prefix_count + 2 * simple_count) {
            for (int i = 0; i < option_count; ++i) is_moved[i] |= is_in_line[i];
            has_moved = true;
        } else {
            memcpy(result + used, reader.line, reader.next - reader.line);
            used += reader.next - reader.line;
        }
    }

    result[used] = '\0';
    for (int i = 0; i < option_count; ++i) {
        if (!is_moved[i]) lengths[i] = 0;
    }

    if (!has_moved) {
        free(result);
        return NULL;
    }

    return result;
}

//
// NOTE: Returns the numbers after "--space" in the text. A command with such a number can be too complex to move.
//

static NSArray *config_file_space_numbers(const char *text)
{
    NSMutableArray *numbers = [NSMutableArray array];

    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) {
        for (int i = 1; i < (int) buf_len(reader.words); ++i) {
            struct shell_word word = reader.words[i];
            if (!shell_word_equals(reader.words[i - 1], "--space")) continue;
            if (!config_file_is_number(word) || word.text[0] == '0' || word.length > 4) continue;

            NSString *number = [[[NSString alloc] initWithBytes:word.text length:word.length encoding:NSUTF8StringEncoding] autorelease];
            if (![numbers containsObject:number]) [numbers addObject:number];
        }
    }

    return numbers;
}

//
// NOTE: Returns the length of the text in double quotes that starts here, or -1 if the shell changes the
// text. The shell keeps "$" at the end of a pattern, for example in "^Mail$" and "^(Mail|Notes)$". It also
// keeps a backslash before a normal character, for example in "Chrome\.app".
//

static int config_file_plain_quoted_length(const char *c)
{
    int length = 0;

    for (; c[length] != '"'; ++length) {
        if (c[length] == '\0' || c[length] == '\n' || c[length] == '`') return -1;
        if (c[length] == '$' && !strchr("\")| ", c[length + 1]))         return -1;
        if (c[length] == '\\' && strchr("$`\"\\\n", c[length + 1]))    return -1;
    }

    return length;
}

//
// NOTE: Reads one word of a shell command and adds it to the data without its quotes. A word is plain if
// the shell does not change it: it has no variables, commands, patterns or escapes. Returns the end of the
// word, or NULL if the word is not plain.
//

static const char *config_file_read_plain_word(const char *c, NSMutableData *word)
{
    while (*c && *c != ' ' && *c != '\t' && *c != '\n' && !(c[0] == '\\' && c[1] == '\n')) {
        if (*c == '\'' || *c == '"') {
            int length = *c == '"' ? config_file_plain_quoted_length(c + 1) : (int) strcspn(c + 1, "'\n");
            if (length < 0 || c[1 + length] != *c) return NULL;

            [word appendBytes:c + 1 length:length];
            c += length + 2;
        } else if (shell_is_word_char(*c) || strchr("=!/,+@%", *c)) {
            [word appendBytes:c length:1];
            c += 1;
        } else {
            return NULL;
        }
    }

    return c;
}

//
// NOTE: The label of a rule can be one time in the settings file. In the config file, the last rule with a
// label wins. So a rule does not move if the text after it has the label again.
//

static bool config_file_has_label(const char *text, NSString *label)
{
    const char *name = [label UTF8String];
    int length = strlen(name);

    for (const char *c = text; (c = strstr(c, "label="));) {
        c += strlen("label=");
        const char *value = *c == '"' || *c == '\'' ? c + 1 : c;
        if (strncmp(value, name, length) == 0 && (!value[length] || strchr(" \t\n\\\"'", value[length]))) return true;
    }
    return false;
}

//
// NOTE: Returns the parts of the rule if the command is "yabai -m rule --add <key>=<value> ...", starts at
// the first column and has only plain words. Each part is a "<key>=<value>" text.
//

static NSArray *config_file_plain_rule(const char *line, const char *end)
{
    static const char *prefix[] = { "yabai", "-m", "rule", "--add" };

    NSMutableArray *parts = [NSMutableArray array];
    int word_count = 0;
    if (!shell_is_word_char(*line)) return nil;

    for (const char *c = line; c < end;) {
        if (c[0] == '\\' && c[1] == '\n')          { c += 2; continue; }
        if (*c == ' ' || *c == '\t' || *c == '\n') { c += 1; continue; }
        if (*c == '#') break;

        NSMutableData *data = [NSMutableData data];
        c = config_file_read_plain_word(c, data);
        if (!c) return nil;

        NSString *word = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
        if (!word) return nil;

        if (word_count < array_count(prefix)) {
            if (![word isEqualToString:@(prefix[word_count])]) return nil;
        } else {
            // NOTE: The key has only letters, and "!" at its end for an exclusion.
            NSUInteger equals = [word rangeOfString:@"="].location;
            if (equals == NSNotFound || equals == 0) return nil;

            NSString *key = [word substringToIndex:equals];
            if ([key hasSuffix:@"!"]) key = [key substringToIndex:[key length] - 1];
            if (![key length] || [key rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz-_"] invertedSet]].location != NSNotFound) return nil;

            [parts addObject:word];
        }

        ++word_count;
    }

    return [parts count] ? parts : nil;
}

//
// NOTE: Finds the rule commands that the settings file can replace. The rules of the settings file are
// before the rules of the config file. So that the order of the rules stays, only the plain commands before
// the first other rule command move. Returns the rules, or nil if there are none. Free the new text.
//

static NSArray *config_file_plain_rules(const char *text, char **new_text)
{
    NSMutableArray *rules = [NSMutableArray array];
    char *result = malloc(strlen(text) + 1);
    int used = 0;
    bool can_move = true;
    if (!result) return nil;

    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) {
        const char *line = reader.line;
        const char *c = reader.next;

        NSArray *rule = can_move && reader.is_independent ? config_file_plain_rule(line, c) : nil;
        NSString *label = file_rules_user_label(rule);
        if (label && (file_rules_label_problem(label) || config_file_has_label(c, label))) rule = nil;
        if (rule) {
            [rules addObject:rule];
            continue;
        }

        // NOTE: A line that is not a comment and has these words can add a rule.
        const char *first = line + strspn(line, " \t");
        NSString *command = [[[NSString alloc] initWithBytes:line length:c - line encoding:NSUTF8StringEncoding] autorelease];
        if (*first != '#' && (!command || ([command containsString:@"rule"] && [command containsString:@"--add"]))) can_move = false;

        memcpy(result + used, line, c - line);
        used += c - line;
    }

    result[used] = '\0';
    if (![rules count] || !new_text) {
        free(result);
        return [rules count] ? rules : nil;
    }

    *new_text = result;
    return rules;
}

static NSString *config_file_new_text(void)
{
    return [NSString stringWithFormat:@"#!/usr/bin/env sh\n\n"
                                      @"# This script runs at the start, after Yabai applies config.toml. Use it for signals, conditions and other commands.\n"
                                      @"# The commands are in the documentation: %@/blob/staticpast/doc/yabai.asciidoc\n\n", APP_URL];
}

//
// NOTE: Functions for the file.
//

bool config_file_exists(void)
{
    return g_config_file[0] && file_exists(g_config_file);
}

NSString *config_file_display_path(void)
{
    return user_file_display_path(g_config_file);
}

NSString *config_file_read(void)
{
    if (!config_file_exists()) return nil;
    return [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_config_file] encoding:NSUTF8StringEncoding error:nil];
}

bool config_file_create(void)
{
    char path[sizeof(g_config_file)];
    if (!user_file_new_path(getenv("XDG_CONFIG_HOME"), getenv("HOME"), "yabairc", path, sizeof(path))) return false;

    user_file_create_directory(path);

    // NOTE: "x" fails if the file exists, so this does not replace a config file.
    FILE *handle = fopen(path, "wx");
    if (!handle) {
        warn("yabai: could not create config file '%s': %s\n", path, strerror(errno));
        notify("configuration", "could not create file '%s'", path);
        return false;
    }

    fputs([config_file_new_text() UTF8String], handle);
    fclose(handle);
    snprintf(g_config_file, sizeof(g_config_file), "%s", path);
    return true;
}

//
// NOTE: True if the copy has each line of the text, in the same order. Then the copy has all that the user wrote.
//

static bool config_file_copy_has_lines(const char *copy, const char *text)
{
    while (*text) {
        size_t length = strcspn(text, "\n");
        bool is_found = false;

        while (*copy && !is_found) {
            size_t copy_length = strcspn(copy, "\n");
            is_found = copy_length == length && strncmp(copy, text, length) == 0;
            copy += copy_length + (copy[copy_length] == '\n');
        }

        if (!is_found) return false;
        text += length + (text[length] == '\n');
    }

    return true;
}

//
// NOTE: Does not replace a file, because it can be a copy that the user made. The copy has the mode of the
// config file, because the file can be private or executable.
//
// A change in the settings window removes one command at a time. yabai does not make one more copy while the
// last copy has all lines of the config file.
//

static bool config_file_save_copy(const char *text)
{
    struct stat info;
    if (stat(g_config_file, &info) == -1) return false;

    NSString *last_copy = nil;
    for (int i = 1; i < 10; ++i) {
        char path[sizeof(g_config_file) + 16];
        if (i == 1) snprintf(path, sizeof(path), "%s.bak", g_config_file);
        else        snprintf(path, sizeof(path), "%s.bak.%d", g_config_file, i);

        if (file_exists(path)) {
            last_copy = [NSString stringWithContentsOfFile:@(path) encoding:NSUTF8StringEncoding error:nil];
            continue;
        }

        if (last_copy && config_file_copy_has_lines([last_copy UTF8String], text)) return true;

        FILE *handle = fopen(path, "wx");
        if (!handle) return false;

        bool success = fchmod(fileno(handle), info.st_mode & 07777) == 0 && fputs(text, handle) != EOF;
        if (fclose(handle) == EOF) success = false;
        return success;
    }

    return last_copy && config_file_copy_has_lines([last_copy UTF8String], text);
}

bool config_file_remove_commands(const char *old_text, const char *new_text)
{
    bool success = config_file_save_copy(old_text) && user_file_write(g_config_file, new_text);
    if (!success) {
        warn("yabai: could not change config file '%s'\n", g_config_file);
        notify("configuration", "could not change file '%s'", g_config_file);
    }
    return success;
}

void config_file_open(void)
{
    app_open_in_editor(g_config_file);
}
