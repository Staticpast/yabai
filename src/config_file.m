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

enum config_file_option config_file_find_option(const char *text, const char *option, int *offset, int *length)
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
        bool is_plain = config_file_is_word_char(*c);
        bool is_for_space = false;
        bool is_value_next = false;
        int line_count = 0;
        int word_count = 0;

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
            } else if (word_count == array_count(prefix) && config_file_word_equals(word, word_length, "--space")) {
                is_for_space = true;
            }

            bool is_option = config_file_word_equals(word, word_length, option);
            if (is_option) ++line_count;

            // NOTE: The words after "config" are pairs of an option and a value.
            bool is_option_position = word_count >= array_count(prefix) && (word_count - array_count(prefix)) % 2 == 0;
            if (is_value_next) {
                *offset = word - text;
                *length = word_length;
                has_value = true;
                is_value_next = false;
            } else if (is_option && is_option_position) {
                is_value_next = true;
            }

            ++word_count;
        }

        if (line_count && !(is_for_space && is_plain)) {
            option_count += line_count;
            if (!is_plain || is_value_next) is_simple = false;
        }

        if (*c) ++c;
    }

    if (!option_count) return CONFIG_FILE_OPTION_NONE;
    return option_count == 1 && has_value && is_simple ? CONFIG_FILE_OPTION_SIMPLE : CONFIG_FILE_OPTION_COMPLEX;
}

//
// NOTE: Returns a new text, or NULL if the value is not safe to change. Free the result.
//

static char *config_file_text_with_option(const char *text, const char *option, const char *value)
{
    int offset, length;
    char *result = NULL;
    if (config_file_find_option(text, option, &offset, &length) != CONFIG_FILE_OPTION_SIMPLE) return NULL;
    if (asprintf(&result, "%.*s%s%s", offset, text, value, text + offset + length) < 0) return NULL;
    return result;
}

//
// NOTE: The path where get_config_file looks first.
//

static bool config_file_new_path(const char *xdg_home, const char *home, char *buffer, int size)
{
    int length = 0;

    if (xdg_home && *xdg_home) {
        length = snprintf(buffer, size, "%s/yabai/yabairc", xdg_home);
    } else if (home && *home) {
        length = snprintf(buffer, size, "%s/.config/yabai/yabairc", home);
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
// into a repository. Change the target and keep the link.
//

static bool config_file_write(const char *text)
{
    char path[PATH_MAX];
    char temp_path[PATH_MAX + 16];
    struct stat info;

    if (!realpath(g_config_file, path) || stat(path, &info) == -1) return false;
    snprintf(temp_path, sizeof(temp_path), "%s.XXXXXX", path);

    int handle = mkstemp(temp_path);
    if (handle == -1) return false;

    size_t size = strlen(text);
    bool success = write(handle, text, size) == (ssize_t) size && fchmod(handle, info.st_mode & 07777) == 0 && fsync(handle) == 0;
    if (close(handle) == -1) success = false;
    if (success) success = rename(temp_path, path) == 0;
    if (!success) unlink(temp_path);
    return success;
}

bool config_file_set_option(const char *option, const char *value)
{
    // NOTE: Read the file again, because the user can have it open in an editor.
    NSString *text = config_file_read();
    char *new_text = text ? config_file_text_with_option([text UTF8String], option, value) : NULL;
    bool success = new_text && config_file_write(new_text);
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
    if (!config_file_new_path(getenv("XDG_CONFIG_HOME"), getenv("HOME"), path, sizeof(path))) return false;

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

void config_file_open(void)
{
    app_open_in_editor(g_config_file);
}
