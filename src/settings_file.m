#define SETTINGS_FILE_NAME "config.toml"

// NOTE: A string in the file can have an escape sequence for each character.
#define SETTINGS_FILE_MAX_VALUE (8 * SETTINGS_MAX_VALUE)

// NOTE: The names of the tables in the file.
#define SETTINGS_FILE_TABLE_SPACE     "space."
#define SETTINGS_FILE_TABLE_APP       "app"
#define SETTINGS_FILE_TABLE_RULE      "rule"
#define SETTINGS_FILE_TABLE_SHORTCUTS "shortcuts"

static char g_settings_file[4096];

//
// NOTE: Functions without files. The tests use them.
//

static NSString *settings_file_new_text(void)
{
    return [NSString stringWithFormat:@"# The settings of Yabai. The settings window changes this file and keeps your comments.\n"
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
// NOTE: The value of an item for a command: "on" and "off" for a boolean, and plain text for the other
// types. The command checks the value later, so a value can have each type. The command does not accept
// an empty value, so the user gets a message about a value that is too long.
//

static NSString *settings_file_item_value(const char *text, struct toml_item *item)
{
    char value[SETTINGS_MAX_VALUE];
    if (!toml_value_text(text, item, value, sizeof(value))) value[0] = '\0';
    if (item->type == TOML_BOOLEAN) snprintf(value, sizeof(value), "%s", string_equals(value, "true") ? "on" : "off");
    return @(value) ?: @"";
}

//
// NOTE: The value of a rule can be a long pattern, so it has no fixed size.
//

static NSString *settings_file_item_long_value(const char *text, struct toml_item *item)
{
    if (item->type == TOML_BOOLEAN) return settings_file_item_value(text, item);

    // NOTE: The plain text is not longer than the text in the file.
    int size = item->value_length + 1;
    char *value = malloc(size);
    NSString *result = value && toml_value_text(text, item, value, size) ? @(value) : nil;
    free(value);
    return result ?: @"";
}

static NSString *settings_file_item_key(const char *text, struct toml_item *item)
{
    return [[[NSString alloc] initWithBytes:text + item->key_offset length:item->key_length encoding:NSUTF8StringEncoding] autorelease] ?: @"";
}

static int settings_file_setting_of(const char *text, struct toml_item *item)
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (toml_key_equals(text, item, settings_command[i])) return i;
    }
    return -1;
}

//
// NOTE: Returns the number of the space of a table with the name "space.<number>", or 0.
//

static int settings_file_space_of(const char *name)
{
    int prefix = strlen(SETTINGS_FILE_TABLE_SPACE);
    if (strncmp(name, SETTINGS_FILE_TABLE_SPACE, prefix) != 0) return 0;

    const char *number = name + prefix;
    if (*number == '0' || !config_file_is_number(number, strlen(number)) || strlen(number) > 4) return 0;
    return atoi(number);
}

//
// NOTE: Returns the document of the text, or nil and an error if the text is not correct TOML. The list
// gets a message for each part that yabai does not use, for example a key that is not a setting.
//

static NSDictionary *settings_file_document_of(const char *text, NSString **error, NSMutableArray *problems)
{
    enum { TABLE_UNKNOWN, TABLE_SPACE, TABLE_APP, TABLE_RULE, TABLE_SHORTCUTS };

    struct toml_document document;
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    NSMutableDictionary *spaces = [NSMutableDictionary dictionary];
    NSMutableDictionary *apps = [NSMutableDictionary dictionary];
    NSMutableArray *rules = [NSMutableArray array];
    NSMutableDictionary *shortcuts = [NSMutableDictionary dictionary];

    if (!toml_parse(text, &document)) {
        if (error) *error = [NSString stringWithFormat:@"Line %d: %s", document.error_line, document.error];
        toml_free(&document);
        return nil;
    }

    // NOTE: An app or a rule is one table. The table of an app has the name of the app in one of its keys.
    int table_count = buf_len(document.tables);
    int kind[table_count + 1];
    NSMutableArray *entries = [NSMutableArray array];

    for (int i = 0; i < table_count; ++i) {
        struct toml_table *table = &document.tables[i];
        char name[64] = {0};
        toml_table_name(text, table, name, sizeof(name));

        kind[i] = TABLE_UNKNOWN;
        if (table->is_array && string_equals(name, SETTINGS_FILE_TABLE_APP))             kind[i] = TABLE_APP;
        else if (table->is_array && string_equals(name, SETTINGS_FILE_TABLE_RULE))       kind[i] = TABLE_RULE;
        else if (!table->is_array && string_equals(name, SETTINGS_FILE_TABLE_SHORTCUTS)) kind[i] = TABLE_SHORTCUTS;
        else if (!table->is_array && settings_file_space_of(name))                       kind[i] = TABLE_SPACE;

        id entry = [NSNull null];
        if (kind[i] == TABLE_APP)   entry = [NSMutableDictionary dictionary];
        if (kind[i] == TABLE_RULE)  entry = [NSMutableArray array];
        if (kind[i] == TABLE_SPACE) entry = @(settings_file_space_of(name));
        [entries addObject:entry];

        if (kind[i] == TABLE_RULE)    [rules addObject:entry];
        if (kind[i] == TABLE_UNKNOWN) [problems addObject:[NSString stringWithFormat:@"Line %d: '%s' is not a table of yabai", table->line, name]];
    }

    for (int i = 0; i < buf_len(document.items); ++i) {
        struct toml_item *item = &document.items[i];
        NSString *key = settings_file_item_key(text, item);
        NSString *value = settings_file_item_value(text, item);
        int setting = settings_file_setting_of(text, item);
        NSString *problem = nil;

        if (item->table == TOML_ROOT) {
            if (setting != -1) settings[@(setting)] = value;
            else               problem = @"is not a setting";
        } else if (kind[item->table] == TABLE_SPACE) {
            NSNumber *space = entries[item->table];
            if (setting != -1 && space_settings_has(setting)) {
                if (!spaces[space]) spaces[space] = [NSMutableDictionary dictionary];
                spaces[space][@(setting)] = value;
            } else {
                problem = @"is not a setting of one space";
            }
        } else if (kind[item->table] == TABLE_APP) {
            NSMutableDictionary *app = entries[item->table];
            if ([key isEqualToString:@"name"] && item->type != TOML_BOOLEAN && [value length]) {
                app[@"name"] = value;
            } else if ([key isEqualToString:@"tile"] && item->type == TOML_BOOLEAN) {
                if ([value isEqualToString:@"off"]) app[APP_RULE_NEVER_TILE] = @YES;
            } else if ([key isEqualToString:@"space"] && item->type == TOML_INTEGER && [value intValue] > 0) {
                app[APP_RULE_SPACE] = @([value intValue]);
            } else {
                problem = @"is not correct for an app";
            }
        } else if (kind[item->table] == TABLE_RULE) {
            [(NSMutableArray *) entries[item->table] addObject:[NSString stringWithFormat:@"%@=%@", key, settings_file_item_long_value(text, item)]];
        } else if (kind[item->table] == TABLE_SHORTCUTS) {
            struct shortcut shortcut;
            bool is_command = false;
            for (int j = 0; j < array_count(shortcut_commands); ++j) {
                if (toml_key_equals(text, item, shortcut_commands[j].name)) is_command = true;
            }

            if (!is_command)                                              problem = @"is not a command with a shortcut";
            else if (!shortcuts_from_text([value UTF8String], &shortcut)) problem = @"does not have a correct shortcut";
            else                                                          shortcuts[key] = value;
        }

        if (problem) [problems addObject:[NSString stringWithFormat:@"Line %d: '%@' %@", item->line, key, problem]];
    }

    for (int i = 0; i < table_count; ++i) {
        if (kind[i] != TABLE_APP) continue;

        NSMutableDictionary *app = entries[i];
        NSString *name = [[app[@"name"] retain] autorelease];
        [app removeObjectForKey:@"name"];

        // NOTE: A change to an app goes to one table, so an app has one table.
        if (name && apps[name]) {
            if (error) *error = [NSString stringWithFormat:@"Line %d: the app '%@' is in the file two times", document.tables[i].line, name];
            toml_free(&document);
            return nil;
        }

        if (name) apps[name] = app;
        else      [problems addObject:[NSString stringWithFormat:@"Line %d: the app has no name", document.tables[i].line]];
    }

    toml_free(&document);
    return @{ SETTINGS_FILE_SETTINGS: settings, SETTINGS_FILE_SPACES: spaces, SETTINGS_FILE_APPS: apps, SETTINGS_FILE_RULES: rules, SETTINGS_FILE_SHORTCUTS: shortcuts };
}

//
// NOTE: Makes one change to the text. The block gets the text and its document and returns the new text.
// Returns false and frees the text if the text or the change is not correct.
//

typedef char *(^settings_file_change)(const char *text, struct toml_document *document);

static bool settings_file_step(char **text, settings_file_change change)
{
    struct toml_document document;
    char *result = (*text && toml_parse(*text, &document)) ? change(*text, &document) : NULL;

    if (*text) toml_free(&document);
    free(*text);
    *text = result;
    return result != NULL;
}

static NSString *settings_file_finish(char *text)
{
    NSString *result = text ? @(text) : nil;
    free(text);
    return result;
}

//
// NOTE: Sets the values of the settings in a table. The table is the root table if it has no name.
//

static bool settings_file_set_values(char **text, const char *table_name, NSDictionary *values)
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
        if (!value) continue;

        char toml[SETTINGS_FILE_MAX_VALUE];
        if (!settings_file_toml_from_value(i, [value UTF8String], toml, sizeof(toml))) {
            free(*text);
            *text = NULL;
            return false;
        }

        const char *value_text = toml;
        bool success = settings_file_step(text, ^char *(const char *current, struct toml_document *document) {
            int table = table_name ? toml_find_table(current, document, table_name, false, 0) : TOML_ROOT;
            return table == TOML_NONE ? NULL : toml_set(current, document, table, settings_command[i], value_text);
        });
        if (!success) return false;
    }

    return true;
}

//
// NOTE: The functions below return the text with a change, or nil if the text has an error.
//

static NSString *settings_file_text_with_values(NSString *text, NSDictionary *values)
{
    char *current = strdup([text UTF8String]);
    settings_file_set_values(&current, NULL, values);
    return settings_file_finish(current);
}

static NSString *settings_file_text_with_space_values(NSString *text, int space, NSDictionary *values)
{
    char name[32];
    snprintf(name, sizeof(name), SETTINGS_FILE_TABLE_SPACE "%d", space);
    const char *table_name = name;

    char *current = strdup([text UTF8String]);
    bool success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        bool has_table = toml_find_table(old, document, table_name, false, 0) != TOML_NONE;
        return has_table || ![values count] ? strdup(old) : toml_append_table(old, table_name, false);
    });

    if (success) settings_file_set_values(&current, name, values);
    return settings_file_finish(current);
}

static NSString *settings_file_text_without_space(NSString *text, int space)
{
    char name[32];
    snprintf(name, sizeof(name), SETTINGS_FILE_TABLE_SPACE "%d", space);
    const char *table_name = name;

    char *current = strdup([text UTF8String]);
    __block bool has_table = true;

    while (has_table) {
        bool success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = toml_find_table(old, document, table_name, false, 0);
            has_table = table != TOML_NONE;
            return has_table ? toml_remove_table(old, document, table) : strdup(old);
        });
        if (!success) break;
    }

    return settings_file_finish(current);
}

//
// NOTE: Returns the table of the app with this name, or TOML_NONE.
//

static int settings_file_app_table(const char *text, struct toml_document *document, const char *app)
{
    for (int table = toml_find_table(text, document, SETTINGS_FILE_TABLE_APP, true, 0); table != TOML_NONE; table = toml_find_table(text, document, SETTINGS_FILE_TABLE_APP, true, table + 1)) {
        struct toml_item *item = toml_find(text, document, table, "name");
        char name[SETTINGS_FILE_MAX_VALUE];
        if (item && item->type != TOML_BOOLEAN && toml_value_text(text, item, name, sizeof(name)) && string_equals(name, app)) return table;
    }
    return TOML_NONE;
}

//
// NOTE: Without an entry, the app goes out of the text.
//

static NSString *settings_file_text_with_app(NSString *text, NSString *app, NSDictionary *entry)
{
    const char *app_name = [app UTF8String];
    char *current = strdup([text UTF8String]);
    __block bool has_table = true;

    while (!entry && has_table) {
        bool success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = settings_file_app_table(old, document, app_name);
            has_table = table != TOML_NONE;
            return has_table ? toml_remove_table(old, document, table) : strdup(old);
        });
        if (!success) break;
    }
    if (!entry) return settings_file_finish(current);

    char quoted[SETTINGS_FILE_MAX_VALUE];
    char space[16];
    if (!toml_quote(app_name, quoted, sizeof(quoted))) {
        free(current);
        return nil;
    }
    const char *quoted_name = quoted;

    bool success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        return settings_file_app_table(old, document, app_name) == TOML_NONE ? toml_append_table(old, SETTINGS_FILE_TABLE_APP, true) : strdup(old);
    });

    // NOTE: A new table is the last table, and it has no name.
    success = success && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        return settings_file_app_table(old, document, app_name) == TOML_NONE ? toml_set(old, document, buf_len(document->tables) - 1, "name", quoted_name) : strdup(old);
    });

    bool never_tile = [entry[APP_RULE_NEVER_TILE] boolValue];
    success = success && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = settings_file_app_table(old, document, app_name);
        if (table == TOML_NONE) return (char *) NULL;
        return never_tile ? toml_set(old, document, table, "tile", "false") : toml_remove_key(old, document, table, "tile");
    });

    int space_number = [entry[APP_RULE_SPACE] intValue];
    snprintf(space, sizeof(space), "%d", space_number);
    const char *space_text = space;
    success = success && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = settings_file_app_table(old, document, app_name);
        if (table == TOML_NONE) return (char *) NULL;
        return space_number > 0 ? toml_set(old, document, table, "space", space_text) : toml_remove_key(old, document, table, "space");
    });

    return settings_file_finish(current);
}

//
// NOTE: The text gets these shortcuts and loses all other shortcuts. A table without a shortcut goes away.
// A line that is not a correct shortcut stays, because the user wrote it and yabai did not use it.
//

static NSString *settings_file_text_with_shortcuts(NSString *text, NSDictionary *texts)
{
    char *current = strdup([text UTF8String]);

    bool success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        bool has_table = toml_find_table(old, document, SETTINGS_FILE_TABLE_SHORTCUTS, false, 0) != TOML_NONE;
        return has_table || ![texts count] ? strdup(old) : toml_append_table(old, SETTINGS_FILE_TABLE_SHORTCUTS, false);
    });

    for (int i = 0; success && i < array_count(shortcut_commands); ++i) {
        const char *name = shortcut_commands[i].name;
        NSString *shortcut = texts[@(name)];

        char quoted[64];
        if (shortcut && !toml_quote([shortcut UTF8String], quoted, sizeof(quoted))) continue;
        const char *quoted_text = shortcut ? quoted : NULL;

        success = settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = toml_find_table(old, document, SETTINGS_FILE_TABLE_SHORTCUTS, false, 0);
            if (table == TOML_NONE) return strdup(old);
            if (quoted_text)        return toml_set(old, document, table, name, quoted_text);

            struct shortcut in_file;
            char value[64];
            struct toml_item *item = toml_find(old, document, table, name);
            bool is_shortcut = item && toml_value_text(old, item, value, sizeof(value)) && shortcuts_from_text(value, &in_file);
            return is_shortcut ? toml_remove_key(old, document, table, name) : strdup(old);
        });
    }

    success = success && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = toml_find_table(old, document, SETTINGS_FILE_TABLE_SHORTCUTS, false, 0);
        bool is_empty = table != TOML_NONE;
        for (int i = 0; i < buf_len(document->items); ++i) {
            if (document->items[i].table == table) is_empty = false;
        }
        return is_empty ? toml_remove_table(old, document, table) : strdup(old);
    });

    return settings_file_finish(current);
}

//
// NOTE: Writes the value of a part of a rule as it is in the file. Returns false if the value is too long.
//

static bool settings_file_toml_from_rule_value(const char *value, char *buffer, int size)
{
    if (string_equals(value, "on"))  return snprintf(buffer, size, "true") < size;
    if (string_equals(value, "off")) return snprintf(buffer, size, "false") < size;

    // NOTE: A number with a zero at its start is not an integer in TOML.
    int length = strlen(value);
    bool is_integer = length > 0 && length < 10 && config_file_is_number(value, length) && (value[0] != '0' || length == 1);
    if (is_integer) return snprintf(buffer, size, "%s", value) < size;

    return toml_quote(value, buffer, size);
}

//
// NOTE: Adds rules at the end of the text. A rule is a list of "<key>=<value>" texts.
//

static NSString *settings_file_text_with_rules(NSString *text, NSArray *rules)
{
    char *current = strdup([text UTF8String]);
    bool success = true;

    for (NSArray *rule in rules) {
        success = success && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
            (void) document;
            return toml_append_table(old, SETTINGS_FILE_TABLE_RULE, true);
        });

        for (NSString *part in rule) {
            NSUInteger equals = [part rangeOfString:@"="].location;
            if (!success || equals == NSNotFound) break;

            const char *key = [[part substringToIndex:equals] UTF8String];
            const char *value = [[part substringFromIndex:equals + 1] UTF8String];

            int size = 6 * strlen(value) + 8;
            char *toml = malloc(size);
            success = toml && settings_file_toml_from_rule_value(value, toml, size) && settings_file_step(&current, ^char *(const char *old, struct toml_document *document) {
                return toml_set(old, document, buf_len(document->tables) - 1, key, toml);
            });
            free(toml);
        }
    }

    if (!success) {
        free(current);
        current = NULL;
    }
    return settings_file_finish(current);
}

//
// NOTE: Older versions kept the choices of the user in the preferences. The functions below return the
// part that the file does not have. The file wins, because the user can write it before the first start.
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

static NSNumber *settings_file_space_number(NSArray *spaces, NSString *uuid)
{
    return [uuid isKindOfClass:[NSString class]] ? space_list_find(spaces, uuid)[@"index"] : nil;
}

//
// NOTE: The preferences have the identifier of a space, and the file has its number. A space that is not
// connected has no number, so its settings stay in the preferences until a later start.
//

static NSDictionary *settings_file_spaces_from_saved(NSDictionary *saved, NSArray *spaces, NSDictionary *except, NSDictionary **left)
{
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSMutableDictionary *rest = [NSMutableDictionary dictionary];

    for (NSString *uuid in saved) {
        NSNumber *space = settings_file_space_number(spaces, uuid);
        NSDictionary *entry = saved[uuid];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;

        if (!space) {
            rest[uuid] = entry;
            continue;
        }

        NSMutableDictionary *values = [NSMutableDictionary dictionary];
        for (int i = 0; i < SETTING_COUNT; ++i) {
            NSString *value = entry[@(settings_command[i])];
            if ([value isKindOfClass:[NSString class]] && space_settings_has(i) && !except[space][@(i)]) values[@(i)] = value;
        }
        if ([values count]) result[space] = values;
    }

    if (left) *left = rest;
    return result;
}

//
// NOTE: An app with a space that is not connected goes to the file without the space. The space stays in
// the preferences until a later start. An app that is in the file gets only what its table does not have.
//

static NSDictionary *settings_file_apps_from_saved(NSDictionary *saved, NSArray *spaces, NSDictionary *except, NSDictionary **left)
{
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSMutableDictionary *rest = [NSMutableDictionary dictionary];

    for (NSString *app in saved) {
        NSDictionary *entry = saved[app];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;

        NSDictionary *in_file = except[app];
        NSMutableDictionary *new_entry = [NSMutableDictionary dictionaryWithDictionary:in_file];
        if ([entry[APP_RULE_NEVER_TILE] boolValue]) new_entry[APP_RULE_NEVER_TILE] = @YES;

        NSString *uuid = entry[APP_RULE_SPACE];
        NSNumber *space = settings_file_space_number(spaces, uuid);
        if (space && !new_entry[APP_RULE_SPACE]) new_entry[APP_RULE_SPACE] = space;
        if (uuid && !space)                      rest[app] = @{ APP_RULE_SPACE: uuid };

        if (![new_entry isEqual:in_file]) result[app] = new_entry;
    }

    if (left) *left = rest;
    return result;
}

static NSDictionary *settings_file_shortcuts_from_saved(NSDictionary *saved, NSDictionary *except)
{
    NSMutableDictionary *result = [NSMutableDictionary dictionaryWithDictionary:shortcuts_texts(saved)];
    [result removeObjectsForKeys:[except allKeys]];
    return result;
}

//
// NOTE: Returns the document with more settings, spaces, apps and shortcuts. They win over the document.
//

static NSDictionary *settings_file_document_with(NSDictionary *document, NSDictionary *values, NSDictionary *spaces, NSDictionary *apps, NSDictionary *shortcuts)
{
    NSMutableDictionary *new_values = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_FILE_SETTINGS]];
    NSMutableDictionary *new_spaces = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_FILE_SPACES]];
    NSMutableDictionary *new_apps = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_FILE_APPS]];
    NSMutableDictionary *new_shortcuts = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_FILE_SHORTCUTS]];

    [new_values addEntriesFromDictionary:values];
    [new_apps addEntriesFromDictionary:apps];
    [new_shortcuts addEntriesFromDictionary:shortcuts];
    for (NSNumber *space in spaces) {
        NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:new_spaces[space]];
        [entry addEntriesFromDictionary:spaces[space]];
        new_spaces[space] = entry;
    }

    return @{ SETTINGS_FILE_SETTINGS: new_values, SETTINGS_FILE_SPACES: new_spaces, SETTINGS_FILE_APPS: new_apps,
              SETTINGS_FILE_RULES: document[SETTINGS_FILE_RULES] ?: @[], SETTINGS_FILE_SHORTCUTS: new_shortcuts };
}

//
// NOTE: Returns the text with more settings, spaces and apps. The shortcuts are all shortcuts of the text,
// or nil to keep them.
//

static NSString *settings_file_text_with_parts(NSString *text, NSDictionary *values, NSDictionary *spaces, NSDictionary *apps, NSDictionary *shortcuts)
{
    text = settings_file_text_with_values(text, values);
    for (NSNumber *space in [[spaces allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        if (text) text = settings_file_text_with_space_values(text, [space intValue], spaces[space]);
    }
    for (NSString *app in [[apps allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        if (text) text = settings_file_text_with_app(text, app, apps[app]);
    }
    if (text && shortcuts) text = settings_file_text_with_shortcuts(text, shortcuts);
    return text;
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
// NOTE: Returns the parts of a document that changed. The spaces, the apps, the rules and the shortcuts
// are complete, because their owner keeps them.
//

static NSDictionary *settings_file_document_changes(NSDictionary *old_document, NSDictionary *new_document)
{
    NSMutableDictionary *changes = [NSMutableDictionary dictionary];

    NSDictionary *values = settings_file_changes(old_document[SETTINGS_FILE_SETTINGS], new_document[SETTINGS_FILE_SETTINGS]);
    if ([values count]) changes[SETTINGS_FILE_SETTINGS] = values;

    NSDictionary *old_spaces = old_document[SETTINGS_FILE_SPACES] ?: @{};
    NSDictionary *new_spaces = new_document[SETTINGS_FILE_SPACES] ?: @{};
    if (![old_spaces isEqual:new_spaces]) {
        NSMutableDictionary *space_changes = [NSMutableDictionary dictionary];
        for (NSNumber *space in new_spaces) {
            NSDictionary *space_values = settings_file_changes(old_spaces[space], new_spaces[space]);
            if ([space_values count]) space_changes[space] = space_values;
        }
        changes[SETTINGS_FILE_SPACES] = new_spaces;
        changes[SETTINGS_FILE_SPACE_CHANGES] = space_changes;
    }

    for (NSString *part in @[SETTINGS_FILE_APPS, SETTINGS_FILE_RULES, SETTINGS_FILE_SHORTCUTS]) {
        id old_part = old_document[part];
        id new_part = new_document[part];
        if (new_part && ![new_part isEqual:old_part] && ([new_part count] || [old_part count])) changes[part] = new_part;
    }

    return changes;
}

//
// NOTE: Returns the values of the commands that can move from the config file to the settings file, or nil
// if there are none. The space is the number of a space, or NULL for the commands for all spaces. Free the
// new text of the config file.
//

static NSDictionary *settings_file_values_in_config_text(const char *text, const char *space, char **new_text)
{
    const char *options[SETTING_COUNT];
    int offsets[SETTING_COUNT];
    int lengths[SETTING_COUNT];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    // NOTE: A space has only some of the settings. An empty name is not equal to a word of the config file.
    for (int i = 0; i < SETTING_COUNT; ++i) options[i] = !space || space_settings_has(i) ? settings_command[i] : "";

    char *result = config_file_text_without_simple_commands(text, space, options, SETTING_COUNT, offsets, lengths);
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
        NSDictionary *values = settings_file_values_in_config_text(current ?: text, [number UTF8String], &next);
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

    NSDictionary *values = settings_file_values_in_config_text(new_text, NULL, &without_settings);
    if (without_settings) new_text = without_settings;
    NSDictionary *spaces = settings_file_space_values_in_config_text(new_text, &without_spaces);
    if (without_spaces) new_text = without_spaces;
    NSArray *rules = config_file_plain_rules(new_text, &without_rules);
    if (without_rules) new_text = without_rules;

    NSDictionary *result = nil;
    if (without_settings || without_spaces || without_rules) {
        result = @{ SETTINGS_FILE_SETTINGS: values ?: @{}, SETTINGS_FILE_SPACES: spaces, SETTINGS_FILE_RULES: rules ?: @[], SETTINGS_FILE_NEW_CONFIG_TEXT: @(new_text) };
    }

    free(without_settings);
    free(without_spaces);
    free(without_rules);
    return result;
}

struct settings_file_movable settings_file_count_movable(NSString *config_text)
{
    NSDictionary *movable = settings_file_find_movable(config_text);
    NSDictionary *spaces = movable[SETTINGS_FILE_SPACES];

    struct settings_file_movable result = { .settings = [movable[SETTINGS_FILE_SETTINGS] count], .rules = [movable[SETTINGS_FILE_RULES] count] };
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

bool settings_file_space_has_values(int space)
{
    return [g_settings_file_document[SETTINGS_FILE_SPACES][@(space)] count] > 0;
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
        g_settings_file_document = [(document ?: settings_file_document_of("", NULL, nil)) copy];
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
    NSDictionary *document = settings_file_document_of("", NULL, nil);

    if (settings_file_exists()) {
        text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_settings_file] encoding:NSUTF8StringEncoding error:nil];
        document = text ? settings_file_document_of([text UTF8String], &error, problems) : nil;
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

    NSMutableDictionary *changes = [[settings_file_document_changes(old_document, g_settings_file_document) mutableCopy] autorelease];
    if (changes[SETTINGS_FILE_SHORTCUTS]) shortcuts_load(changes[SETTINGS_FILE_SHORTCUTS]);
    [changes removeObjectForKey:SETTINGS_FILE_SHORTCUTS];

    // NOTE: Without a change for the event loop thread, the window still needs the new state of the file.
    if ([changes count]) settings_post_object(SETTINGS_ACTION_APPLY_FILE, changes);
    else                 event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

//
// NOTE: Writes the text with a change. The block gets the text of the file, or the text of a new file. It
// returns nil if it cannot make the change.
//

// NOTE: True if the last write found a change of the user in the file.
static bool g_settings_file_write_found_change;

static bool settings_file_write(NSString *(^change)(NSString *text))
{
    // NOTE: Read the file again, because the user can have it open in an editor.
    NSString *text_before = [[g_settings_file_text retain] autorelease];
    settings_file_sync();
    g_settings_file_write_found_change = text_before != g_settings_file_text && ![text_before isEqual:g_settings_file_text];

    bool success = false;
    if (g_settings_file[0] && !g_settings_file_error) {
        NSString *old_text = settings_file_exists() ? g_settings_file_text : nil;
        NSString *text = change(old_text ?: settings_file_new_text());
        NSDictionary *document = text ? settings_file_document_of([text UTF8String], NULL, nil) : nil;

        if (document && [text isEqual:old_text]) {
            success = true;
        } else if (document) {
            NSString *directory = [[NSString stringWithUTF8String:g_settings_file] stringByDeletingLastPathComponent];
            [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

            success = config_file_write_to(g_settings_file, [text UTF8String]);
            if (success) settings_file_keep(text, document);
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
    if (!settings_file_exists() && !settings_file_write(^(NSString *text) { return text; })) return;
    app_open_in_editor(g_settings_file);
}

void settings_file_refresh(void)
{
    settings_file_sync();
}

bool settings_file_set(enum setting setting, NSString *value)
{
    return settings_file_write(^(NSString *text) { return settings_file_text_with_values(text, @{ @(setting): value }); });
}

bool settings_file_set_space(int space, enum setting setting, NSString *value)
{
    return settings_file_write(^(NSString *text) { return settings_file_text_with_space_values(text, space, @{ @(setting): value }); });
}

bool settings_file_reset_space(int space)
{
    return settings_file_write(^(NSString *text) { return settings_file_text_without_space(text, space); });
}

//
// NOTE: The event loop thread changed the rule of the app before this. If the user changed the file at the
// same time, the event loop thread got the apps of the file without this change. Give it the apps again.
//

bool settings_file_set_app(NSString *app, NSDictionary *entry)
{
    bool success = settings_file_write(^(NSString *text) { return settings_file_text_with_app(text, app, entry); });
    if (success && g_settings_file_write_found_change) settings_post_object(SETTINGS_ACTION_APPLY_FILE, @{ SETTINGS_FILE_APPS: g_settings_file_document[SETTINGS_FILE_APPS] });
    return success;
}

bool settings_file_set_shortcuts(NSDictionary *texts)
{
    return settings_file_write(^(NSString *text) { return settings_file_text_with_shortcuts(text, texts); });
}

//
// NOTE: Moves the choices of an older version from the preferences to the file. Returns the document to
// apply at the start. It has the choices also if yabai cannot write the file. Then they stay in the
// preferences until a later start.
//

static NSDictionary *settings_file_import_saved(void)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *saved_spaces = saved_dictionary(SAVED_SPACES);
    NSDictionary *saved_apps = saved_dictionary(SAVED_APPS);
    NSDictionary *document = g_settings_file_document;

    bool has_saved = [saved_dictionary(SAVED_SETTINGS) count] || [saved_spaces count] || [saved_apps count] || [saved_dictionary(SAVED_SHORTCUTS) count];
    if (!has_saved) return document;

    NSArray *connected = [saved_spaces count] || [saved_apps count] ? space_list() : @[];
    NSDictionary *left_spaces = nil;
    NSDictionary *left_apps = nil;

    NSDictionary *values = settings_file_values_from_saved(saved_dictionary(SAVED_SETTINGS), document[SETTINGS_FILE_SETTINGS]);
    NSDictionary *spaces = settings_file_spaces_from_saved(saved_spaces, connected, document[SETTINGS_FILE_SPACES], &left_spaces);
    NSDictionary *apps = settings_file_apps_from_saved(saved_apps, connected, document[SETTINGS_FILE_APPS], &left_apps);
    NSDictionary *shortcuts = settings_file_shortcuts_from_saved(saved_dictionary(SAVED_SHORTCUTS), document[SETTINGS_FILE_SHORTCUTS]);

    NSDictionary *result = settings_file_document_with(document, values, spaces, apps, shortcuts);
    if (g_settings_file_error) return result;

    // NOTE: Do not make a file if the preferences have nothing for it.
    NSDictionary *all_shortcuts = [shortcuts count] ? result[SETTINGS_FILE_SHORTCUTS] : nil;
    bool has_parts = [values count] || [spaces count] || [apps count] || [shortcuts count];
    bool success = !has_parts || settings_file_write(^(NSString *text) { return settings_file_text_with_parts(text, values, spaces, apps, all_shortcuts); });
    if (!success) return result;

    [defaults removeObjectForKey:SAVED_SETTINGS];
    [defaults removeObjectForKey:SAVED_SHORTCUTS];
    if ([left_spaces count]) [defaults setObject:left_spaces forKey:SAVED_SPACES];
    else                     [defaults removeObjectForKey:SAVED_SPACES];
    if ([left_apps count])   [defaults setObject:left_apps forKey:SAVED_APPS];
    else                     [defaults removeObjectForKey:SAVED_APPS];

    return g_settings_file_document;
}

NSDictionary *settings_file_begin(void)
{
    settings_file_find();
    settings_file_load();
    settings_file_report();

    NSDictionary *document = settings_file_import_saved();
    shortcuts_load(document[SETTINGS_FILE_SHORTCUTS]);

    settings_file_watch();
    return document;
}

bool settings_file_move_from_config_file(void)
{
    NSString *text = config_file_read();
    NSDictionary *movable = settings_file_find_movable(text);
    if (!movable) return false;

    NSDictionary *values = movable[SETTINGS_FILE_SETTINGS];
    NSDictionary *spaces = movable[SETTINGS_FILE_SPACES];
    NSArray *rules = movable[SETTINGS_FILE_RULES];

    // NOTE: The settings file is first. If the change to the config file fails, the two files have the same content.
    bool success = settings_file_write(^(NSString *old) {
        NSString *result = settings_file_text_with_values(old, values);
        for (NSNumber *space in [[spaces allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            if (result) result = settings_file_text_with_space_values(result, [space intValue], spaces[space]);
        }
        return result ? settings_file_text_with_rules(result, rules) : nil;
    });
    success = success && config_file_remove_commands([text UTF8String], [movable[SETTINGS_FILE_NEW_CONFIG_TEXT] UTF8String]);
    if (!success) return false;

    NSMutableDictionary *moved = [NSMutableDictionary dictionaryWithObject:values forKey:SETTINGS_FILE_SETTINGS];
    if ([rules count]) {
        NSMutableArray *labels = [NSMutableArray array];
        for (NSArray *rule in rules) {
            for (NSString *part in rule) {
                if ([part hasPrefix:@"label="]) [labels addObject:[part substringFromIndex:6]];
            }
        }

        moved[@"labels"] = labels;
        moved[SETTINGS_FILE_RULES] = g_settings_file_document[SETTINGS_FILE_RULES];
    }

    if ([spaces count]) {
        moved[SETTINGS_FILE_SPACE_CHANGES] = spaces;
        moved[SETTINGS_FILE_SPACES] = g_settings_file_document[SETTINGS_FILE_SPACES] ?: @{};
    }

    settings_post_object(SETTINGS_ACTION_MOVED, moved);
    return true;
}
