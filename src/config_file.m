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

enum config_file_option config_file_find_option(const char *text, const char *space, const char *option, int *offset, int *length)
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
// NOTE: Finds the commands that the settings file can replace. Such a command sets only options, each one
// in a simple way and for all spaces. Returns the text without these commands, or NULL if there are none.
// Each moved option gets the place of its value in the old text. The other options get a length of 0.
// Free the result.
//

static char *config_file_text_without_simple_commands(const char *text, const char *const *options, int option_count, int *offsets, int *lengths)
{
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

    struct shell_reader reader = { .next = text };
    while (shell_next_line(&reader)) {
        int word_count = buf_len(reader.words);
        int simple_count = 0;
        bool is_in_line[option_count];

        // NOTE: A simple option is in the file one time, so its value is in this line or in no other line.
        for (int i = 0; i < option_count; ++i) {
            is_in_line[i] = is_simple[i] && offsets[i] >= reader.line - text && offsets[i] < reader.next - text;
            simple_count += is_in_line[i];
        }

        // NOTE: Each option of the command must be simple.
        if (config_file_is_plain_config(&reader) && simple_count && word_count == CONFIG_FILE_PREFIX_COUNT + 2 * simple_count) {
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
