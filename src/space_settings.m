extern struct space_manager g_space_manager;

//
// NOTE: The view flag of a setting that a space can have for itself. Returns zero for the other settings.
//

static enum view_flag space_settings_view_flag(enum setting setting)
{
    switch (setting) {
    case SETTING_LAYOUT:         return VIEW_LAYOUT;
    case SETTING_GAP:            return VIEW_WINDOW_GAP;
    case SETTING_TOP_PADDING:    return VIEW_TOP_PADDING;
    case SETTING_BOTTOM_PADDING: return VIEW_BOTTOM_PADDING;
    case SETTING_LEFT_PADDING:   return VIEW_LEFT_PADDING;
    case SETTING_RIGHT_PADDING:  return VIEW_RIGHT_PADDING;
    case SETTING_CENTERED:       return VIEW_CENTERED;
    default:                     return 0;
    }
}

bool space_settings_has(int setting)
{
    return space_settings_view_flag(setting) != 0;
}

static void space_settings_apply(NSDictionary *space, enum setting setting, const char *value)
{
    struct view *view = space_manager_find_view(&g_space_manager, [space[@"sid"] unsignedLongLongValue]);

    if (setting == SETTING_CENTERED) {
        view_set_flag(view, VIEW_CENTERED);
        space_manager_set_centered_for_view(view, string_equals(value, "on"), true);
        return;
    }

    char index[16];
    snprintf(index, sizeof(index), "%d", [space[@"index"] intValue]);
    const char *arguments[] = { "config", "--space", index, settings_command[setting], value, NULL };
    command_run(arguments, NULL, 0);
}

//
// NOTE: Skips a setting that the space has already. The config file runs after the start and can
// change the settings of a space, and it wins.
//

void space_settings_apply_saved(void)
{
    NSDictionary *saved = saved_dictionary(SAVED_SPACES);
    if (![saved count]) return;

    for (NSDictionary *space in space_list()) {
        NSDictionary *entry = saved[space[@"uuid"]];
        if (!entry) continue;

        for (int i = 0; i < SETTING_COUNT; ++i) {
            enum view_flag flag = space_settings_view_flag(i);
            NSString *value = flag ? entry[@(settings_command[i])] : nil;
            if (!value) continue;

            struct view *view = space_manager_find_view(&g_space_manager, [space[@"sid"] unsignedLongLongValue]);
            if (!view_check_flag(view, flag)) space_settings_apply(space, i, [value UTF8String]);
        }
    }
}

NSDictionary *space_settings_values(uint64_t sid)
{
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    return @{ @(SETTING_LAYOUT):         @(view_type_str[view->layout]),
              @(SETTING_GAP):            [@(view->window_gap) stringValue],
              @(SETTING_TOP_PADDING):    [@(view->top_padding) stringValue],
              @(SETTING_BOTTOM_PADDING): [@(view->bottom_padding) stringValue],
              @(SETTING_LEFT_PADDING):   [@(view->left_padding) stringValue],
              @(SETTING_RIGHT_PADDING):  [@(view->right_padding) stringValue],
              @(SETTING_CENTERED):       view->is_centered ? @"on" : @"off" };
}

//
// NOTE: Do not save the value if the config file has it.
//

void space_settings_set(NSString *uuid, enum setting setting, NSString *value, bool save)
{
    NSDictionary *space = space_list_find(space_list(), uuid);
    if (!space || !space_settings_has(setting)) return;

    if (save) {
        NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:saved_dictionary(SAVED_SPACES)[uuid]];
        entry[@(settings_command[setting])] = value;
        saved_set(SAVED_SPACES, uuid, entry);
    }

    space_settings_apply(space, setting, [value UTF8String]);
}

void space_settings_reset(NSString *uuid)
{
    saved_set(SAVED_SPACES, uuid, nil);

    NSDictionary *space = space_list_find(space_list(), uuid);
    if (!space) return;

    uint64_t sid = [space[@"sid"] unsignedLongLongValue];
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    for (int i = 0; i < SETTING_COUNT; ++i) view_clear_flag(view, space_settings_view_flag(i));

    view->window_gap     = g_space_manager.window_gap;
    view->top_padding    = g_space_manager.top_padding;
    view->bottom_padding = g_space_manager.bottom_padding;
    view->left_padding   = g_space_manager.left_padding;
    view->right_padding  = g_space_manager.right_padding;

    if (view->layout != g_space_manager.layout) space_manager_set_layout_for_space(&g_space_manager, sid, g_space_manager.layout);
    space_manager_set_centered_for_view(view, g_space_manager.centered_layout, false);
}

//
// NOTE: A space can come back when the user connects a display.
//

void space_settings_event_handled(enum event_type type)
{
    if (space_list_event_can_change(type)) space_settings_apply_saved();
}
