//
// NOTE: Functions without the preferences. The tests use them. Each one returns the part that the file does
// not have. The file wins, because the user can write it before the first start.
//

static NSDictionary *saved_values(NSDictionary *saved, NSDictionary *except)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = saved[@(settings_command[i])];
        if ([value isKindOfClass:[NSString class]] && !except[@(i)]) values[@(i)] = value;
    }

    return values;
}

static NSNumber *saved_space_number(NSArray *spaces, NSString *uuid)
{
    return [uuid isKindOfClass:[NSString class]] ? space_list_find(spaces, uuid)[@"index"] : nil;
}

//
// NOTE: The preferences have the identifier of a space, and the file has its number. A space that is not
// connected has no number, so its settings stay in the preferences until a later start.
//

static NSDictionary *saved_spaces(NSDictionary *saved, NSArray *spaces, NSDictionary *except, NSDictionary **left)
{
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSMutableDictionary *rest = [NSMutableDictionary dictionary];

    for (NSString *uuid in saved) {
        NSNumber *space = saved_space_number(spaces, uuid);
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

static NSDictionary *saved_apps(NSDictionary *saved, NSArray *spaces, NSDictionary *except, NSDictionary **left)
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
        NSNumber *space = saved_space_number(spaces, uuid);
        if (space && !new_entry[APP_RULE_SPACE]) new_entry[APP_RULE_SPACE] = space;
        if (uuid && !space)                      rest[app] = @{ APP_RULE_SPACE: uuid };

        if (![new_entry isEqual:in_file]) result[app] = new_entry;
    }

    if (left) *left = rest;
    return result;
}

static NSDictionary *saved_shortcuts(NSDictionary *saved, NSDictionary *except)
{
    NSMutableDictionary *result = [NSMutableDictionary dictionaryWithDictionary:shortcuts_texts(saved)];
    [result removeObjectsForKeys:[except allKeys]];
    return result;
}

//
// NOTE: Functions for the preferences.
//

static NSDictionary *saved_dictionary(NSString *key)
{
    NSDictionary *result = [[NSUserDefaults standardUserDefaults] dictionaryForKey:key];
    return result ? result : @{};
}

NSDictionary *saved_parts(NSDictionary *document, NSDictionary **left)
{
    NSDictionary *settings = saved_dictionary(SAVED_SETTINGS);
    NSDictionary *spaces = saved_dictionary(SAVED_SPACES);
    NSDictionary *apps = saved_dictionary(SAVED_APPS);
    NSDictionary *shortcuts = saved_dictionary(SAVED_SHORTCUTS);
    if (![settings count] && ![spaces count] && ![apps count] && ![shortcuts count]) return nil;

    NSArray *connected = [spaces count] || [apps count] ? space_list() : @[];
    NSDictionary *left_spaces = nil;
    NSDictionary *left_apps = nil;

    NSDictionary *result = @{ SETTINGS_DOCUMENT_SETTINGS:  saved_values(settings, document[SETTINGS_DOCUMENT_SETTINGS]),
                              SETTINGS_DOCUMENT_SPACES:    saved_spaces(spaces, connected, document[SETTINGS_DOCUMENT_SPACES], &left_spaces),
                              SETTINGS_DOCUMENT_APPS:      saved_apps(apps, connected, document[SETTINGS_DOCUMENT_APPS], &left_apps),
                              SETTINGS_DOCUMENT_SHORTCUTS: saved_shortcuts(shortcuts, document[SETTINGS_DOCUMENT_SHORTCUTS]) };

    *left = @{ SAVED_SPACES: left_spaces, SAVED_APPS: left_apps };
    return result;
}

void saved_keep(NSDictionary *left)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    for (NSString *key in @[SAVED_SETTINGS, SAVED_SPACES, SAVED_APPS, SAVED_SHORTCUTS]) {
        if ([left[key] count]) [defaults setObject:left[key] forKey:key];
        else                   [defaults removeObjectForKey:key];
    }
}
