#define SETTINGS_FILE_NAME "config.toml"

static char g_settings_file[4096];

//
// NOTE: Functions without files. The tests use them.
//

//
// NOTE: Returns the values of the commands that can move from the config file to the settings file, or nil
// if there are none. The space is the number of a space, or NULL for the commands for all spaces. Only a
// command that sets one of the wanted settings moves. Free the new text of the config file.
//

#define SETTINGS_FILE_ALL_SETTINGS UINT32_MAX

static NSDictionary *settings_file_values_in_config_text(const char *text, const char *space, uint32_t wanted, char **new_text)
{
    const char *options[SETTING_COUNT];
    bool is_wanted[SETTING_COUNT];
    int offsets[SETTING_COUNT];
    int lengths[SETTING_COUNT];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    // NOTE: A space has only some of the settings. An empty name is not equal to a word of the config file.
    for (int i = 0; i < SETTING_COUNT; ++i) {
        options[i] = !space || space_settings_has(i) ? settings_command[i] : "";
        is_wanted[i] = wanted & (1u << i);
    }

    char *result = config_file_text_without_simple_commands(text, space, options, is_wanted, SETTING_COUNT, offsets, lengths);
    if (!result) return nil;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (lengths[i]) values[@(i)] = [[[NSString alloc] initWithBytes:text + offsets[i] length:lengths[i] encoding:NSUTF8StringEncoding] autorelease];
    }

    if (new_text) *new_text = result;
    else          free(result);
    return values;
}

//
// NOTE: Returns the values of the commands for one space that can move, as { number of the space: values }.
// The new text is NULL if there are none. Free the new text of the config file.
//

static NSDictionary *settings_file_space_values_in_config_text(const char *text, char **new_text)
{
    NSMutableDictionary *spaces = [NSMutableDictionary dictionary];
    char *current = NULL;

    for (NSString *number in config_file_space_numbers(text)) {
        char *next = NULL;
        NSDictionary *values = settings_file_values_in_config_text(current ?: text, [number UTF8String], SETTINGS_FILE_ALL_SETTINGS, &next);
        if (!values) continue;

        spaces[@([number intValue])] = values;
        free(current);
        current = next;
    }

    if (new_text) *new_text = current;
    else          free(current);
    return spaces;
}

//
// NOTE: Finds all that can move from the config file to the settings file, or nil if there is nothing. The
// result has the values for all spaces, the values for each space, the rules and the new text of the config
// file. The offer and the move use the same result.
//

#define SETTINGS_FILE_NEW_CONFIG_TEXT @"new_config_text"

static NSDictionary *settings_file_find_movable(NSString *config_text)
{
    if (!config_text) return nil;

    char *without_settings = NULL;
    char *without_spaces = NULL;
    char *without_rules = NULL;
    const char *new_text = [config_text UTF8String];

    NSDictionary *values = settings_file_values_in_config_text(new_text, NULL, SETTINGS_FILE_ALL_SETTINGS, &without_settings);
    if (without_settings) new_text = without_settings;
    NSDictionary *spaces = settings_file_space_values_in_config_text(new_text, &without_spaces);
    if (without_spaces) new_text = without_spaces;
    NSArray *rules = config_file_plain_rules(new_text, &without_rules);
    if (without_rules) new_text = without_rules;

    NSDictionary *result = nil;
    if (without_settings || without_spaces || without_rules) {
        result = @{ SETTINGS_DOCUMENT_SETTINGS: values ?: @{}, SETTINGS_DOCUMENT_SPACES: spaces, SETTINGS_DOCUMENT_RULES: rules ?: @[], SETTINGS_FILE_NEW_CONFIG_TEXT: @(new_text) };
    }

    free(without_settings);
    free(without_spaces);
    free(without_rules);
    return result;
}

//
// NOTE: The space is the number of a space, or 0 for all spaces.
//

static const char *settings_file_space_number(int space)
{
    return space ? [[NSString stringWithFormat:@"%d", space] UTF8String] : NULL;
}

uint32_t settings_file_movable_settings(NSString *config_text, int space)
{
    if (!config_text) return 0;
    return settings_mask(settings_file_values_in_config_text([config_text UTF8String], settings_file_space_number(space), SETTINGS_FILE_ALL_SETTINGS, NULL));
}

struct settings_file_movable settings_file_count_movable(NSString *config_text)
{
    NSDictionary *movable = settings_file_find_movable(config_text);
    NSDictionary *spaces = movable[SETTINGS_DOCUMENT_SPACES];

    struct settings_file_movable result = { .settings = [movable[SETTINGS_DOCUMENT_SETTINGS] count], .rules = [movable[SETTINGS_DOCUMENT_RULES] count] };
    for (NSNumber *space in spaces) result.settings += [spaces[space] count];
    return result;
}

//
// NOTE: Functions for the file.
//

// NOTE: The text that yabai read or wrote last. It is nil if yabai cannot read the file, and empty if there is no file.
static NSString *g_settings_file_text;

// NOTE: The document of the file that yabai applied last.
static NSDictionary *g_settings_file_document;

static NSString *g_settings_file_error;
static NSArray *g_settings_file_problems;
static NSArray *g_settings_file_watched;
static FSEventStreamRef g_settings_file_stream;

static void settings_file_sync(void);
static void settings_file_sync_now(void);

//
// NOTE: The same directories as for the config file, but not the home directory. A new file goes to the first
// place.
//

static void settings_file_find(void)
{
    const char *xdg_home = getenv("XDG_CONFIG_HOME");
    const char *home = getenv("HOME");

    if (user_file_new_path(xdg_home, NULL, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file)) && file_exists(g_settings_file)) return;
    if (user_file_new_path(NULL, home, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file)) && file_exists(g_settings_file)) return;
    if (!user_file_new_path(xdg_home, home, SETTINGS_FILE_NAME, g_settings_file, sizeof(g_settings_file))) g_settings_file[0] = '\0';
}

bool settings_file_exists(void)
{
    return g_settings_file[0] && file_exists(g_settings_file);
}

NSString *settings_file_display_path(void)
{
    return user_file_display_path(g_settings_file);
}

NSString *settings_file_error(void)
{
    return g_settings_file_error;
}

bool settings_file_space_has_values(int space)
{
    return [g_settings_file_document[SETTINGS_DOCUMENT_SPACES][@(space)] count] > 0;
}

//
// NOTE: Without a document, the last document stays.
//

static void settings_file_keep(NSString *text, NSDictionary *document)
{
    [g_settings_file_text release];
    g_settings_file_text = [text copy];

    if (document || !g_settings_file_document) {
        [g_settings_file_document release];
        g_settings_file_document = [(document ?: settings_document_of("", NULL, nil)) copy];
    }
}

//
// NOTE: Reads the file. If the file has an error, the document stays the same.
//

static void settings_file_load(void)
{
    NSString *text = @"";
    NSString *error = nil;
    NSMutableArray *problems = [NSMutableArray array];
    NSDictionary *document = settings_document_of("", NULL, nil);

    if (settings_file_exists()) {
        text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_settings_file] encoding:NSUTF8StringEncoding error:nil];
        document = text ? settings_document_of([text UTF8String], &error, problems) : nil;
        if (!text) error = @"The file is not UTF-8 text";
    }

    [g_settings_file_error release];
    g_settings_file_error = [error copy];
    [g_settings_file_problems release];
    g_settings_file_problems = [problems copy];
    settings_file_keep(text, document);
}

static void settings_file_report(void)
{
    if (g_settings_file_error) {
        warn("yabai: settings file '%s': %s\n", g_settings_file, [g_settings_file_error UTF8String]);
        notify("configuration", "config.toml has an error. %s", [g_settings_file_error UTF8String]);
    }

    for (NSString *problem in g_settings_file_problems) {
        warn("yabai: settings file '%s': %s\n", g_settings_file, [problem UTF8String]);
        notify("configuration", "config.toml: %s", [problem UTF8String]);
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
// NOTE: An editor can make the file empty before it writes the new text. An empty file removes the spaces,
// the apps, the rules and the shortcuts, so yabai reads an empty file only after this time.
//

#define SETTINGS_FILE_EMPTY_SECONDS 0.5

static bool g_settings_file_waits_for_text;

static bool settings_file_is_empty(void)
{
    struct stat info;
    return stat(g_settings_file, &info) == 0 && info.st_size == 0;
}

static bool settings_file_waits_for_text(void)
{
    if (g_settings_file_waits_for_text) return true;
    if (![g_settings_file_text length] || !settings_file_is_empty()) return false;

    g_settings_file_waits_for_text = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t) (SETTINGS_FILE_EMPTY_SECONDS * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @autoreleasepool {
            g_settings_file_waits_for_text = false;
            settings_file_sync_now();
        }
    });
    return true;
}

//
// NOTE: Applies the changes that the user made to the file since yabai read it. The shortcuts belong to
// the main thread, and all other parts to the event loop thread.
//

static void settings_file_sync(void)
{
    if (!settings_file_waits_for_text()) settings_file_sync_now();
}

static void settings_file_sync_now(void)
{
    NSString *old_text = [[g_settings_file_text retain] autorelease];
    NSDictionary *old_document = [[g_settings_file_document retain] autorelease];

    settings_file_watch();
    settings_file_load();
    if (old_text == g_settings_file_text || [old_text isEqual:g_settings_file_text]) return;

    settings_file_report();

    NSMutableDictionary *changes = [[settings_document_changes(old_document, g_settings_file_document) mutableCopy] autorelease];
    if (changes[SETTINGS_DOCUMENT_SHORTCUTS]) shortcuts_load(changes[SETTINGS_DOCUMENT_SHORTCUTS]);
    [changes removeObjectForKey:SETTINGS_DOCUMENT_SHORTCUTS];

    // NOTE: Without a change for the event loop thread, the window still needs the new state of the file.
    if ([changes count]) settings_post_object(SETTINGS_ACTION_APPLY_FILE, changes);
    else                 event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

//
// NOTE: Writes the text with a change. The block gets the text of the file, or the text of a new file. It
// returns nil if it cannot make the change.
//

static bool settings_file_write(NSString *(^change)(NSString *text))
{
    // NOTE: Read the file again, because the user can have it open in an editor.
    settings_file_sync();

    bool success = false;
    if (g_settings_file[0] && !g_settings_file_error) {
        NSString *old_text = settings_file_exists() ? g_settings_file_text : nil;
        NSString *text = change(old_text ?: settings_document_new_text());
        NSDictionary *document = text ? settings_document_of([text UTF8String], NULL, nil) : nil;

        if (document && [text isEqual:old_text]) {
            success = true;
        } else if (document) {
            success = user_file_write(g_settings_file, [text UTF8String]);
            if (success) settings_file_keep(text, document);
        }
    }

    if (!success) {
        warn("yabai: could not change settings file '%s'\n", g_settings_file);
        notify("configuration", "could not change file '%s'", g_settings_file);

        // NOTE: The window shows a value that yabai does not have.
        event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
    }

    settings_file_watch();
    return success;
}

void settings_file_open(void)
{
    if (!settings_file_exists() && !settings_file_write(^(NSString *text) { return text; })) return;
    app_open_in_editor(g_settings_file);
}

void settings_file_refresh(void)
{
    settings_file_sync();
}

//
// NOTE: The config file sets its values at each start, so a value from the window does not stay while the
// config file has a command for the setting. If the settings file can have that command, the command moves
// now, with its other options. The space is the number of a space, or 0 for all spaces.
//

static bool settings_file_set_and_move(int space, NSDictionary *values)
{
    NSString *config_text = [values count] && !g_settings_file_error ? config_file_read() : nil;
    char *new_config_text = NULL;
    NSDictionary *moved = config_text ? settings_file_values_in_config_text([config_text UTF8String], settings_file_space_number(space), settings_mask(values), &new_config_text) : nil;

    NSMutableDictionary *all_values = [NSMutableDictionary dictionaryWithDictionary:moved ?: @{}];
    [all_values addEntriesFromDictionary:values];

    // NOTE: The settings file is first. If the change to the config file fails, the config file still wins at the next start.
    bool success = settings_file_write(^(NSString *text) {
        return space ? settings_document_text_with_space_values(text, space, all_values) : settings_document_text_with_values(text, all_values);
    });

    if (success && moved) {
        if (!config_file_remove_commands([config_text UTF8String], new_config_text)) {
            event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
        } else if (space) {
            settings_post_object(SETTINGS_ACTION_MOVED, @{ SETTINGS_DOCUMENT_SETTINGS: @{}, SETTINGS_DOCUMENT_SPACE_CHANGES: @{ @(space): all_values }, SETTINGS_DOCUMENT_SPACES: g_settings_file_document[SETTINGS_DOCUMENT_SPACES] ?: @{} });
        } else {
            settings_post_object(SETTINGS_ACTION_MOVED, @{ SETTINGS_DOCUMENT_SETTINGS: all_values });
        }
    }

    free(new_config_text);
    return success;
}

bool settings_file_set(NSDictionary *values)
{
    return settings_file_set_and_move(0, values);
}

bool settings_file_set_space(int space, NSDictionary *values)
{
    return settings_file_set_and_move(space, values);
}

bool settings_file_reset_space(int space)
{
    return settings_file_write(^(NSString *text) { return settings_document_text_without_space(text, space); });
}

void settings_file_set_app(NSString *app, NSDictionary *entry)
{
    bool success = settings_file_write(^(NSString *text) { return settings_document_text_with_app(text, app, entry); });
    if (success) settings_post_object(SETTINGS_ACTION_APPLY_FILE, @{ SETTINGS_DOCUMENT_APPS: g_settings_file_document[SETTINGS_DOCUMENT_APPS] });
}

bool settings_file_set_shortcuts(NSDictionary *texts)
{
    return settings_file_write(^(NSString *text) { return settings_document_text_with_shortcuts(text, texts); });
}

//
// NOTE: Moves the choices of an older version from the preferences to the file. Returns the document to
// apply at the start. It has the choices also if yabai cannot write the file. Then they stay in the
// preferences until a later start.
//

static NSDictionary *settings_file_import_saved(void)
{
    NSDictionary *left = nil;
    NSDictionary *parts = saved_parts(g_settings_file_document, &left);
    if (!parts) return g_settings_file_document;

    NSDictionary *result = settings_document_with(g_settings_file_document, parts);
    if (g_settings_file_error) return result;

    // NOTE: Do not make a file if the preferences have nothing for it.
    bool has_parts = false;
    for (NSString *part in parts) has_parts |= [parts[part] count] > 0;

    if (has_parts) {
        // NOTE: The text gets all shortcuts, and not only the new ones.
        NSMutableDictionary *text_parts = [[parts mutableCopy] autorelease];
        text_parts[SETTINGS_DOCUMENT_SHORTCUTS] = [parts[SETTINGS_DOCUMENT_SHORTCUTS] count] ? result[SETTINGS_DOCUMENT_SHORTCUTS] : nil;
        if (!settings_file_write(^(NSString *text) { return settings_document_text_with_parts(text, text_parts); })) return result;
    }

    saved_keep(left);
    return g_settings_file_document;
}

NSDictionary *settings_file_begin(void)
{
    settings_file_find();
    settings_file_load();
    settings_file_report();

    NSDictionary *document = settings_file_import_saved();
    shortcuts_load(document[SETTINGS_DOCUMENT_SHORTCUTS]);

    settings_file_watch();
    return document;
}

bool settings_file_move_from_config_file(void)
{
    NSString *text = config_file_read();
    NSDictionary *movable = settings_file_find_movable(text);
    if (!movable) return false;

    NSDictionary *values = movable[SETTINGS_DOCUMENT_SETTINGS];
    NSDictionary *spaces = movable[SETTINGS_DOCUMENT_SPACES];
    NSArray *rules = movable[SETTINGS_DOCUMENT_RULES];

    // NOTE: The settings file is first. If the change to the config file fails, the two files have the same content.
    bool success = settings_file_write(^(NSString *old) {
        NSString *result = settings_document_text_with_values(old, values);
        for (NSNumber *space in [[spaces allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            if (result) result = settings_document_text_with_space_values(result, [space intValue], spaces[space]);
        }
        return result ? settings_document_text_with_rules(result, rules) : nil;
    });
    success = success && config_file_remove_commands([text UTF8String], [movable[SETTINGS_FILE_NEW_CONFIG_TEXT] UTF8String]);
    if (!success) return false;

    NSMutableDictionary *moved = [NSMutableDictionary dictionaryWithObject:values forKey:SETTINGS_DOCUMENT_SETTINGS];
    if ([rules count]) {
        NSMutableArray *labels = [NSMutableArray array];
        for (NSArray *rule in rules) {
            NSString *label = file_rules_user_label(rule);
            if (label) [labels addObject:label];
        }

        moved[@"labels"] = labels;
        moved[SETTINGS_DOCUMENT_RULES] = g_settings_file_document[SETTINGS_DOCUMENT_RULES];
    }

    if ([spaces count]) {
        moved[SETTINGS_DOCUMENT_SPACE_CHANGES] = spaces;
        moved[SETTINGS_DOCUMENT_SPACES] = g_settings_file_document[SETTINGS_DOCUMENT_SPACES] ?: @{};
    }

    settings_post_object(SETTINGS_ACTION_MOVED, moved);
    return true;
}
