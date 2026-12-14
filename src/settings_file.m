#define SETTINGS_FILE_NAME "config.toml"

// NOTE: A string in the file can have an escape sequence for each character.
#define SETTINGS_FILE_MAX_VALUE (8 * SETTINGS_MAX_VALUE)

static char g_settings_file[4096];

//
// NOTE: Functions without files. The tests use them.
//

static NSString *settings_file_new_text(void)
{
    return [NSString stringWithFormat:@"# The settings of Yabai for all spaces. The settings window changes this file and keeps your comments.\n"
                                      @"# A key is the name of a config command: %@/blob/staticpast/doc/yabai.asciidoc\n\n", APP_URL];
}

//
// NOTE: Writes the value of a config command as it is in the file.
//

static bool settings_file_toml_from_value(enum setting setting, const char *value, char *buffer, int size)
{
    enum toml_type type;

    switch (settings_type[setting]) {
    case SETTING_TYPE_TOGGLE:
        if (string_equals(value, "on"))  return snprintf(buffer, size, "true") < size;
        if (string_equals(value, "off")) return snprintf(buffer, size, "false") < size;
        break;
    case SETTING_TYPE_INTEGER:
    case SETTING_TYPE_FRACTION:
        if (toml_number_type(value, strlen(value), &type)) return snprintf(buffer, size, "%s", value) < size;
        break;
    case SETTING_TYPE_TEXT:
        break;
    }

    return toml_quote(value, buffer, size);
}

//
// NOTE: Returns the values of the settings in the text, or nil and an error. The config command checks a
// value later, so a value can have each type. The list gets the keys that are not a setting. A table is for
// a later version, so its keys are not in the list.
//

static NSDictionary *settings_file_values_of(const char *text, NSString **error, NSMutableArray *unknown)
{
    struct toml_document document;
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    if (!toml_parse(text, &document)) {
        if (error) *error = [NSString stringWithFormat:@"Line %d: %s", document.error_line, document.error];
        toml_free(&document);
        return nil;
    }

    for (int i = 0; i < buf_len(document.items); ++i) {
        struct toml_item *item = &document.items[i];
        if (item->table != TOML_ROOT) continue;

        int setting = -1;
        for (int j = 0; j < SETTING_COUNT; ++j) {
            if (toml_key_equals(text, item, settings_command[j])) setting = j;
        }

        if (setting == -1) {
            NSString *key = [[[NSString alloc] initWithBytes:text + item->key_offset length:item->key_length encoding:NSUTF8StringEncoding] autorelease];
            if (key) [unknown addObject:key];
            continue;
        }

        // NOTE: The config command does not accept an empty value, so the user gets a message about a value that is too long.
        char value[SETTINGS_MAX_VALUE];
        if (!toml_value_text(text, item, value, sizeof(value))) value[0] = '\0';
        if (item->type == TOML_BOOLEAN) snprintf(value, sizeof(value), "%s", string_equals(value, "true") ? "on" : "off");
        values[@(setting)] = @(value) ?: @"";
    }

    toml_free(&document);
    return values;
}

//
// NOTE: Returns nil if the text has an error.
//

static NSString *settings_file_text_with_values(NSString *text, NSDictionary *values)
{
    char *current = strdup([text UTF8String]);

    for (int i = 0; current && i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
        if (!value) continue;

        char toml[SETTINGS_FILE_MAX_VALUE];
        char *next = settings_file_toml_from_value(i, [value UTF8String], toml, sizeof(toml)) ? toml_text_with_value(current, settings_command[i], toml) : NULL;
        free(current);
        current = next;
    }

    NSString *result = current ? @(current) : nil;
    free(current);
    return result;
}

//
// NOTE: Older versions kept the settings in the preferences, with the config command as the key.
//

static NSDictionary *settings_file_values_from_saved(NSDictionary *saved, NSDictionary *except)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = saved[@(settings_command[i])];
        if ([value isKindOfClass:[NSString class]] && !except[@(i)]) values[@(i)] = value;
    }

    return values;
}

//
// NOTE: A setting keeps its value if its key is not in the file anymore, so the result has only new values.
//

static NSDictionary *settings_file_changes(NSDictionary *old_values, NSDictionary *new_values)
{
    NSMutableDictionary *changes = [NSMutableDictionary dictionary];

    for (NSNumber *setting in new_values) {
        if (![new_values[setting] isEqual:old_values[setting]]) changes[setting] = new_values[setting];
    }

    return changes;
}

//
// NOTE: Returns the values of the commands that can move from the config file to the settings file, or nil
// if there are none. Free the new text of the config file.
//

static NSDictionary *settings_file_values_in_config_text(const char *text, char **new_text)
{
    int offsets[SETTING_COUNT];
    int lengths[SETTING_COUNT];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    char *result = config_file_text_without_simple_commands(text, settings_command, SETTING_COUNT, offsets, lengths);
    if (!result) return nil;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (lengths[i]) values[@(i)] = [[[NSString alloc] initWithBytes:text + offsets[i] length:lengths[i] encoding:NSUTF8StringEncoding] autorelease];
    }

    if (new_text) *new_text = result;
    else          free(result);
    return values;
}

static uint32_t settings_file_mask(NSDictionary *values)
{
    uint32_t mask = 0;
    for (NSNumber *setting in values) mask |= 1u << [setting intValue];
    return mask;
}

//
// NOTE: Functions for the file.
//

// NOTE: The text that yabai read or wrote last. It is nil if yabai cannot read the file, and empty if there is no file.
static NSString *g_settings_file_text;

// NOTE: The values of the file that yabai applied last.
static NSDictionary *g_settings_file_values;

static NSString *g_settings_file_error;
static NSArray *g_settings_file_unknown;
static NSArray *g_settings_file_watched;
static FSEventStreamRef g_settings_file_stream;

static void settings_file_sync(void);

//
// NOTE: The same order as for the config file. A new file goes to the first place.
//

static void settings_file_find(void)
{
    const char *xdg_home = getenv("XDG_CONFIG_HOME");
    const char *home = getenv("HOME");

    if (config_file_new_path(xdg_home, NULL, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file)) && file_exists(g_settings_file)) return;
    if (config_file_new_path(NULL, home, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file)) && file_exists(g_settings_file)) return;
    if (!config_file_new_path(xdg_home, home, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file))) g_settings_file[0] = '\0';
}

bool settings_file_exists(void)
{
    return g_settings_file[0] && file_exists(g_settings_file);
}

NSString *settings_file_display_path(void)
{
    return [[NSString stringWithUTF8String:g_settings_file] stringByAbbreviatingWithTildeInPath];
}

NSString *settings_file_error(void)
{
    return g_settings_file_error;
}


//
// NOTE: Reads the file. If the file has an error, the values stay the same.
//

static void settings_file_load(void)
{
    NSString *text = @"";
    NSString *error = nil;
    NSMutableArray *unknown = [NSMutableArray array];
    NSDictionary *values = @{};

    if (settings_file_exists()) {
        text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_settings_file] encoding:NSUTF8StringEncoding error:nil];
        values = text ? settings_file_values_of([text UTF8String], &error, unknown) : nil;
        if (!text) error = @"The file is not UTF-8 text";
    }

    [g_settings_file_text release];
    g_settings_file_text = [text copy];
    [g_settings_file_error release];
    g_settings_file_error = [error copy];
    [g_settings_file_unknown release];
    g_settings_file_unknown = [unknown copy];

    if (values || !g_settings_file_values) {
        [g_settings_file_values release];
        g_settings_file_values = values ? [values copy] : [[NSDictionary alloc] init];
    }
}

static void settings_file_report(void)
{
    if (g_settings_file_error) {
        warn("yabai: settings file '%s': %s\n", g_settings_file, [g_settings_file_error UTF8String]);
        notify("configuration", "config.toml has an error. %s", [g_settings_file_error UTF8String]);
    }

    for (NSString *key in g_settings_file_unknown) {
        warn("yabai: settings file '%s': '%s' is not a setting\n", g_settings_file, [key UTF8String]);
        notify("configuration", "config.toml: '%s' is not a setting", [key UTF8String]);
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-parameter"
static void settings_file_event(ConstFSEventStreamRef stream, void *context, size_t count, void *paths, const FSEventStreamEventFlags *flags, const FSEventStreamEventId *ids)
{
    @autoreleasepool {
        settings_file_sync();
    }
}
#pragma clang diagnostic pop

//
// NOTE: An editor can replace the file, so watch the directory and not the file. The file can be a link
// into a repository. Then a change comes from the directory of the target.
//

static void settings_file_watch(void)
{
    char path[PATH_MAX];
    NSMutableArray *directories = [NSMutableArray array];
    NSString *directory = [[NSString stringWithUTF8String:g_settings_file] stringByDeletingLastPathComponent];
    if (![directory length]) return;

    [directories addObject:directory];
    if (realpath([directory UTF8String], path) && ![directories containsObject:@(path)]) [directories addObject:@(path)];
    if (realpath(g_settings_file, path)) {
        NSString *target = [@(path) stringByDeletingLastPathComponent];
        if (![directories containsObject:target]) [directories addObject:target];
    }

    if ([directories isEqual:g_settings_file_watched]) return;
    [g_settings_file_watched release];
    g_settings_file_watched = [directories copy];

    if (g_settings_file_stream) {
        FSEventStreamStop(g_settings_file_stream);
        FSEventStreamInvalidate(g_settings_file_stream);
        FSEventStreamRelease(g_settings_file_stream);
    }

    g_settings_file_stream = FSEventStreamCreate(NULL, settings_file_event, NULL, (CFArrayRef) directories, kFSEventStreamEventIdSinceNow, 0.2, kFSEventStreamCreateFlagFileEvents);
    if (!g_settings_file_stream) return;

    FSEventStreamSetDispatchQueue(g_settings_file_stream, dispatch_get_main_queue());
    FSEventStreamStart(g_settings_file_stream);
}

//
// NOTE: Applies the changes that the user made to the file since yabai read it.
//

static void settings_file_sync(void)
{
    NSString *old_text = [[g_settings_file_text retain] autorelease];
    NSDictionary *old_values = [[g_settings_file_values retain] autorelease];

    settings_file_watch();
    settings_file_load();
    if (old_text == g_settings_file_text || [old_text isEqual:g_settings_file_text]) return;

    settings_file_report();

    // NOTE: Without a change to a value, the window still needs the new state of the file.
    NSDictionary *changes = settings_file_changes(old_values, g_settings_file_values);
    if ([changes count]) settings_post_object(SETTINGS_ACTION_APPLY_FILE, changes);
    else                 event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

static bool settings_file_write_values(NSDictionary *values)
{
    // NOTE: Read the file again, because the user can have it open in an editor.
    settings_file_sync();

    bool success = false;
    if (g_settings_file[0] && !g_settings_file_error) {
        NSString *text = settings_file_text_with_values(settings_file_exists() ? g_settings_file_text : settings_file_new_text(), values);
        NSString *directory = [[NSString stringWithUTF8String:g_settings_file] stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

        success = text && config_file_write_to(g_settings_file, [text UTF8String]);
        if (success) {
            NSMutableDictionary *new_values = [[g_settings_file_values mutableCopy] autorelease];
            [new_values addEntriesFromDictionary:values];

            [g_settings_file_text release];
            g_settings_file_text = [text copy];
            [g_settings_file_values release];
            g_settings_file_values = [new_values copy];
        }
    }

    if (!success) {
        warn("yabai: could not change settings file '%s'\n", g_settings_file);
        notify("configuration", "could not change file '%s'", g_settings_file);
    }

    settings_file_watch();
    return success;
}

void settings_file_open(void)
{
    if (!settings_file_exists() && !settings_file_write_values(@{})) return;
    app_open_in_editor(g_settings_file);
}

bool settings_file_set(enum setting setting, NSString *value)
{
    return settings_file_write_values(@{ @(setting): value });
}

//
// NOTE: Moves the settings of an older version to the file. The file wins over them. Returns the settings
// that are still only in the preferences, because yabai could not write the file.
//

static NSDictionary *settings_file_import_saved(void)
{
    NSDictionary *saved = saved_dictionary(SAVED_SETTINGS);
    if (![saved count]) return nil;

    NSDictionary *values = settings_file_values_from_saved(saved, g_settings_file_values);
    if ([values count] && (g_settings_file_error || !settings_file_write_values(values))) return values;

    [[NSUserDefaults standardUserDefaults] removeObjectForKey:SAVED_SETTINGS];
    return nil;
}

//
// NOTE: Returns the values to apply at the start.
//

NSDictionary *settings_file_begin(void)
{
    settings_file_find();
    settings_file_load();
    settings_file_report();

    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    [values addEntriesFromDictionary:settings_file_import_saved()];
    [values addEntriesFromDictionary:g_settings_file_values];

    settings_file_watch();
    return values;
}

uint32_t settings_file_movable(NSString *config_text)
{
    return config_text ? settings_file_mask(settings_file_values_in_config_text([config_text UTF8String], NULL)) : 0;
}

bool settings_file_move_from_config_file(void)
{
    NSString *text = config_file_read();
    char *new_text = NULL;
    NSDictionary *values = text ? settings_file_values_in_config_text([text UTF8String], &new_text) : nil;
    if (!values) return false;

    // NOTE: The settings file is first. If the change to the config file fails, the two files have the same values.
    bool success = settings_file_write_values(values) && config_file_remove_commands([text UTF8String], new_text);
    free(new_text);

    if (success) settings_post_object(SETTINGS_ACTION_MOVED, @(settings_file_mask(values)));
    return success;
}
