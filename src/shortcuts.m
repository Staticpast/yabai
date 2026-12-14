#define SHORTCUTS_MOD_MASK (NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand)
#define SHORTCUTS_CO       (NSEventModifierFlagControl | NSEventModifierFlagOption)
#define SHORTCUTS_COS      (SHORTCUTS_CO | NSEventModifierFlagShift)
#define SHORTCUTS_COC      (SHORTCUTS_CO | NSEventModifierFlagCommand)

static const struct shortcut_command shortcut_commands[] =
{
    { "focus_left",      "Focus",  "Window on the left",       { "window", "--focus", "west" },                   { kVK_LeftArrow,        SHORTCUTS_CO } },
    { "focus_right",     "Focus",  "Window on the right",      { "window", "--focus", "east" },                   { kVK_RightArrow,       SHORTCUTS_CO } },
    { "focus_up",        "Focus",  "Window above",             { "window", "--focus", "north" },                  { kVK_UpArrow,          SHORTCUTS_CO } },
    { "focus_down",      "Focus",  "Window below",             { "window", "--focus", "south" },                  { kVK_DownArrow,        SHORTCUTS_CO } },
    { "focus_stack",     "Focus",  "Next window in the stack", { "window", "--focus", "stack.next" },             { kVK_Tab,              SHORTCUTS_CO } },
    { "swap_left",       "Move",   "Swap with the left",       { "window", "--swap", "west" },                    { kVK_LeftArrow,        SHORTCUTS_COS } },
    { "swap_right",      "Move",   "Swap with the right",      { "window", "--swap", "east" },                    { kVK_RightArrow,       SHORTCUTS_COS } },
    { "swap_up",         "Move",   "Swap with the one above",  { "window", "--swap", "north" },                   { kVK_UpArrow,          SHORTCUTS_COS } },
    { "swap_down",       "Move",   "Swap with the one below",  { "window", "--swap", "south" },                   { kVK_DownArrow,        SHORTCUTS_COS } },
    { "space_previous",  "Move",   "Send to previous space",   { "window", "--space", "prev" },                   { kVK_ANSI_LeftBracket, SHORTCUTS_CO } },
    { "space_next",      "Move",   "Send to next space",       { "window", "--space", "next" },                   { kVK_ANSI_RightBracket, SHORTCUTS_CO } },
    { "space_left",      "Spaces", "Space on the left",        { "space", "--focus", "west" },                    { kVK_LeftArrow,        SHORTCUTS_COC } },
    { "space_right",     "Spaces", "Space on the right",       { "space", "--focus", "east" },                    { kVK_RightArrow,       SHORTCUTS_COC } },
    { "space_up",        "Spaces", "Space above",              { "space", "--focus", "north" },                   { kVK_UpArrow,          SHORTCUTS_COC } },
    { "space_down",      "Spaces", "Space below",              { "space", "--focus", "south" },                   { kVK_DownArrow,        SHORTCUTS_COC } },
    { "toggle_float",    "Layout", "Float or tile the window", { "window", "--toggle", "float" },                 { kVK_ANSI_F,           SHORTCUTS_CO } },
    { "toggle_zoom",     "Layout", "Zoom the window",          { "window", "--toggle", "zoom-fullscreen" },       { kVK_ANSI_Z,           SHORTCUTS_CO } },
    { "balance",         "Layout", "Balance sizes",            { "space", "--balance" },                          { kVK_ANSI_B,           SHORTCUTS_CO } },
    { "rotate",          "Layout", "Rotate the layout",        { "space", "--rotate", "90" },                     { kVK_ANSI_R,           SHORTCUTS_CO } },
    { "toggle_centered", "Layout", "Center windows",           { "space", "--toggle", "centered" },               { kVK_ANSI_C,           SHORTCUTS_CO } },
    { "wider",           "Layout", "Wider columns",            { "config", "centered_column_width", "+100" },     { kVK_ANSI_Equal,       SHORTCUTS_CO } },
    { "narrower",        "Layout", "Narrower columns",         { "config", "centered_column_width", "-100" },     { kVK_ANSI_Minus,       SHORTCUTS_CO } }
};

static EventHotKeyRef g_shortcut_refs[array_count(shortcut_commands)];
static bool g_shortcuts_paused;

static uint32_t shortcuts_carbon_modifiers(uint32_t modifiers)
{
    uint32_t result = 0;
    if (modifiers & NSEventModifierFlagControl) result |= controlKey;
    if (modifiers & NSEventModifierFlagOption)  result |= optionKey;
    if (modifiers & NSEventModifierFlagShift)   result |= shiftKey;
    if (modifiers & NSEventModifierFlagCommand) result |= cmdKey;
    return result;
}

static bool shortcuts_is_function_key(uint16_t key)
{
    switch (key) {
    case kVK_F1:  case kVK_F2:  case kVK_F3:  case kVK_F4:  case kVK_F5:  case kVK_F6:  case kVK_F7:
    case kVK_F8:  case kVK_F9:  case kVK_F10: case kVK_F11: case kVK_F12: case kVK_F13: case kVK_F14:
    case kVK_F15: case kVK_F16: case kVK_F17: case kVK_F18: case kVK_F19: case kVK_F20: return true;
    default: return false;
    }
}

//
// NOTE: A key without Control, Option or Command is necessary for typing.
//

static bool shortcuts_is_valid(struct shortcut *shortcut)
{
    if (shortcuts_is_function_key(shortcut->key)) return true;
    return shortcut->modifiers & (NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagCommand);
}

static NSString *shortcuts_key_name(uint16_t key)
{
    switch (key) {
    case kVK_LeftArrow:     return @"←";
    case kVK_RightArrow:    return @"→";
    case kVK_UpArrow:       return @"↑";
    case kVK_DownArrow:     return @"↓";
    case kVK_Return:        return @"↩";
    case kVK_Tab:           return @"⇥";
    case kVK_Space:         return @"Space";
    case kVK_Delete:        return @"⌫";
    case kVK_ForwardDelete: return @"⌦";
    case kVK_Escape:        return @"⎋";
    case kVK_Home:          return @"↖";
    case kVK_End:           return @"↘";
    case kVK_PageUp:        return @"⇞";
    case kVK_PageDown:      return @"⇟";
    case kVK_F1:  return @"F1";  case kVK_F2:  return @"F2";  case kVK_F3:  return @"F3";  case kVK_F4:  return @"F4";
    case kVK_F5:  return @"F5";  case kVK_F6:  return @"F6";  case kVK_F7:  return @"F7";  case kVK_F8:  return @"F8";
    case kVK_F9:  return @"F9";  case kVK_F10: return @"F10"; case kVK_F11: return @"F11"; case kVK_F12: return @"F12";
    case kVK_F13: return @"F13"; case kVK_F14: return @"F14"; case kVK_F15: return @"F15"; case kVK_F16: return @"F16";
    case kVK_F17: return @"F17"; case kVK_F18: return @"F18"; case kVK_F19: return @"F19"; case kVK_F20: return @"F20";
    }

    NSString *result = nil;
    TISInputSourceRef source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    CFDataRef data = source ? TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) : NULL;
    if (data) {
        UInt32 dead_key = 0;
        UniChar chars[4];
        UniCharCount length = 0;
        OSStatus status = UCKeyTranslate((const UCKeyboardLayout *) CFDataGetBytePtr(data), key, kUCKeyActionDisplay, 0, LMGetKbdType(), kUCKeyTranslateNoDeadKeysBit, &dead_key, array_count(chars), &length, chars);
        if (status == noErr && length) result = [[NSString stringWithCharacters:chars length:length] uppercaseString];
    }
    if (source) CFRelease(source);

    return result ? result : [NSString stringWithFormat:@"Key %d", key];
}

NSString *shortcuts_description(struct shortcut *shortcut)
{
    return [NSString stringWithFormat:@"%@%@%@%@%@",
                                      shortcut->modifiers & NSEventModifierFlagControl ? @"⌃" : @"",
                                      shortcut->modifiers & NSEventModifierFlagOption  ? @"⌥" : @"",
                                      shortcut->modifiers & NSEventModifierFlagShift   ? @"⇧" : @"",
                                      shortcut->modifiers & NSEventModifierFlagCommand ? @"⌘" : @"",
                                      shortcuts_key_name(shortcut->key)];
}

static bool shortcuts_read(NSDictionary *saved, int index, struct shortcut *shortcut)
{
    NSDictionary *entry = saved[@(shortcut_commands[index].name)];
    if (![entry isKindOfClass:[NSDictionary class]] || !entry[@"key"]) return false;

    shortcut->key = [entry[@"key"] unsignedShortValue];
    shortcut->modifiers = [entry[@"modifiers"] unsignedIntValue] & SHORTCUTS_MOD_MASK;
    return shortcuts_is_valid(shortcut);
}

//
// NOTE: Returns the new list of shortcuts. One shortcut can have only one command, so the command that
// had it before loses it.
//

static NSDictionary *shortcuts_list_with(NSDictionary *saved, int index, struct shortcut *shortcut)
{
    NSMutableDictionary *result = [[saved mutableCopy] autorelease];

    for (int i = 0; shortcut && i < array_count(shortcut_commands); ++i) {
        struct shortcut other;
        if (shortcuts_read(saved, i, &other) && other.key == shortcut->key && other.modifiers == shortcut->modifiers) {
            [result removeObjectForKey:@(shortcut_commands[i].name)];
        }
    }

    result[@(shortcut_commands[index].name)] = shortcut ? @{ @"key": @(shortcut->key), @"modifiers": @(shortcut->modifiers) } : nil;
    return result;
}

static void shortcuts_register(void)
{
    NSDictionary *saved = saved_dictionary(SAVED_SHORTCUTS);

    for (int i = 0; i < array_count(shortcut_commands); ++i) {
        if (g_shortcut_refs[i]) UnregisterEventHotKey(g_shortcut_refs[i]);
        g_shortcut_refs[i] = NULL;

        struct shortcut shortcut;
        if (g_shortcuts_paused || !shortcuts_read(saved, i, &shortcut)) continue;

        EventHotKeyID hot_key = { .signature = 'yaba', .id = i };
        OSStatus status = RegisterEventHotKey(shortcut.key, shortcuts_carbon_modifiers(shortcut.modifiers), hot_key, GetEventDispatcherTarget(), 0, &g_shortcut_refs[i]);
        if (status != noErr) warn("yabai: could not register the shortcut for '%s' (%d)\n", shortcut_commands[i].name, (int) status);
    }
}

static OSStatus shortcuts_handler(EventHandlerCallRef handler, EventRef event, void *context)
{
    (void) handler;
    (void) context;

    EventHotKeyID hot_key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(hot_key), NULL, &hot_key) != noErr) return eventNotHandledErr;
    if (hot_key.signature != 'yaba' || hot_key.id >= array_count(shortcut_commands)) return eventNotHandledErr;

    struct shortcut shortcut;
    if (shortcuts_get(hot_key.id, &shortcut) && overview_key_pressed(shortcut.key, shortcut.modifiers)) return noErr;

    command_post(shortcut_commands[hot_key.id].arguments);
    return noErr;
}

void shortcuts_begin(void)
{
    EventTypeSpec type = { .eventClass = kEventClassKeyboard, .eventKind = kEventHotKeyPressed };
    InstallEventHandler(GetEventDispatcherTarget(), shortcuts_handler, 1, &type, NULL, NULL);
    shortcuts_register();
}

//
// NOTE: The settings window must get the keys while the user selects a shortcut.
//

void shortcuts_pause(bool is_paused)
{
    g_shortcuts_paused = is_paused;
    shortcuts_register();
}

bool shortcuts_is_paused(void)
{
    return g_shortcuts_paused;
}

int shortcuts_count(void)
{
    NSDictionary *saved = saved_dictionary(SAVED_SHORTCUTS);
    int result = 0;

    for (int i = 0; i < array_count(shortcut_commands); ++i) {
        struct shortcut shortcut;
        if (shortcuts_read(saved, i, &shortcut)) ++result;
    }

    return result;
}

bool shortcuts_is_skhd_running(void)
{
    pid_t pid_list[4096];
    int count = proc_listallpids(pid_list, sizeof(pid_list));

    for (int i = 0; i < count && i < array_count(pid_list); ++i) {
        char name[2 * MAXCOMLEN + 1] = {0};
        if (proc_name(pid_list[i], name, sizeof(name)) > 0 && string_equals(name, "skhd")) return true;
    }

    return false;
}

//
// NOTE: The places where skhd looks for its file, in the same order.
//

NSString *shortcuts_skhd_file(void)
{
    NSMutableArray *paths = [NSMutableArray array];
    char *xdg_home = getenv("XDG_CONFIG_HOME");
    char *home = getenv("HOME");

    if (xdg_home && *xdg_home) [paths addObject:[NSString stringWithFormat:@"%s/skhd/skhdrc", xdg_home]];
    if (home && *home) {
        [paths addObject:[NSString stringWithFormat:@"%s/.config/skhd/skhdrc", home]];
        [paths addObject:[NSString stringWithFormat:@"%s/.skhdrc", home]];
    }

    for (NSString *path in paths) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) return path;
    }
    return nil;
}

bool shortcuts_get(int index, struct shortcut *shortcut)
{
    return shortcuts_read(saved_dictionary(SAVED_SHORTCUTS), index, shortcut);
}

void shortcuts_set(int index, struct shortcut *shortcut)
{
    [[NSUserDefaults standardUserDefaults] setObject:shortcuts_list_with(saved_dictionary(SAVED_SHORTCUTS), index, shortcut) forKey:SAVED_SHORTCUTS];
    shortcuts_register();
}

void shortcuts_use_suggestions(void)
{
    NSDictionary *list = @{};
    for (int i = 0; i < array_count(shortcut_commands); ++i) {
        struct shortcut shortcut = shortcut_commands[i].suggestion;
        list = shortcuts_list_with(list, i, &shortcut);
    }

    [[NSUserDefaults standardUserDefaults] setObject:list forKey:SAVED_SHORTCUTS];
    shortcuts_register();
}

void shortcuts_clear(void)
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:SAVED_SHORTCUTS];
    shortcuts_register();
}
