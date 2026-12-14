extern char g_config_file[4096];

//
// NOTE: Functions without files. The tests use them.
//

static inline bool config_file_is_word_char(char c)
{
    return isalnum((unsigned char) c) || c == '_' || c == '-' || c == '.' || c == ':';
}

static inline bool config_file_word_equals(const char *word, int length, const char *text)
{
    return (int) strlen(text) == length && strncmp(word, text, length) == 0;
}

static inline bool config_file_is_number(const char *word, int length)
{
    for (int i = 0; i < length; ++i) {
        if (!isdigit((unsigned char) word[i])) return false;
    }
    return length > 0;
}

enum config_file_option config_file_find_option(const char *text, const char *space, const char *option, int *offset, int *length)
{
    static const char *prefix[] = { "yabai", "-m", "config" };

    int option_count = 0;
    bool is_simple = true;
    bool has_value = false;

    // NOTE: The file can be a script for another program.
    if (strncmp(text, "#!", 2) == 0) {
        int end = strcspn(text, "\n");
        if (end < 4 || strncmp(text + end - 2, "sh", 2) != 0) is_simple = false;
    }

    for (const char *c = text; *c;) {
        const char *line = c;
        const char *last_word = NULL;
        int last_length = 0;

        bool is_plain = config_file_is_word_char(*c);
        bool is_value_next = false;
        bool has_line_value = false;
        bool is_for_this_space = false;
        int line_offset = 0;
        int line_length = 0;
        int line_count = 0;
        int config_count = 0;
        int space_count = 0;
        int word_count = 0;
        int option_start = array_count(prefix);

        while (*c && *c != '\n') {
            if (c[0] == '\\' && c[1] == '\n') { c += 2; continue; }
            if (*c == ' ' || *c == '\t')        { c += 1; continue; }

            if (*c == '#' && (c == line || c[-1] == ' ' || c[-1] == '\t')) {
                c += strcspn(c, "\n");
                break;
            }

            if (!config_file_is_word_char(*c)) {
                is_plain = false;
                c += 1;
                continue;
            }

            const char *word = c;
            while (config_file_is_word_char(*c)) ++c;
            int word_length = c - word;

            if (word_count < array_count(prefix) && !config_file_word_equals(word, word_length, prefix[word_count])) is_plain = false;

            if (config_file_word_equals(word, word_length, "config")) ++config_count;

            if (last_word && config_file_word_equals(last_word, last_length, "config") && config_file_word_equals(word, word_length, "--space")) {
                ++space_count;
                option_start += 2;
            }

            // NOTE: A space can have another selector, for example a label. It can be the space that the caller looks for.
            if (last_word && config_file_word_equals(last_word, last_length, "--space")) {
                bool is_number = config_file_is_number(word, word_length);
                if (!is_number) is_plain = false;
                if (space && (!is_number || config_file_word_equals(word, word_length, space))) is_for_this_space = true;
            }

            bool is_option = config_file_word_equals(word, word_length, option);
            if (is_option) ++line_count;

            // NOTE: The words after "config" and the space are pairs of an option and a value.
            if (is_value_next) {
                line_offset = word - text;
                line_length = word_length;
                has_line_value = true;
                is_value_next = false;
            } else if (is_option && word_count >= option_start && (word_count - option_start) % 2 == 0) {
                is_value_next = true;
            }

            last_word = word;
            last_length = word_length;
            ++word_count;
        }

        // NOTE: A line can have more than one command. Then it can be for all spaces and for one space.
        bool is_for_caller = space ? is_for_this_space : space_count == 0 || space_count < config_count;
        if (line_count && is_for_caller) {
            option_count += line_count;
            if (!is_plain || !has_line_value) is_simple = false;

            if (has_line_value) {
                *offset = line_offset;
                *length = line_length;
                has_value = true;
            }
        }

        if (*c) ++c;
    }

    if (!option_count) return CONFIG_FILE_OPTION_NONE;
    return option_count == 1 && has_value && is_simple ? CONFIG_FILE_OPTION_SIMPLE : CONFIG_FILE_OPTION_COMPLEX;
}

//
// NOTE: Returns a new text, or NULL if the value is not safe to change. Free the result.
//

static char *config_file_text_with_option(const char *text, const char *space, const char *option, const char *value)
{
    int offset, length;
    char *result = NULL;
    if (config_file_find_option(text, space, option, &offset, &length) != CONFIG_FILE_OPTION_SIMPLE) return NULL;
    if (asprintf(&result, "%.*s%s%s", offset, text, value, text + offset + length) < 0) return NULL;
    return result;
}

//
// NOTE: The place in a shell script that the caller reads. A line that depends on other lines cannot move,
// for example a line between "if" and "fi", in a function, in a string with more lines, in a here-document or
// after a line that ends with "&&". This is not a shell parser. If it does not know the end of a block, no
// line after the start of the block moves.
//

struct config_file_place
{
    const char *at;
    int depth;              // The blocks that are open, for example "if".
    int brackets;           // The round brackets that are open.
    char quote;             // The quote that is open, or 0.
    bool is_command_start;  // The next word is the name of a command.
    bool is_continued;      // The command goes on after "&&", "||" or "|".
    const char *end_word;   // The word that ends the here-document, or NULL.
    int end_length;
    bool is_in_document;
};

static inline bool config_file_is_one_of(const char *word, int length, const char *const *list, int count)
{
    for (int i = 0; i < count; ++i) {
        if (config_file_word_equals(word, length, list[i])) return true;
    }
    return false;
}

static void config_file_place_read_word(struct config_file_place *place, const char *word, int length)
{
    static const char *starts[] = { "if", "case", "do" };
    static const char *ends[] = { "fi", "esac", "done", "}" };
    static const char *before_command[] = { "if", "then", "elif", "else", "while", "until", "do", "!", "time" };

    bool is_start = place->is_command_start;
    bool opens_command = strchr("(){", word[length - 1]) != NULL;
    place->is_continued = false;

    // NOTE: The pattern of a "case" has a bracket that closes and no bracket that opens.
    for (int i = 0; i < length; ++i) {
        if (word[i] == '\\')                            ++i;
        else if (word[i] == '(')                         ++place->brackets;
        else if (word[i] == ')' && place->brackets > 0)  --place->brackets;
    }

    while (length && word[0] == '(')          { ++word; --length; is_start = true; }
    while (length && word[length - 1] == ')') --length;

    bool is_block = length && word[length - 1] == '{' && (length == 1 || word[length - 2] != '$');
    if (is_block || (is_start && config_file_is_one_of(word, length, starts, array_count(starts))))            ++place->depth;
    else if (is_start && place->depth > 0 && config_file_is_one_of(word, length, ends, array_count(ends)))     --place->depth;

    place->is_command_start = opens_command || (is_start && config_file_is_one_of(word, length, before_command, array_count(before_command)));
}

//
// NOTE: Reads the script up to the start of a line. Returns true if the line does not depend on other lines.
//

static bool config_file_place_is_free(struct config_file_place *place, const char *line)
{
    while (place->at < line) {
        const char *c = place->at;

        if (place->is_in_document) {
            int length = strcspn(c, "\n");
            int tabs = strspn(c, "\t");
            if (length - tabs == place->end_length && strncmp(c + tabs, place->end_word, place->end_length) == 0) {
                place->is_in_document = false;
                place->end_word = NULL;
            }
            place->at = c[length] ? c + length + 1 : c + length;
            continue;
        }

        if (place->quote) {
            if (place->quote == '"' && *c == '\\' && c[1]) { place->at += 2; continue; }
            if (*c == place->quote) place->quote = 0;
            place->at += 1;
            continue;
        }

        if (*c == '\n') {
            place->is_command_start = true;
            place->is_in_document = place->end_word != NULL;
            place->at += 1;
        } else if (*c == ' ' || *c == '\t') {
            place->at += 1;
        } else if (*c == '\\' && c[1] == '\n') {
            place->at += 2;
        } else if (*c == '#') {
            place->at += strcspn(c, "\n");
        } else if (*c == ';' || *c == '&' || *c == '|') {
            place->is_continued = *c == '|' || (*c == '&' && c[1] == '&');
            place->is_command_start = true;
            place->at += c[1] == *c ? 2 : 1;
        } else if (strncmp(c, "<<<", 3) == 0) {
            place->at += 3;
        } else if (strncmp(c, "<<", 2) == 0) {
            c += 2;
            c += *c == '-';
            c += strspn(c, " \t");
            c += *c == '\\' || *c == '"' || *c == '\'';
            place->end_word = c;
            place->end_length = strcspn(c, " \t\n;&|)\"'");
            place->at = c + place->end_length;
            place->at += *place->at == '"' || *place->at == '\'';
        } else {
            // NOTE: A quote can be in a word, for example in app="^Mail$".
            const char *word = c;
            while (*c && !strchr(" \t\n;&|<\"'", *c) && !(c[0] == '\\' && c[1] == '\n')) c += (*c == '\\' && c[1]) ? 2 : 1;
            if (c > word) {
                config_file_place_read_word(place, word, c - word);
            } else {
                if (*c != '<') place->quote = *c;
                place->is_command_start = false;
                place->is_continued = false;
                c += 1;
            }
            place->at = c;
        }
    }

    return !place->depth && !place->brackets && !place->quote && !place->is_continued && !place->is_in_document;
}

//
// NOTE: Finds the commands that the settings file can replace. Such a command sets only options, each one
// in a simple way and for all spaces. Returns the text without these commands, or NULL if there are none.
// Each moved option gets the place of its value in the old text. The other options get a length of 0.
// Free the result.
//

static char *config_file_text_without_simple_commands(const char *text, const char *const *options, int option_count, int *offsets, int *lengths)
{
    static const char *prefix[] = { "yabai", "-m", "config" };

    bool is_simple[option_count];
    bool is_moved[option_count];
    bool has_moved = false;

    for (int i = 0; i < option_count; ++i) {
        is_simple[i] = config_file_find_option(text, NULL, options[i], &offsets[i], &lengths[i]) == CONFIG_FILE_OPTION_SIMPLE;
        is_moved[i] = false;
    }

    char *result = malloc(strlen(text) + 1);
    int used = 0;
    if (!result) return NULL;

    struct config_file_place place = { .at = text, .is_command_start = true };
    for (const char *c = text; *c;) {
        const char *line = c;
        bool is_plain = config_file_is_word_char(*c) && config_file_place_is_free(&place, line);
        bool is_in_line[option_count];
        int word_count = 0;
        int option = -1;

        for (int i = 0; i < option_count; ++i) is_in_line[i] = false;

        while (*c && *c != '\n') {
            if (c[0] == '\\' && c[1] == '\n') { c += 2; continue; }
            if (*c == ' ' || *c == '\t')        { c += 1; continue; }

            if (*c == '#' && (c == line || c[-1] == ' ' || c[-1] == '\t')) {
                c += strcspn(c, "\n");
                break;
            }

            if (!config_file_is_word_char(*c)) {
                is_plain = false;
                c += 1;
                continue;
            }

            const char *word = c;
            while (config_file_is_word_char(*c)) ++c;
            int word_length = c - word;

            if (word_count < array_count(prefix)) {
                if (!config_file_word_equals(word, word_length, prefix[word_count])) is_plain = false;
            } else if ((word_count - array_count(prefix)) % 2 == 0) {
                option = -1;
                for (int i = 0; i < option_count; ++i) {
                    if (is_simple[i] && config_file_word_equals(word, word_length, options[i])) option = i;
                }
                if (option == -1) is_plain = false;
            } else if (option != -1 && offsets[option] == word - text) {
                is_in_line[option] = true;
            } else {
                is_plain = false;
            }

            ++word_count;
        }

        if (*c) ++c;

        if (is_plain && word_count > array_count(prefix) && (word_count - array_count(prefix)) % 2 == 0) {
            for (int i = 0; i < option_count; ++i) is_moved[i] |= is_in_line[i];
            has_moved = true;
        } else {
            memcpy(result + used, line, c - line);
            used += c - line;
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
        } else if (config_file_is_word_char(*c) || strchr("=!/,+@%", *c)) {
            [word appendBytes:c length:1];
            c += 1;
        } else {
            return NULL;
        }
    }

    return c;
}

//
// NOTE: Returns the end of a command that starts here. A backslash continues the command on the next line, but
// not at the end of a comment.
//

static const char *config_file_command_end(const char *c)
{
    const char *start = c;
    char quote = 0;

    while (*c && *c != '\n') {
        if (c[0] == '\\' && c[1] && quote != '\'') { c += 2; continue; }

        if (quote)                         quote = *c == quote ? 0 : quote;
        else if (*c == '"' || *c == '\'') quote = *c;
        else if (*c == '#' && (c == start || isspace((unsigned char) c[-1]))) {
            c += strcspn(c, "\n");
            break;
        }
        ++c;
    }

    return *c ? c + 1 : c;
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
    if (!config_file_is_word_char(*line)) return nil;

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
    struct config_file_place place = { .at = text, .is_command_start = true };
    if (!result) return nil;

    for (const char *c = text; *c;) {
        const char *line = c;
        c = config_file_command_end(line);

        NSArray *rule = can_move && config_file_place_is_free(&place, line) ? config_file_plain_rule(line, c) : nil;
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

//
// NOTE: The path where yabai looks first for a file with this name. A new file goes there.
//

static bool config_file_new_path(const char *xdg_home, const char *home, const char *name, char *buffer, int size)
{
    int length = 0;

    if (xdg_home && *xdg_home) {
        length = snprintf(buffer, size, "%s/yabai/%s", xdg_home, name);
    } else if (home && *home) {
        length = snprintf(buffer, size, "%s/.config/yabai/%s", home, name);
    }

    return length > 0 && length < size;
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
    return [[NSString stringWithUTF8String:g_config_file] stringByAbbreviatingWithTildeInPath];
}

NSString *config_file_read(void)
{
    if (!config_file_exists()) return nil;
    return [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_config_file] encoding:NSUTF8StringEncoding error:nil];
}

//
// NOTE: Replaces the file with a rename, so that the file is never incomplete. The file can be a link
// into a repository. Change the target and keep the link. A new file needs its directory.
//

static bool config_file_write_to(const char *file, const char *text)
{
    char path[PATH_MAX];
    char temp_path[PATH_MAX + 16];
    struct stat info;
    mode_t mode = 0644;

    if (realpath(file, path)) {
        if (stat(path, &info) == -1) return false;
        mode = info.st_mode & 07777;
    } else if (errno == ENOENT && lstat(file, &info) == -1) {
        if (snprintf(path, sizeof(path), "%s", file) >= (int) sizeof(path)) return false;
    } else {
        // NOTE: For example a link without a target. A rename would replace the link.
        return false;
    }

    snprintf(temp_path, sizeof(temp_path), "%s.XXXXXX", path);

    int handle = mkstemp(temp_path);
    if (handle == -1) return false;

    size_t size = strlen(text);
    bool success = write(handle, text, size) == (ssize_t) size && fchmod(handle, mode) == 0 && fsync(handle) == 0;
    if (close(handle) == -1) success = false;
    if (success) success = rename(temp_path, path) == 0;
    if (!success) unlink(temp_path);
    return success;
}

bool config_file_set_option(const char *space, const char *option, const char *value)
{
    // NOTE: Read the file again, because the user can have it open in an editor.
    NSString *text = config_file_read();
    char *new_text = text ? config_file_text_with_option([text UTF8String], space, option, value) : NULL;
    bool success = new_text && config_file_write_to(g_config_file, new_text);
    free(new_text);

    if (!success) {
        warn("yabai: could not change config file '%s'\n", g_config_file);
        notify("configuration", "could not change file '%s'", g_config_file);
    }

    return success;
}

bool config_file_create(const char *text)
{
    char path[sizeof(g_config_file)];
    if (!config_file_new_path(getenv("XDG_CONFIG_HOME"), getenv("HOME"), "yabairc", path, sizeof(path))) return false;

    [[NSFileManager defaultManager] createDirectoryAtPath:[[NSString stringWithUTF8String:path] stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];

    // NOTE: "x" fails if the file exists, so this does not replace a config file.
    FILE *handle = fopen(path, "wx");
    if (!handle) {
        warn("yabai: could not create config file '%s': %s\n", path, strerror(errno));
        notify("configuration", "could not create file '%s'", path);
        return false;
    }

    fputs(text, handle);
    fclose(handle);
    snprintf(g_config_file, sizeof(g_config_file), "%s", path);
    return true;
}

//
// NOTE: Does not replace a file, because it can be a copy that the user made.
//

static bool config_file_save_copy(const char *text)
{
    for (int i = 1; i < 10; ++i) {
        char path[sizeof(g_config_file) + 16];
        if (i == 1) snprintf(path, sizeof(path), "%s.bak", g_config_file);
        else        snprintf(path, sizeof(path), "%s.bak.%d", g_config_file, i);

        FILE *handle = fopen(path, "wx");
        if (!handle && errno == EEXIST) continue;
        if (!handle) return false;

        bool success = fputs(text, handle) != EOF;
        if (fclose(handle) == EOF) success = false;
        return success;
    }

    return false;
}

bool config_file_remove_commands(const char *old_text, const char *new_text)
{
    bool success = config_file_save_copy(old_text) && config_file_write_to(g_config_file, new_text);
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
