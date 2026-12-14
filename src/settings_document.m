// NOTE: A string in the file can have an escape sequence for each character.
#define SETTINGS_DOCUMENT_MAX_VALUE (8 * SETTINGS_MAX_VALUE)

// NOTE: The names of the tables in the file.
#define SETTINGS_DOCUMENT_TABLE_SPACE     "space."
#define SETTINGS_DOCUMENT_TABLE_APP       "app"
#define SETTINGS_DOCUMENT_TABLE_RULE      "rule"
#define SETTINGS_DOCUMENT_TABLE_SHORTCUTS "shortcuts"

NSString *settings_document_new_text(void)
{
    return [NSString stringWithFormat:@"# The settings of Yabai. The settings window changes this file and keeps your comments.\n"
                                      @"# A key is the name of a config command: %@/blob/staticpast/doc/yabai.asciidoc\n\n", APP_URL];
}

//
// NOTE: Writes the value of a config command as it is in the file.
//

static bool settings_document_toml_from_value(enum setting setting, const char *value, char *buffer, int size)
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

static NSString *settings_document_item_value(const char *text, struct toml_item *item)
{
    char value[SETTINGS_MAX_VALUE];
    if (!toml_value_text(text, item, value, sizeof(value))) value[0] = '\0';
    if (item->type == TOML_BOOLEAN) snprintf(value, sizeof(value), "%s", string_equals(value, "true") ? "on" : "off");
    return @(value) ?: @"";
}

//
// NOTE: The value of a rule can be a long pattern, so it has no fixed size.
//

static NSString *settings_document_item_long_value(const char *text, struct toml_item *item)
{
    if (item->type == TOML_BOOLEAN) return settings_document_item_value(text, item);

    // NOTE: The plain text is not longer than the text in the file.
    int size = item->value_length + 1;
    char *value = malloc(size);
    NSString *result = value && toml_value_text(text, item, value, size) ? @(value) : nil;
    free(value);
    return result ?: @"";
}

static NSString *settings_document_item_key(const char *text, struct toml_item *item)
{
    return [[[NSString alloc] initWithBytes:text + item->key_offset length:item->key_length encoding:NSUTF8StringEncoding] autorelease] ?: @"";
}

static int settings_document_setting_of(const char *text, struct toml_item *item)
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (toml_key_equals(text, item, settings_command[i])) return i;
    }
    return -1;
}

//
// NOTE: Returns the number of the space of a table with the name "space.<number>", or 0.
//

static int settings_document_space_of(const char *name)
{
    int prefix = strlen(SETTINGS_DOCUMENT_TABLE_SPACE);
    if (strncmp(name, SETTINGS_DOCUMENT_TABLE_SPACE, prefix) != 0) return 0;

    const char *number = name + prefix;
    if (*number == '0' || !config_file_is_number((struct shell_word) { number, strlen(number) }) || strlen(number) > 4) return 0;
    return atoi(number);
}

//
// NOTE: Returns the document of the text, or nil and an error if the text is not correct TOML. The list
// gets a message for each part that yabai does not use, for example a key that is not a setting.
//

NSDictionary *settings_document_of(const char *text, NSString **error, NSMutableArray *problems)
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
        if (table->is_array && string_equals(name, SETTINGS_DOCUMENT_TABLE_APP))             kind[i] = TABLE_APP;
        else if (table->is_array && string_equals(name, SETTINGS_DOCUMENT_TABLE_RULE))       kind[i] = TABLE_RULE;
        else if (!table->is_array && string_equals(name, SETTINGS_DOCUMENT_TABLE_SHORTCUTS)) kind[i] = TABLE_SHORTCUTS;
        else if (!table->is_array && settings_document_space_of(name))                       kind[i] = TABLE_SPACE;

        id entry = [NSNull null];
        if (kind[i] == TABLE_APP)   entry = [NSMutableDictionary dictionary];
        if (kind[i] == TABLE_RULE)  entry = [NSMutableArray array];
        if (kind[i] == TABLE_SPACE) entry = @(settings_document_space_of(name));
        [entries addObject:entry];

        if (kind[i] == TABLE_RULE)    [rules addObject:entry];
        if (kind[i] == TABLE_UNKNOWN) [problems addObject:[NSString stringWithFormat:@"Line %d: '%s' is not a table of yabai", table->line, name]];
    }

    for (int i = 0; i < buf_len(document.items); ++i) {
        struct toml_item *item = &document.items[i];
        NSString *key = settings_document_item_key(text, item);
        NSString *value = settings_document_item_value(text, item);
        int setting = settings_document_setting_of(text, item);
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
            [(NSMutableArray *) entries[item->table] addObject:[NSString stringWithFormat:@"%@=%@", key, settings_document_item_long_value(text, item)]];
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
    return @{ SETTINGS_DOCUMENT_SETTINGS: settings, SETTINGS_DOCUMENT_SPACES: spaces, SETTINGS_DOCUMENT_APPS: apps, SETTINGS_DOCUMENT_RULES: rules, SETTINGS_DOCUMENT_SHORTCUTS: shortcuts };
}

//
// NOTE: Makes one change to the text. The block gets the text and its document and returns the new text.
// Returns false and frees the text if the text or the change is not correct.
//

typedef char *(^settings_document_change)(const char *text, struct toml_document *document);

static bool settings_document_step(char **text, settings_document_change change)
{
    struct toml_document document;
    char *result = (*text && toml_parse(*text, &document)) ? change(*text, &document) : NULL;

    if (*text) toml_free(&document);
    free(*text);
    *text = result;
    return result != NULL;
}

static NSString *settings_document_finish(char *text)
{
    NSString *result = text ? @(text) : nil;
    free(text);
    return result;
}

//
// NOTE: Sets the values of the settings in a table. The table is the root table if it has no name.
//

static bool settings_document_set_values(char **text, const char *table_name, NSDictionary *values)
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
        if (!value) continue;

        char toml[SETTINGS_DOCUMENT_MAX_VALUE];
        if (!settings_document_toml_from_value(i, [value UTF8String], toml, sizeof(toml))) {
            free(*text);
            *text = NULL;
            return false;
        }

        const char *value_text = toml;
        bool success = settings_document_step(text, ^char *(const char *current, struct toml_document *document) {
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

NSString *settings_document_text_with_values(NSString *text, NSDictionary *values)
{
    char *current = strdup([text UTF8String]);
    settings_document_set_values(&current, NULL, values);
    return settings_document_finish(current);
}

NSString *settings_document_text_with_space_values(NSString *text, int space, NSDictionary *values)
{
    char name[32];
    snprintf(name, sizeof(name), SETTINGS_DOCUMENT_TABLE_SPACE "%d", space);
    const char *table_name = name;

    char *current = strdup([text UTF8String]);
    bool success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        bool has_table = toml_find_table(old, document, table_name, false, 0) != TOML_NONE;
        return has_table || ![values count] ? strdup(old) : toml_append_table(old, table_name, false);
    });

    if (success) settings_document_set_values(&current, name, values);
    return settings_document_finish(current);
}

NSString *settings_document_text_without_space(NSString *text, int space)
{
    char name[32];
    snprintf(name, sizeof(name), SETTINGS_DOCUMENT_TABLE_SPACE "%d", space);
    const char *table_name = name;

    char *current = strdup([text UTF8String]);
    __block bool has_table = true;

    while (has_table) {
        bool success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = toml_find_table(old, document, table_name, false, 0);
            has_table = table != TOML_NONE;
            return has_table ? toml_remove_table(old, document, table) : strdup(old);
        });
        if (!success) break;
    }

    return settings_document_finish(current);
}

//
// NOTE: Returns the table of the app with this name, or TOML_NONE.
//

static int settings_document_app_table(const char *text, struct toml_document *document, const char *app)
{
    for (int table = toml_find_table(text, document, SETTINGS_DOCUMENT_TABLE_APP, true, 0); table != TOML_NONE; table = toml_find_table(text, document, SETTINGS_DOCUMENT_TABLE_APP, true, table + 1)) {
        struct toml_item *item = toml_find(text, document, table, "name");
        char name[SETTINGS_DOCUMENT_MAX_VALUE];
        if (item && item->type != TOML_BOOLEAN && toml_value_text(text, item, name, sizeof(name)) && string_equals(name, app)) return table;
    }
    return TOML_NONE;
}

//
// NOTE: Without an entry, the app goes out of the text.
//

NSString *settings_document_text_with_app(NSString *text, NSString *app, NSDictionary *entry)
{
    const char *app_name = [app UTF8String];
    char *current = strdup([text UTF8String]);
    __block bool has_table = true;

    while (!entry && has_table) {
        bool success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = settings_document_app_table(old, document, app_name);
            has_table = table != TOML_NONE;
            return has_table ? toml_remove_table(old, document, table) : strdup(old);
        });
        if (!success) break;
    }
    if (!entry) return settings_document_finish(current);

    char quoted[SETTINGS_DOCUMENT_MAX_VALUE];
    char space[16];
    if (!toml_quote(app_name, quoted, sizeof(quoted))) {
        free(current);
        return nil;
    }
    const char *quoted_name = quoted;

    bool success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        return settings_document_app_table(old, document, app_name) == TOML_NONE ? toml_append_table(old, SETTINGS_DOCUMENT_TABLE_APP, true) : strdup(old);
    });

    // NOTE: A new table is the last table, and it has no name.
    success = success && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        return settings_document_app_table(old, document, app_name) == TOML_NONE ? toml_set(old, document, buf_len(document->tables) - 1, "name", quoted_name) : strdup(old);
    });

    bool never_tile = [entry[APP_RULE_NEVER_TILE] boolValue];
    success = success && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = settings_document_app_table(old, document, app_name);
        if (table == TOML_NONE) return (char *) NULL;
        return never_tile ? toml_set(old, document, table, "tile", "false") : toml_remove_key(old, document, table, "tile");
    });

    int space_number = [entry[APP_RULE_SPACE] intValue];
    snprintf(space, sizeof(space), "%d", space_number);
    const char *space_text = space;
    success = success && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = settings_document_app_table(old, document, app_name);
        if (table == TOML_NONE) return (char *) NULL;
        return space_number > 0 ? toml_set(old, document, table, "space", space_text) : toml_remove_key(old, document, table, "space");
    });

    return settings_document_finish(current);
}

//
// NOTE: The text gets these shortcuts and loses all other shortcuts. A table without a shortcut goes away.
// A line that is not a correct shortcut stays, because the user wrote it and yabai did not use it.
//

NSString *settings_document_text_with_shortcuts(NSString *text, NSDictionary *texts)
{
    char *current = strdup([text UTF8String]);

    bool success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        bool has_table = toml_find_table(old, document, SETTINGS_DOCUMENT_TABLE_SHORTCUTS, false, 0) != TOML_NONE;
        return has_table || ![texts count] ? strdup(old) : toml_append_table(old, SETTINGS_DOCUMENT_TABLE_SHORTCUTS, false);
    });

    for (int i = 0; success && i < array_count(shortcut_commands); ++i) {
        const char *name = shortcut_commands[i].name;
        NSString *shortcut = texts[@(name)];

        char quoted[64];
        if (shortcut && !toml_quote([shortcut UTF8String], quoted, sizeof(quoted))) continue;
        const char *quoted_text = shortcut ? quoted : NULL;

        success = settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
            int table = toml_find_table(old, document, SETTINGS_DOCUMENT_TABLE_SHORTCUTS, false, 0);
            if (table == TOML_NONE) return strdup(old);
            if (quoted_text)        return toml_set(old, document, table, name, quoted_text);

            struct shortcut in_file;
            char value[64];
            struct toml_item *item = toml_find(old, document, table, name);
            bool is_shortcut = item && toml_value_text(old, item, value, sizeof(value)) && shortcuts_from_text(value, &in_file);
            return is_shortcut ? toml_remove_key(old, document, table, name) : strdup(old);
        });
    }

    success = success && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
        int table = toml_find_table(old, document, SETTINGS_DOCUMENT_TABLE_SHORTCUTS, false, 0);
        bool is_empty = table != TOML_NONE;
        for (int i = 0; i < buf_len(document->items); ++i) {
            if (document->items[i].table == table) is_empty = false;
        }
        return is_empty ? toml_remove_table(old, document, table) : strdup(old);
    });

    return settings_document_finish(current);
}

//
// NOTE: Writes the value of a part of a rule as it is in the file. Returns false if the value is too long.
//

static bool settings_document_toml_from_rule_value(const char *value, char *buffer, int size)
{
    if (string_equals(value, "on"))  return snprintf(buffer, size, "true") < size;
    if (string_equals(value, "off")) return snprintf(buffer, size, "false") < size;

    // NOTE: A number with a zero at its start is not an integer in TOML.
    int length = strlen(value);
    bool is_integer = length > 0 && length < 10 && config_file_is_number((struct shell_word) { value, length }) && (value[0] != '0' || length == 1);
    if (is_integer) return snprintf(buffer, size, "%s", value) < size;

    return toml_quote(value, buffer, size);
}

//
// NOTE: Adds rules at the end of the text. A rule is a list of "<key>=<value>" texts.
//

NSString *settings_document_text_with_rules(NSString *text, NSArray *rules)
{
    char *current = strdup([text UTF8String]);
    bool success = true;

    for (NSArray *rule in rules) {
        success = success && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
            (void) document;
            return toml_append_table(old, SETTINGS_DOCUMENT_TABLE_RULE, true);
        });

        for (NSString *part in rule) {
            NSUInteger equals = [part rangeOfString:@"="].location;
            if (!success || equals == NSNotFound) break;

            const char *key = [[part substringToIndex:equals] UTF8String];
            const char *value = [[part substringFromIndex:equals + 1] UTF8String];

            int size = 6 * strlen(value) + 8;
            char *toml = malloc(size);
            success = toml && settings_document_toml_from_rule_value(value, toml, size) && settings_document_step(&current, ^char *(const char *old, struct toml_document *document) {
                return toml_set(old, document, buf_len(document->tables) - 1, key, toml);
            });
            free(toml);
        }
    }

    if (!success) {
        free(current);
        current = NULL;
    }
    return settings_document_finish(current);
}

//
// NOTE: Returns the document with the settings, the spaces, the apps and the shortcuts of the parts. The parts are
// a document too, and they win.
//

NSDictionary *settings_document_with(NSDictionary *document, NSDictionary *parts)
{
    NSMutableDictionary *new_values = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_DOCUMENT_SETTINGS]];
    NSMutableDictionary *new_spaces = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_DOCUMENT_SPACES]];
    NSMutableDictionary *new_apps = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_DOCUMENT_APPS]];
    NSMutableDictionary *new_shortcuts = [NSMutableDictionary dictionaryWithDictionary:document[SETTINGS_DOCUMENT_SHORTCUTS]];
    NSDictionary *spaces = parts[SETTINGS_DOCUMENT_SPACES];

    [new_values addEntriesFromDictionary:parts[SETTINGS_DOCUMENT_SETTINGS]];
    [new_apps addEntriesFromDictionary:parts[SETTINGS_DOCUMENT_APPS]];
    [new_shortcuts addEntriesFromDictionary:parts[SETTINGS_DOCUMENT_SHORTCUTS]];
    for (NSNumber *space in spaces) {
        NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:new_spaces[space]];
        [entry addEntriesFromDictionary:spaces[space]];
        new_spaces[space] = entry;
    }

    return @{ SETTINGS_DOCUMENT_SETTINGS: new_values, SETTINGS_DOCUMENT_SPACES: new_spaces, SETTINGS_DOCUMENT_APPS: new_apps,
              SETTINGS_DOCUMENT_RULES: document[SETTINGS_DOCUMENT_RULES] ?: @[], SETTINGS_DOCUMENT_SHORTCUTS: new_shortcuts };
}

//
// NOTE: Returns the text with the settings, the spaces and the apps of the parts. The shortcuts of the parts are
// all shortcuts of the text, or nil to keep them.
//

NSString *settings_document_text_with_parts(NSString *text, NSDictionary *parts)
{
    NSDictionary *spaces = parts[SETTINGS_DOCUMENT_SPACES];
    NSDictionary *apps = parts[SETTINGS_DOCUMENT_APPS];
    NSDictionary *shortcuts = parts[SETTINGS_DOCUMENT_SHORTCUTS];

    text = settings_document_text_with_values(text, parts[SETTINGS_DOCUMENT_SETTINGS] ?: @{});
    for (NSNumber *space in [[spaces allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        if (text) text = settings_document_text_with_space_values(text, [space intValue], spaces[space]);
    }
    for (NSString *app in [[apps allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        if (text) text = settings_document_text_with_app(text, app, apps[app]);
    }
    if (text && shortcuts) text = settings_document_text_with_shortcuts(text, shortcuts);
    return text;
}

//
// NOTE: A setting keeps its value if its key is not in the file anymore, so the result has only new values.
//

static NSDictionary *settings_document_value_changes(NSDictionary *old_values, NSDictionary *new_values)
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

NSDictionary *settings_document_changes(NSDictionary *old_document, NSDictionary *new_document)
{
    NSMutableDictionary *changes = [NSMutableDictionary dictionary];

    NSDictionary *values = settings_document_value_changes(old_document[SETTINGS_DOCUMENT_SETTINGS], new_document[SETTINGS_DOCUMENT_SETTINGS]);
    if ([values count]) changes[SETTINGS_DOCUMENT_SETTINGS] = values;

    NSDictionary *old_spaces = old_document[SETTINGS_DOCUMENT_SPACES] ?: @{};
    NSDictionary *new_spaces = new_document[SETTINGS_DOCUMENT_SPACES] ?: @{};
    if (![old_spaces isEqual:new_spaces]) {
        NSMutableDictionary *space_changes = [NSMutableDictionary dictionary];
        for (NSNumber *space in new_spaces) {
            NSDictionary *space_values = settings_document_value_changes(old_spaces[space], new_spaces[space]);
            if ([space_values count]) space_changes[space] = space_values;
        }
        changes[SETTINGS_DOCUMENT_SPACES] = new_spaces;
        changes[SETTINGS_DOCUMENT_SPACE_CHANGES] = space_changes;
    }

    for (NSString *part in @[SETTINGS_DOCUMENT_APPS, SETTINGS_DOCUMENT_RULES, SETTINGS_DOCUMENT_SHORTCUTS]) {
        id old_part = old_document[part];
        id new_part = new_document[part];
        if (new_part && ![new_part isEqual:old_part] && ([new_part count] || [old_part count])) changes[part] = new_part;
    }

    return changes;
}
