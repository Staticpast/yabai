//
// NOTE: The settings window. It runs on the main thread. A change goes to the event loop thread, which
// sends all values back.
//

#define SETTINGS_SHOWN_KEY @"SettingsShown"
#define SETTINGS_MOVE_NOTICE_KEY @"MoveNoticeShown"
#define SETTINGS_WIDTH      540
#define SETTINGS_MARGIN     20
#define SETTINGS_CARD_WIDTH (SETTINGS_WIDTH - 2 * SETTINGS_MARGIN)

static const struct { const char *title; const char *symbol; } settings_pane[] =
{
    { "Layout",    "rectangle.split.2x1" },
    { "Windows",   "macwindow.on.rectangle" },
    { "Apps",      "square.grid.2x2" },
    { "Mouse",     "computermouse" },
    { "Shortcuts", "keyboard" },
    { "General",   "gearshape" },
    { "Advanced",  "slider.horizontal.3" }
};

@interface SettingsDocument : NSView
@end

@implementation SettingsDocument
- (BOOL)isFlipped { return YES; }
@end

@interface Settings : NSObject <NSWindowDelegate, NSToolbarDelegate>
{
@public
    NSWindow *window;
    NSScrollView *scroll;
    NSStackView *content;
    NSView *pane[array_count(settings_pane)];
    LayoutTile *tile[LAYOUT_COUNT];
    NSControl *control[SETTING_CONTROL_COUNT];
    NSTextField *number[SETTING_CONTROL_COUNT];
    NSImageView *lock[SETTING_CONTROL_COUNT];
    NSView *lock_banner;
    NSView *error_banner;
    NSTextField *error_text;
    NSSwitch *updates_toggle;
    NSSwitch *dock_toggle;
    NSTextField *bar_edge[2];
    uint32_t locked;
    NSStackView *app_rows;
    NSTextField *settings_path;
    NSTextField *config_path;
    NSButton *config_button;
    NSButton *config_move;
    NSPopUpButton *space_popup;
    NSView *skhd_card;
    NSTextField *skhd_path;
    NSButton *skhd_show;
    NSStackView *shortcuts_content;
    bool show_shortcuts;
    NSButton *space_reset;
    ShortcutButton *shortcut_button[array_count(shortcut_commands)];
    NSDictionary *apps;
    NSArray *spaces;
    NSString *selected_space;
    NSDictionary *values;
}
@end

static Settings *g_settings;

@implementation Settings
- (NSTextField *)smallLabel:(NSString *)text width:(CGFloat)width
{
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    [label setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
    [label setTextColor:[NSColor secondaryLabelColor]];
    [label setSelectable:NO];
    [label setPreferredMaxLayoutWidth:width];
    return label;
}

- (NSStackView *)vertical:(NSArray *)views spacing:(CGFloat)spacing
{
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    [stack setOrientation:NSUserInterfaceLayoutOrientationVertical];
    [stack setAlignment:NSLayoutAttributeLeading];
    [stack setSpacing:spacing];
    return stack;
}

- (NSPopUpButton *)popup:(enum setting)setting choices:(NSArray *)choices
{
    NSPopUpButton *popup = [[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO] autorelease];
    for (NSArray *choice in choices) {
        [popup addItemWithTitle:choice[0]];
        [[popup lastItem] setRepresentedObject:choice[1]];
    }
    [popup setBordered:NO];
    [popup setTag:setting];
    [popup setTarget:self];
    [popup setAction:@selector(popupChanged:)];
    control[setting] = popup;
    return popup;
}

- (NSSwitch *)toggle:(enum setting)setting
{
    NSSwitch *toggle = [[[NSSwitch alloc] initWithFrame:NSZeroRect] autorelease];
    [toggle setControlSize:NSControlSizeSmall];
    [toggle setTag:setting];
    [toggle setTarget:self];
    [toggle setAction:@selector(toggleChanged:)];
    control[setting] = toggle;
    return toggle;
}

- (NSView *)slider:(enum setting)setting min:(int)min_value max:(int)max_value
{
    NSSlider *slider = [NSSlider sliderWithValue:min_value minValue:min_value maxValue:max_value target:self action:@selector(sliderChanged:)];
    [slider setTag:setting];
    [slider setContinuous:YES];
    [[slider widthAnchor] constraintEqualToConstant:170].active = YES;
    control[setting] = slider;

    number[setting] = [NSTextField labelWithString:@"0"];
    [number[setting] setFont:[NSFont monospacedDigitSystemFontOfSize:[NSFont systemFontSize] weight:NSFontWeightRegular]];
    [number[setting] setTextColor:[NSColor secondaryLabelColor]];
    [number[setting] setAlignment:NSTextAlignmentRight];
    [[number[setting] widthAnchor] constraintEqualToConstant:40].active = YES;

    return [NSStackView stackViewWithViews:@[slider, number[setting]]];
}

- (NSImageView *)lockFor:(enum setting)setting
{
    NSImage *image = [NSImage imageWithSystemSymbolName:@"lock.fill" accessibilityDescription:@"Set by the config file"];
    lock[setting] = [NSImageView imageViewWithImage:image];
    [lock[setting] setSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightRegular]];
    [lock[setting] setContentTintColor:[NSColor tertiaryLabelColor]];
    [lock[setting] setToolTip:@"Set by your config file"];
    [lock[setting] setHidden:YES];
    return lock[setting];
}

//
// NOTE: A row has the text on the left and the control on the right.
//

- (NSView *)rowWithLeft:(NSArray *)left right:(NSArray *)right
{
    NSStackView *row = [[[NSStackView alloc] initWithFrame:NSZeroRect] autorelease];
    [row setOrientation:NSUserInterfaceLayoutOrientationHorizontal];
    [row setAlignment:NSLayoutAttributeCenterY];
    [row setDistribution:NSStackViewDistributionGravityAreas];
    [row setSpacing:8];
    [row setEdgeInsets:NSEdgeInsetsMake(0, 12, 0, 12)];
    for (NSView *view in left)  [row addView:view inGravity:NSStackViewGravityLeading];
    for (NSView *view in right) [row addView:view inGravity:NSStackViewGravityTrailing];
    [[row widthAnchor] constraintEqualToConstant:SETTINGS_CARD_WIDTH].active = YES;
    [[row heightAnchor] constraintGreaterThanOrEqualToConstant:40].active = YES;
    return row;
}

- (NSView *)row:(NSString *)title detail:(NSString *)detail view:(NSView *)view setting:(enum setting)setting
{
    NSMutableArray *text = [NSMutableArray arrayWithObject:[NSTextField labelWithString:title]];
    if (detail) [text addObject:[self smallLabel:detail width:330]];

    [control[setting] setAccessibilityLabel:title];
    NSStackView *label = [self vertical:text spacing:2];
    if (detail) [label setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];
    return [self rowWithLeft:@[label] right:@[[self lockFor:setting], view]];
}

- (NSView *)separator
{
    NSBox *line = [[[NSBox alloc] initWithFrame:NSZeroRect] autorelease];
    [line setBoxType:NSBoxSeparator];
    [[line widthAnchor] constraintEqualToConstant:SETTINGS_CARD_WIDTH - 24].active = YES;

    NSStackView *inset = [NSStackView stackViewWithViews:@[line]];
    [inset setEdgeInsets:NSEdgeInsetsMake(0, 12, 0, 12)];
    return inset;
}

- (NSView *)card:(NSArray *)rows
{
    NSMutableArray *views = [NSMutableArray array];
    for (NSView *row in rows) {
        if ([views count]) [views addObject:[self separator]];
        [views addObject:row];
    }

    NSStackView *stack = [self vertical:views spacing:0];
    [stack setTranslatesAutoresizingMaskIntoConstraints:NO];

    NSBox *box = [[[NSBox alloc] initWithFrame:NSZeroRect] autorelease];
    [box setBoxType:NSBoxCustom];
    [box setTitlePosition:NSNoTitle];
    [box setBorderWidth:0];
    [box setCornerRadius:10];
    [box setFillColor:[NSColor quaternarySystemFillColor]];
    [box setContentViewMargins:NSZeroSize];

    NSView *inside = [box contentView];
    [inside addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [[stack topAnchor] constraintEqualToAnchor:[inside topAnchor]],
        [[stack bottomAnchor] constraintEqualToAnchor:[inside bottomAnchor]],
        [[stack leadingAnchor] constraintEqualToAnchor:[inside leadingAnchor]],
        [[stack trailingAnchor] constraintEqualToAnchor:[inside trailingAnchor]],
        [[box widthAnchor] constraintEqualToConstant:SETTINGS_CARD_WIDTH]
    ]];
    return box;
}

- (NSView *)section:(NSString *)title rows:(NSArray *)rows
{
    // NOTE: The first section of a tab has the title of the tab.
    if (!title) return [self card:rows];

    NSTextField *label = [NSTextField labelWithString:title];
    [label setFont:[NSFont systemFontOfSize:[NSFont systemFontSize] weight:NSFontWeightSemibold]];
    return [self vertical:@[label, [self card:rows]] spacing:8];
}

- (NSView *)layoutPicker
{
    NSMutableArray *tiles = [NSMutableArray array];
    for (int i = 0; i < LAYOUT_COUNT; ++i) {
        tile[i] = layout_tile(i, 1, self, @selector(layoutChanged:));
        [tiles addObject:tile[i]];
    }

    NSStackView *row = [NSStackView stackViewWithViews:tiles];
    [row setDistribution:NSStackViewDistributionEqualSpacing];
    [row setEdgeInsets:NSEdgeInsetsMake(12, 12, 8, 12)];
    [[row widthAnchor] constraintEqualToConstant:SETTINGS_CARD_WIDTH].active = YES;
    return row;
}

- (NSView *)createLockBanner
{
    NSImageView *icon = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"lock.fill" accessibilityDescription:nil]];
    [icon setContentTintColor:[NSColor secondaryLabelColor]];
    NSTextField *text = [self smallLabel:@"To change a setting with a lock, edit your config file and start Yabai again." width:SETTINGS_CARD_WIDTH - 54];
    return [self card:@[[self rowWithLeft:@[icon, text] right:@[]]]];
}

//
// NOTE: The window cannot save a change while the settings file has an error.
//

- (NSView *)createErrorBanner
{
    NSImageView *icon = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"exclamationmark.triangle.fill" accessibilityDescription:nil]];
    [icon setContentTintColor:[NSColor systemYellowColor]];
    error_text = [self smallLabel:@"" width:SETTINGS_CARD_WIDTH - 130];
    NSButton *open = [NSButton buttonWithTitle:@"Open" target:self action:@selector(settingsFile:)];
    NSView *row = [self rowWithLeft:@[icon, error_text] right:@[open]];
    [[row heightAnchor] constraintGreaterThanOrEqualToAnchor:[error_text heightAnchor] constant:16].active = YES;
    return [self card:@[row]];
}

- (NSView *)layoutPane
{
    space_popup = [[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO] autorelease];
    [space_popup setBordered:NO];
    [space_popup setTarget:self];
    [space_popup setAction:@selector(spaceSelected:)];
    [space_popup setAccessibilityLabel:@"Settings for"];
    space_reset = [NSButton buttonWithTitle:@"Reset" target:self action:@selector(resetSpace:)];
    [space_reset setToolTip:@"Use the settings for all spaces"];
    NSView *space_card = [self card:@[[self rowWithLeft:@[[NSTextField labelWithString:@"Settings for"]] right:@[space_reset, space_popup]]]];

    NSTextField *layout_title = [NSTextField labelWithString:@"Layout"];
    [layout_title setFont:[NSFont systemFontOfSize:[NSFont systemFontSize] weight:NSFontWeightSemibold]];
    NSStackView *layout_header = [NSStackView stackViewWithViews:@[layout_title, [self lockFor:SETTING_LAYOUT]]];
    NSView *layout = [self vertical:@[layout_header, [self card:@[[self layoutPicker]]]] spacing:8];

    NSView *spacing = [self section:@"Spacing" rows:@[
        [self row:@"Between windows" detail:nil view:[self slider:SETTING_GAP min:0 max:50]     setting:SETTING_GAP],
        [self row:@"At screen edges" detail:nil view:[self slider:SETTING_ALL_EDGES min:0 max:50] setting:SETTING_ALL_EDGES]
    ]];

    NSView *large_screens = [self section:@"Large Screens" rows:@[
        [self row:@"Center windows" detail:@"Keeps windows in the middle of a screen that is much wider than one column" view:[self toggle:SETTING_CENTERED] setting:SETTING_CENTERED],
        [self row:@"Column width" detail:nil view:[self slider:SETTING_COLUMN_WIDTH min:600 max:2400] setting:SETTING_COLUMN_WIDTH],
        [self row:@"Height" detail:nil view:[self slider:SETTING_CENTERED_HEIGHT min:40 max:100] setting:SETTING_CENTERED_HEIGHT]
    ]];

    return [self vertical:@[space_card, layout, spacing, large_screens] spacing:20];
}

- (NSView *)windowsPane
{
    NSView *new_windows = [self section:@"New Windows" rows:@[
        [self row:@"Position" detail:nil view:[self popup:SETTING_PLACEMENT choices:@[@[@"Right or below", @"second_child"], @[@"Left or above", @"first_child"]]] setting:SETTING_PLACEMENT],
        [self row:@"Next to" detail:nil view:[self popup:SETTING_INSERTION_POINT choices:@[@[@"Focused window", @"focused"], @[@"First window", @"first"], @[@"Last window", @"last"]]] setting:SETTING_INSERTION_POINT],
        [self row:@"Split direction" detail:nil view:[self popup:SETTING_SPLIT_TYPE choices:@[@[@"Automatic", @"auto"], @[@"Side by side", @"vertical"], @[@"Top and bottom", @"horizontal"]]] setting:SETTING_SPLIT_TYPE],
        [self row:@"First window size" detail:nil view:[self slider:SETTING_SPLIT_RATIO min:10 max:90] setting:SETTING_SPLIT_RATIO],
        [self row:@"Display" detail:nil view:[self popup:SETTING_ORIGIN_DISPLAY choices:@[@[@"Chosen by macOS", @"default"], @[@"Focused display", @"focused"], @[@"Display with the pointer", @"cursor"]]] setting:SETTING_ORIGIN_DISPLAY]
    ]];

    NSView *windows = [self section:@"All Windows" rows:@[
        [self row:@"Keep sizes balanced" detail:nil view:[self popup:SETTING_BALANCE choices:@[@[@"Off", @"off"], @[@"On", @"on"], @[@"Widths only", @"y-axis"], @[@"Heights only", @"x-axis"]]] setting:SETTING_BALANCE],
        [self row:@"Keep window tabs together" detail:nil view:[self toggle:SETTING_NATIVE_TABS] setting:SETTING_NATIVE_TABS],
        [self row:@"Keep zoom when the layout changes" detail:nil view:[self toggle:SETTING_ZOOM_PERSIST] setting:SETTING_ZOOM_PERSIST]
    ]];

    return [self vertical:@[new_windows, windows] spacing:20];
}

- (NSView *)appsPane
{
    app_rows = [self vertical:@[] spacing:0];
    return [self section:nil rows:@[app_rows]];
}

- (NSView *)mousePane
{
    NSArray *actions = @[@[@"Move window", @"move"], @[@"Resize window", @"resize"]];

    NSView *mouse_focus = [self section:nil rows:@[
        [self row:@"Focus follows mouse" detail:nil view:[self popup:SETTING_FOCUS_FOLLOWS_MOUSE choices:@[@[@"Off", @"off"], @[@"Focus", @"autofocus"], @[@"Focus and raise", @"autoraise"]]] setting:SETTING_FOCUS_FOLLOWS_MOUSE],
        [self row:@"Mouse follows focus" detail:@"Moves the pointer to the window that gets the focus" view:[self toggle:SETTING_MOUSE_FOLLOWS_FOCUS] setting:SETTING_MOUSE_FOLLOWS_FOCUS]
    ]];

    NSView *mouse_drag = [self section:@"Drag Windows" rows:@[
        [self row:@"Hold this key" detail:nil view:[self popup:SETTING_MOUSE_MODIFIER choices:@[@[@"fn", @"fn"], @[@"⌥ Option", @"alt"], @[@"⌘ Command", @"cmd"], @[@"⌃ Control", @"ctrl"], @[@"⇧ Shift", @"shift"]]] setting:SETTING_MOUSE_MODIFIER],
        [self row:@"Left button" detail:nil view:[self popup:SETTING_MOUSE_ACTION1 choices:actions] setting:SETTING_MOUSE_ACTION1],
        [self row:@"Right button" detail:nil view:[self popup:SETTING_MOUSE_ACTION2 choices:actions] setting:SETTING_MOUSE_ACTION2],
        [self row:@"Drop on a window" detail:nil view:[self popup:SETTING_MOUSE_DROP_ACTION choices:@[@[@"Swap windows", @"swap"], @[@"Stack windows", @"stack"]]] setting:SETTING_MOUSE_DROP_ACTION]
    ]];

    return [self vertical:@[mouse_focus, mouse_drag] spacing:20];
}

- (NSView *)shortcutsPane
{
    NSMutableArray *shortcut_sections = [NSMutableArray array];
    NSMutableArray *shortcut_rows = nil;
    for (int i = 0; i < array_count(shortcut_commands); ++i) {
        if (i == 0 || !string_equals(shortcut_commands[i].group, shortcut_commands[i - 1].group)) {
            if (shortcut_rows) [shortcut_sections addObject:[self section:@(shortcut_commands[i - 1].group) rows:shortcut_rows]];
            shortcut_rows = [NSMutableArray array];
        }

        ShortcutButton *button = [[[ShortcutButton alloc] initWithFrame:NSZeroRect] autorelease];
        button->index = i;
        [button setBezelStyle:NSBezelStylePush];
        button->owner = self;
        [button setTarget:button];
        [button setAction:@selector(toggleRecording:)];
        [button setAccessibilityLabel:@(shortcut_commands[i].title)];
        [[button widthAnchor] constraintEqualToConstant:120].active = YES;
        [button showShortcut];
        shortcut_button[i] = button;

        [shortcut_rows addObject:[self rowWithLeft:@[[NSTextField labelWithString:@(shortcut_commands[i].title)]] right:@[button]]];
    }
    [shortcut_sections addObject:[self section:@(shortcut_commands[array_count(shortcut_commands) - 1].group) rows:shortcut_rows]];

    NSButton *suggest = [NSButton buttonWithTitle:@"Use Suggested" target:self action:@selector(useSuggestedShortcuts:)];
    [suggest setToolTip:@"Replaces all shortcuts in this window"];
    NSButton *clear = [NSButton buttonWithTitle:@"Remove All" target:self action:@selector(removeShortcuts:)];
    NSTextField *shortcuts_text = [self smallLabel:@"Click a shortcut, then press the keys. If skhd has the same shortcut, skhd gets the keys." width:250];
    [shortcut_sections insertObject:[self card:@[[self rowWithLeft:@[shortcuts_text] right:@[suggest, clear]]]] atIndex:0];

    skhd_path = [self smallLabel:@"" width:280];
    NSStackView *skhd_text = [self vertical:@[[NSTextField labelWithString:@"You use skhd for shortcuts"], skhd_path] spacing:2];
    [skhd_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];
    skhd_show = [NSButton buttonWithTitle:@"" target:self action:@selector(toggleShortcuts:)];
    NSButton *skhd_edit = [NSButton buttonWithTitle:@"Edit" target:self action:@selector(editSkhdFile:)];
    [skhd_edit setAccessibilityLabel:@"Edit skhd file"];
    skhd_card = [self card:@[[self rowWithLeft:@[skhd_text] right:@[skhd_show, skhd_edit]]]];
    shortcuts_content = [self vertical:shortcut_sections spacing:20];

    return [self vertical:@[skhd_card, shortcuts_content] spacing:20];
}

- (NSView *)generalPane
{
    settings_path = [self smallLabel:@"" width:320];
    NSButton *settings_button = [NSButton buttonWithTitle:@"Open" target:self action:@selector(settingsFile:)];
    NSStackView *settings_text = [self vertical:@[[NSTextField labelWithString:@"Settings file"], settings_path] spacing:2];
    [settings_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];

    config_path = [self smallLabel:@"" width:250];
    config_button = [NSButton buttonWithTitle:@"" target:self action:@selector(configFile:)];
    config_move = [NSButton buttonWithTitle:@"Move…" target:self action:@selector(moveSettings:)];
    [config_move setToolTip:@"Move the plain settings and rules to config.toml"];
    NSStackView *config_text = [self vertical:@[[NSTextField labelWithString:@"Config file"], config_path] spacing:2];
    [config_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];

    updates_toggle = [[[NSSwitch alloc] initWithFrame:NSZeroRect] autorelease];
    [updates_toggle setControlSize:NSControlSizeSmall];
    [updates_toggle setTarget:self];
    [updates_toggle setAction:@selector(updatesChanged:)];
    [updates_toggle setAccessibilityLabel:@"Check for updates"];
    NSStackView *updates_text = [self vertical:@[[NSTextField labelWithString:@"Check for updates"], [self smallLabel:@"Asks GitHub for the latest version each day" width:330]] spacing:2];
    [updates_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];

    dock_toggle = [[[NSSwitch alloc] initWithFrame:NSZeroRect] autorelease];
    [dock_toggle setControlSize:NSControlSizeSmall];
    [dock_toggle setTarget:self];
    [dock_toggle setAction:@selector(dockChanged:)];
    [dock_toggle setAccessibilityLabel:@"Show in Dock"];

    return [self section:nil rows:@[
        [self row:@"Show menu bar icon" detail:@"If it is off, open Yabai from Applications to get here" view:[self toggle:SETTING_MENU_BAR_ICON] setting:SETTING_MENU_BAR_ICON],
        [self rowWithLeft:@[[NSTextField labelWithString:@"Show in Dock"]] right:@[dock_toggle]],
        [self rowWithLeft:@[updates_text] right:@[updates_toggle]],
        [self rowWithLeft:@[settings_text] right:@[settings_button]],
        [self rowWithLeft:@[config_text] right:@[config_move, config_button]]
    ]];
}

- (NSView *)advancedPane
{
    NSView *edges = [self section:@"Space at Each Edge" rows:@[
        [self row:@"Top"    detail:nil view:[self slider:SETTING_TOP_PADDING    min:0 max:200] setting:SETTING_TOP_PADDING],
        [self row:@"Bottom" detail:nil view:[self slider:SETTING_BOTTOM_PADDING min:0 max:200] setting:SETTING_BOTTOM_PADDING],
        [self row:@"Left"   detail:nil view:[self slider:SETTING_LEFT_PADDING   min:0 max:200] setting:SETTING_LEFT_PADDING],
        [self row:@"Right"  detail:nil view:[self slider:SETTING_RIGHT_PADDING  min:0 max:200] setting:SETTING_RIGHT_PADDING]
    ]];

    NSPopUpButton *bar = [self popup:SETTING_EXTERNAL_BAR choices:@[@[@"Off", @"off"], @[@"Main display", @"main"], @[@"All displays", @"all"]]];
    [bar setAction:@selector(externalBarChanged:)];
    NSMutableArray *bar_views = [NSMutableArray arrayWithObject:bar];
    for (int i = 0; i < 2; ++i) {
        bar_edge[i] = [NSTextField textFieldWithString:@"0"];
        [bar_edge[i] setAlignment:NSTextAlignmentRight];
        [bar_edge[i] setTarget:self];
        [bar_edge[i] setAction:@selector(externalBarChanged:)];
        [[bar_edge[i] cell] setSendsActionOnEndEditing:YES];
        [bar_edge[i] setAccessibilityLabel:i == 0 ? @"Space for the bar at the top" : @"Space for the bar at the bottom"];
        [bar_edge[i] setToolTip:i == 0 ? @"Space at the top" : @"Space at the bottom"];
        [[bar_edge[i] widthAnchor] constraintEqualToConstant:44].active = YES;
        [bar_views addObject:bar_edge[i]];
    }

    NSColorWell *color = [[[NSColorWell alloc] initWithFrame:NSZeroRect] autorelease];
    [color setColorWellStyle:NSColorWellStyleMinimal];
    [color setContinuous:NO];
    [color setTarget:self];
    [color setAction:@selector(colorChanged:)];
    [[color widthAnchor] constraintEqualToConstant:44].active = YES;
    [[color heightAnchor] constraintEqualToConstant:24].active = YES;
    control[SETTING_FEEDBACK_COLOR] = color;
    [[NSColorPanel sharedColorPanel] setShowsAlpha:YES];

    NSView *system = [self section:@"Displays and System" rows:@[
        [self row:@"Space for a custom bar" detail:@"Top and bottom, for example for SketchyBar" view:[NSStackView stackViewWithViews:bar_views] setting:SETTING_EXTERNAL_BAR],
        [self row:@"Order of displays" detail:nil view:[self popup:SETTING_DISPLAY_ORDER choices:@[@[@"Same as macOS", @"default"], @[@"Left to right", @"horizontal"], @[@"Top to bottom", @"vertical"]]] setting:SETTING_DISPLAY_ORDER],
        [self row:@"macOS menu bar opacity" detail:nil view:[self slider:SETTING_MENUBAR_OPACITY min:10 max:100] setting:SETTING_MENUBAR_OPACITY],
        [self row:@"Skip the space animation" detail:@"When you focus a window on another space" view:[self toggle:SETTING_SKIP_ANIMATION] setting:SETTING_SKIP_ANIMATION],
        [self row:@"Drop preview color" detail:nil view:color setting:SETTING_FEEDBACK_COLOR],
        [self row:@"Debug log" detail:@"Writes more details to the log in /tmp" view:[self toggle:SETTING_DEBUG_OUTPUT] setting:SETTING_DEBUG_OUTPUT]
    ]];

    NSArray *keys = @[@[@"Off", @"off"], @[@"⌃ Control", @"ctrl"], @[@"⌥ Option", @"alt"], @[@"⌘ Command", @"cmd"], @[@"⌃⌥", @"ctrl-alt"], @[@"⌃⌘", @"ctrl-cmd"], @[@"⌥⌘", @"alt-cmd"], @[@"⌃⌥⌘", @"ctrl-alt-cmd"]];
    NSView *overview = [self section:@"Space Overview" rows:@[
        [self row:@"Hold to show all spaces" detail:@"Then use the arrow or number keys, click a space or drag a window" view:[self popup:SETTING_OVERVIEW choices:keys] setting:SETTING_OVERVIEW],
        [self row:@"Spaces in one row" detail:nil view:[self slider:SETTING_GRID_COLUMNS min:1 max:SPACE_GRID_COLUMNS_MAX] setting:SETTING_GRID_COLUMNS]
    ]];

    return [self vertical:@[overview, edges, system] spacing:20];
}

- (void)createWindow
{
    // NOTE: The order is the order of the tabs.
    NSArray *panes = @[[self layoutPane], [self windowsPane], [self appsPane], [self mousePane], [self shortcutsPane], [self generalPane], [self advancedPane]];
    lock_banner = [self createLockBanner];
    error_banner = [self createErrorBanner];

    content = [self vertical:@[error_banner, lock_banner] spacing:20];
    for (int i = 0; i < array_count(settings_pane); ++i) {
        pane[i] = panes[i];
        [content addArrangedSubview:pane[i]];
    }
    [content setEdgeInsets:NSEdgeInsetsMake(12, SETTINGS_MARGIN, SETTINGS_MARGIN, SETTINGS_MARGIN)];
    [content setTranslatesAutoresizingMaskIntoConstraints:NO];

    SettingsDocument *document = [[[SettingsDocument alloc] initWithFrame:NSMakeRect(0, 0, SETTINGS_WIDTH, 600)] autorelease];
    [document setTranslatesAutoresizingMaskIntoConstraints:NO];
    [document addSubview:content];

    scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, SETTINGS_WIDTH, 600)] autorelease];
    [scroll setDrawsBackground:NO];
    [scroll setHasVerticalScroller:YES];
    [scroll setAutohidesScrollers:YES];
    [scroll setDocumentView:document];

    [NSLayoutConstraint activateConstraints:@[
        [[content topAnchor] constraintEqualToAnchor:[document topAnchor]],
        [[content bottomAnchor] constraintEqualToAnchor:[document bottomAnchor]],
        [[content leadingAnchor] constraintEqualToAnchor:[document leadingAnchor]],
        [[content trailingAnchor] constraintEqualToAnchor:[document trailingAnchor]],
        [[document widthAnchor] constraintEqualToConstant:SETTINGS_WIDTH],
        [[document topAnchor] constraintEqualToAnchor:[[scroll contentView] topAnchor]],
        [[document leadingAnchor] constraintEqualToAnchor:[[scroll contentView] leadingAnchor]]
    ]];

    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, SETTINGS_WIDTH, 600) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:YES];
    [window setReleasedWhenClosed:NO];
    [window setDelegate:self];
    [window setContentView:scroll];
    [window setCollectionBehavior:NSWindowCollectionBehaviorMoveToActiveSpace];

    NSToolbar *toolbar = [[[NSToolbar alloc] initWithIdentifier:@"Settings"] autorelease];
    [toolbar setDelegate:self];
    [toolbar setAllowsUserCustomization:NO];
    [toolbar setDisplayMode:NSToolbarDisplayModeIconAndLabel];
    [window setToolbar:toolbar];
    [window setToolbarStyle:NSWindowToolbarStylePreference];
    [self selectPane:0];
}

- (NSArray<NSToolbarItemIdentifier> *)paneIdentifiers
{
    NSMutableArray *result = [NSMutableArray array];
    for (int i = 0; i < array_count(settings_pane); ++i) [result addObject:@(settings_pane[i].title)];
    return result;
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar    { (void) toolbar; return [self paneIdentifiers]; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar    { (void) toolbar; return [self paneIdentifiers]; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarSelectableItemIdentifiers:(NSToolbar *)toolbar { (void) toolbar; return [self paneIdentifiers]; }

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSToolbarItemIdentifier)identifier willBeInsertedIntoToolbar:(BOOL)flag
{
    (void) toolbar;
    (void) flag;

    NSUInteger index = [[self paneIdentifiers] indexOfObject:identifier];
    if (index == NSNotFound) return nil;

    NSToolbarItem *item = [[[NSToolbarItem alloc] initWithItemIdentifier:identifier] autorelease];
    [item setLabel:identifier];
    [item setImage:[NSImage imageWithSystemSymbolName:@(settings_pane[index].symbol) accessibilityDescription:identifier]];
    [item setTag:index];
    [item setTarget:self];
    [item setAction:@selector(paneChanged:)];
    return item;
}

- (void)selectPane:(NSInteger)index
{
    for (int i = 0; i < array_count(settings_pane); ++i) [pane[i] setHidden:i != index];

    [[window toolbar] setSelectedItemIdentifier:@(settings_pane[index].title)];
    [window setTitle:@(settings_pane[index].title)];
}

- (void)paneChanged:(NSToolbarItem *)sender
{
    [self selectPane:[sender tag]];
    [window makeFirstResponder:nil];
    [self fitWindow];
}

//
// NOTE: The window is as high as its content, up to the height of the screen. Keep the top edge in place.
//

- (void)fitWindow
{
    [content layoutSubtreeIfNeeded];

    NSScreen *screen = [window screen] ? [window screen] : [NSScreen mainScreen];
    CGFloat height = MIN([content fittingSize].height, [screen visibleFrame].size.height - 80);
    NSRect frame = [window frameRectForContentRect:NSMakeRect(0, 0, SETTINGS_WIDTH, height)];
    frame.origin = NSMakePoint([window frame].origin.x, NSMaxY([window frame]) - frame.size.height);
    [window setFrame:frame display:YES];
}

- (NSImage *)iconForApp:(NSString *)name
{
    for (NSRunningApplication *application in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if ([[application localizedName] isEqualToString:name] && [application icon]) return [application icon];
    }

    for (NSString *folder in @[@"/Applications", @"/System/Applications", @"/System/Applications/Utilities"]) {
        NSString *path = [NSString stringWithFormat:@"%@/%@.app", folder, name];
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) return [[NSWorkspace sharedWorkspace] iconForFile:path];
    }

    return [NSImage imageWithSystemSymbolName:@"app.dashed" accessibilityDescription:nil];
}

- (NSPopUpButton *)appPopup:(NSString *)app action:(SEL)action label:(NSString *)label
{
    NSPopUpButton *popup = [[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO] autorelease];
    [popup setBordered:NO];
    [popup setTarget:self];
    [popup setAction:action];
    [popup setIdentifier:app];
    [popup setAccessibilityLabel:[NSString stringWithFormat:label, app]];
    return popup;
}

- (NSString *)titleForSpace:(NSDictionary *)space
{
    bool has_more_displays = [[[spaces lastObject] objectForKey:@"display"] intValue] > 1;
    if (!has_more_displays) return [NSString stringWithFormat:@"Space %@", space[@"index"]];
    return [NSString stringWithFormat:@"Space %@, Display %@", space[@"index"], space[@"display"]];
}

- (void)loadAppRows
{
    for (NSView *view in [[[app_rows views] copy] autorelease]) {
        [app_rows removeView:view];
    }

    for (NSString *name in [[apps allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        NSDictionary *entry = apps[name];

        NSImageView *icon = [NSImageView imageViewWithImage:[self iconForApp:name]];
        [[icon widthAnchor] constraintEqualToConstant:22].active = YES;
        [[icon heightAnchor] constraintEqualToConstant:22].active = YES;

        NSPopUpButton *space_choice = [self appPopup:name action:@selector(appSpaceChanged:) label:@"Space for %@"];
        [space_choice addItemWithTitle:@"Any space"];
        NSNumber *space_number = entry[APP_RULE_SPACE];
        bool found = false;
        for (NSDictionary *space in spaces) {
            [space_choice addItemWithTitle:[self titleForSpace:space]];
            [[space_choice lastItem] setRepresentedObject:space[@"index"]];
            if ([space[@"index"] isEqual:space_number]) {
                [space_choice selectItem:[space_choice lastItem]];
                found = true;
            }
        }
        if (space_number && !found) {
            [space_choice addItemWithTitle:[NSString stringWithFormat:@"Space %@, not connected", space_number]];
            [[space_choice lastItem] setRepresentedObject:space_number];
            [space_choice selectItem:[space_choice lastItem]];
        }

        NSPopUpButton *tile_choice = [self appPopup:name action:@selector(appTilingChanged:) label:@"Tiling for %@"];
        [tile_choice addItemWithTitle:@"Tile"];
        [tile_choice addItemWithTitle:@"Never tile"];
        [tile_choice selectItemAtIndex:[entry[APP_RULE_NEVER_TILE] boolValue] ? 1 : 0];

        NSButton *remove = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"minus.circle.fill" accessibilityDescription:[@"Remove " stringByAppendingString:name]] target:self action:@selector(removeApp:)];
        [remove setBordered:NO];
        [remove setContentTintColor:[NSColor tertiaryLabelColor]];
        [remove setIdentifier:name];

        NSTextField *label = [NSTextField labelWithString:name];
        [label setLineBreakMode:NSLineBreakByTruncatingTail];
        [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

        [app_rows addArrangedSubview:[self rowWithLeft:@[icon, label] right:@[space_choice, tile_choice, remove]]];
        [app_rows addArrangedSubview:[self separator]];
    }

    NSTextField *hint = [self smallLabel:@"Choose the space where the new windows of an app open, or keep an app out of the layout" width:330];
    NSButton *add = [NSButton buttonWithTitle:@"Add App…" target:self action:@selector(chooseApp:)];
    [app_rows addArrangedSubview:[self rowWithLeft:@[hint] right:@[add]]];
}

- (void)appSpaceChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:apps[[sender identifier]]];
    entry[APP_RULE_SPACE] = [[sender selectedItem] representedObject];
    settings_file_set_app([sender identifier], entry);
}

- (void)appTilingChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:apps[[sender identifier]]];
    entry[APP_RULE_NEVER_TILE] = [sender indexOfSelectedItem] == 1 ? @YES : nil;
    settings_file_set_app([sender identifier], entry);
}

- (void)removeApp:(NSButton *)sender
{
    settings_file_set_app([sender identifier], nil);
}

- (void)showShortcuts
{
    for (int i = 0; i < array_count(shortcut_commands); ++i) [shortcut_button[i] showShortcut];
}

//
// NOTE: The shortcuts of skhd are in its own file. Hide the list, so that the user does not have shortcuts
// in two places. Show it if it has shortcuts already.
//

- (void)loadSkhd
{
    bool has_skhd = shortcuts_is_skhd_running();
    bool has_shortcuts = shortcuts_count() > 0;
    NSString *path = shortcuts_skhd_file();

    [skhd_card setHidden:!has_skhd];
    [skhd_path setStringValue:path ? [path stringByAbbreviatingWithTildeInPath] : @"It has no file with shortcuts"];
    [skhd_show setTitle:show_shortcuts ? @"Hide Yabai Shortcuts" : @"Show Yabai Shortcuts"];
    [skhd_show setHidden:has_shortcuts];
    [shortcuts_content setHidden:has_skhd && !has_shortcuts && !show_shortcuts];
}

- (void)toggleShortcuts:(id)sender
{
    (void) sender;
    show_shortcuts = !show_shortcuts;
    [self loadSkhd];
    [self fitWindow];
}

- (void)editSkhdFile:(id)sender
{
    (void) sender;
    NSString *path = shortcuts_skhd_file();
    if (path) {
        app_open_in_editor([path fileSystemRepresentation]);
    } else {
        NSBeep();
    }
}

- (void)useSuggestedShortcuts:(id)sender
{
    (void) sender;
    shortcuts_use_suggestions();
    [self showShortcuts];
}

- (void)removeShortcuts:(id)sender
{
    (void) sender;
    shortcuts_clear();
    [self showShortcuts];
}

- (bool)hasOwnSettings:(NSDictionary *)space
{
    return space && settings_file_space_has_values([space[@"index"] intValue]);
}

- (void)loadSpacePopup
{
    [space_popup removeAllItems];
    [space_popup addItemWithTitle:@"All spaces"];
    [[space_popup menu] addItem:[NSMenuItem separatorItem]];

    NSMenuItem *selected = nil;
    for (NSDictionary *space in spaces) {
        NSString *title = [self titleForSpace:space];
        if ([self hasOwnSettings:space]) title = [title stringByAppendingString:@" (own settings)"];

        NSMenuItem *menu_item = [[[NSMenuItem alloc] initWithTitle:title action:NULL keyEquivalent:@""] autorelease];
        [menu_item setRepresentedObject:space[@"uuid"]];
        [[space_popup menu] addItem:menu_item];
        if ([space[@"uuid"] isEqual:selected_space]) selected = menu_item;
    }

    if (selected) {
        [space_popup selectItem:selected];
    } else {
        [selected_space release];
        selected_space = nil;
        [space_popup selectItemAtIndex:0];
    }

    [space_reset setHidden:![self hasOwnSettings:space_list_find(spaces, selected_space)]];
}

- (void)spaceSelected:(NSPopUpButton *)sender
{
    [selected_space release];
    selected_space = [[[sender selectedItem] representedObject] copy];
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (void)resetSpace:(id)sender
{
    (void) sender;
    NSDictionary *space = space_list_find(spaces, selected_space);
    if (!space) return;

    if (!settings_file_reset_space([space[@"index"] intValue])) return;
    settings_post_object(SETTINGS_ACTION_RESET_SPACE, @{ @"space": selected_space, @"index": space[@"index"] });
}

- (void)show
{
    if (!window) [self createWindow];
    if (![window isVisible]) [window center];

    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];

    // NOTE: The focus ring of the first layout looks like a selection. The Tab key still moves the focus.
    [window makeFirstResponder:nil];
}

//
// NOTE: The shortcuts are off while the user records one. Stop the recording when the user leaves the
// window or closes it, or the shortcuts stay off.
//

- (void)windowDidResignKey:(NSNotification *)notification
{
    (void) notification;
    for (int i = 0; i < array_count(shortcut_commands); ++i) [shortcut_button[i] setRecording:false];
}

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    (void) notification;
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (bool)isForSelectedSpace:(int)setting
{
    return selected_space && (setting == SETTING_ALL_EDGES || space_settings_has(setting));
}

//
// NOTE: One space can have its own commands in the config file. A setting has no lock if the settings file can
// have its command. The command moves when the user changes the setting.
//

- (void)loadControl:(uint32_t)set_at_start space:(NSDictionary *)space
{
    NSString *config_text = config_file_read();
    NSString *movable_text = settings_file_error() ? nil : config_text;
    const char *text = [config_text UTF8String];

    uint32_t for_space = 0;
    uint32_t for_all = 0;
    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (space && space_settings_has(i)) for_space |= 1u << i;
        else                                for_all   |= 1u << i;
    }

    locked = settings_locked(text, NULL, for_all, set_at_start) & ~settings_file_movable_settings(movable_text, 0);
    if (space) {
        int index = [space[@"index"] intValue];
        uint32_t locked_for_space = settings_locked(text, [[space[@"index"] stringValue] UTF8String], for_space, [space[@"set_at_start"] unsignedIntValue]);
        locked |= locked_for_space & ~settings_file_movable_settings(movable_text, index);
    }
}

- (void)loadValues:(NSDictionary *)new_values setAtStart:(uint32_t)set_at_start apps:(NSDictionary *)new_apps spaces:(NSArray *)new_spaces
{
    bool apps_changed = !apps || ![apps isEqual:new_apps] || ![spaces isEqual:new_spaces];

    [apps release];
    apps = [new_apps retain];
    [spaces release];
    spaces = [new_spaces retain];
    [values release];
    values = [new_values retain];

    if (!window) return;
    [self loadSpacePopup];

    // NOTE: One space can have its own values. The window shows them in place of the values for all spaces.
    NSDictionary *space = space_list_find(spaces, selected_space);
    NSMutableDictionary *shown_values = [[values mutableCopy] autorelease];
    if (space) [shown_values addEntriesFromDictionary:space[@"values"]];

    [self loadControl:set_at_start space:space];
    [self showValues:shown_values];
    [self showConfigFile];
    [self loadSkhd];
    if (apps_changed) [self loadAppRows];
    [self fitWindow];
}

- (void)showValues:(NSDictionary *)shown_values
{
    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = shown_values[@(i)];
        bool is_locked = locked & (1u << i);

        if (i == SETTING_EXTERNAL_BAR) {
            [self loadExternalBar:value enabled:!is_locked];
        } else if (i == SETTING_FEEDBACK_COLOR) {
            [self loadColor:value];
        } else if ([control[i] isKindOfClass:[NSPopUpButton class]]) {
            NSPopUpButton *popup = (NSPopUpButton *) control[i];
            [popup selectItemAtIndex:[popup indexOfItemWithRepresentedObject:value]];
        } else if ([control[i] isKindOfClass:[NSSwitch class]]) {
            [(NSSwitch *) control[i] setState:[value isEqualToString:@"off"] ? NSControlStateValueOff : NSControlStateValueOn];
        } else {
            int number_value = settings_number_from_value(i, [value UTF8String]);
            [control[i] setIntValue:number_value];
            [self showNumber:number_value for:i];
        }

        [control[i] setEnabled:!is_locked];
        [lock[i] setHidden:!is_locked];
    }

    uint32_t edges_mask = (1u << SETTING_TOP_PADDING) | (1u << SETTING_BOTTOM_PADDING) | (1u << SETTING_LEFT_PADDING) | (1u << SETTING_RIGHT_PADDING);
    bool is_same_edge = true;
    for (int i = SETTING_BOTTOM_PADDING; i <= SETTING_RIGHT_PADDING; ++i) {
        if (![shown_values[@(i)] isEqualToString:shown_values[@(SETTING_TOP_PADDING)]]) is_same_edge = false;
    }

    [control[SETTING_ALL_EDGES] setIntValue:[shown_values[@(SETTING_TOP_PADDING)] intValue]];
    [number[SETTING_ALL_EDGES] setStringValue:is_same_edge ? shown_values[@(SETTING_TOP_PADDING)] : @"Mixed"];
    [control[SETTING_ALL_EDGES] setEnabled:!(locked & edges_mask)];
    [lock[SETTING_ALL_EDGES] setHidden:!(locked & edges_mask)];

    // NOTE: The title of the pictures is necessary only for the lock.
    [[lock[SETTING_LAYOUT] superview] setHidden:!(locked & (1u << SETTING_LAYOUT))];

    for (int i = 0; i < LAYOUT_COUNT; ++i) {
        [tile[i] setState:[tile[i]->layout isEqualToString:shown_values[@(SETTING_LAYOUT)]] ? NSControlStateValueOn : NSControlStateValueOff];
        [tile[i] setEnabled:!(locked & (1u << SETTING_LAYOUT))];
    }
    [self updateTiles];

    // NOTE: The size is the same for all spaces.
    if (selected_space) {
        [control[SETTING_COLUMN_WIDTH] setEnabled:NO];
        [control[SETTING_CENTERED_HEIGHT] setEnabled:NO];
    }

    [dock_toggle setState:menu_bar_is_in_dock() ? NSControlStateValueOn : NSControlStateValueOff];
    [updates_toggle setState:updates_is_enabled() ? NSControlStateValueOn : NSControlStateValueOff];
}

//
// NOTE: For example "3 settings and 1 rule".
//

static NSString *settings_window_movable_text(struct settings_file_movable movable)
{
    NSMutableArray *parts = [NSMutableArray array];
    if (movable.settings) [parts addObject:[NSString stringWithFormat:@"%d %s", movable.settings, movable.settings == 1 ? "setting" : "settings"]];
    if (movable.rules)    [parts addObject:[NSString stringWithFormat:@"%d %s", movable.rules, movable.rules == 1 ? "rule" : "rules"]];
    return [parts componentsJoinedByString:@" and "];
}

static struct settings_file_movable settings_window_movable(void)
{
    return settings_file_count_movable(settings_file_error() ? nil : config_file_read());
}

//
// NOTE: The row of the config file has a button while the config file has something to move.
//

- (void)showConfigFile
{
    bool has_config_file = config_file_exists();
    NSString *error = settings_file_error();
    struct settings_file_movable movable = settings_window_movable();
    bool can_move = movable.settings || movable.rules;

    [lock_banner setHidden:locked == 0];
    [error_banner setHidden:!error];
    [config_move setHidden:!can_move];
    if (error) [error_text setStringValue:[NSString stringWithFormat:@"This window cannot save a change, because config.toml has an error. %@.", error]];

    NSString *config_text = has_config_file ? config_file_display_path() : @"A script for signals, conditions and other commands";
    if (can_move) config_text = [config_text stringByAppendingFormat:@"\nHas %@ that config.toml can have", settings_window_movable_text(movable)];

    [settings_path setStringValue:settings_file_display_path()];
    [config_path setStringValue:config_text];
    [config_button setTitle:has_config_file ? @"Edit" : @"Create…"];
}

- (void)updateTiles
{
    for (int i = 0; i < LAYOUT_COUNT; ++i) {
        tile[i]->is_centered = [(NSSwitch *) control[SETTING_CENTERED] state] == NSControlStateValueOn;
        tile[i]->height_percent = [control[SETTING_CENTERED_HEIGHT] intValue];
        tile[i]->gap = [control[SETTING_GAP] intValue];
        tile[i]->padding = [control[SETTING_ALL_EDGES] intValue];
        [tile[i] setNeedsDisplay:YES];
    }
}

//
// NOTE: A value goes into the settings file, and then to the event loop thread.
//

- (void)save:(NSString *)value for:(enum setting)setting
{
    [self save:@{ @(setting): value }];
}

- (void)save:(NSDictionary *)new_values
{
    NSDictionary *space = space_list_find(spaces, selected_space);
    NSMutableDictionary *for_all = [NSMutableDictionary dictionary];
    NSMutableDictionary *for_space = [NSMutableDictionary dictionary];

    for (NSNumber *key in new_values) {
        bool is_for_space = space && [self isForSelectedSpace:[key intValue]];
        if (is_for_space) for_space[key] = new_values[key];
        else              for_all[key] = new_values[key];
    }

    // NOTE: One write for all values of a table. If the settings file cannot write, it loads the old values into the
    // window. A command of the config file for one of the settings moves to the settings file with this write.
    if ([for_all count] && !settings_file_set(for_all)) [for_all removeAllObjects];
    if ([for_space count] && !settings_file_set_space([space[@"index"] intValue], for_space)) [for_space removeAllObjects];

    for (NSNumber *key in for_all)   settings_post_object(SETTINGS_ACTION_CHANGE, @{ @"setting": key, @"value": for_all[key] });
    for (NSNumber *key in for_space) settings_post_object(SETTINGS_ACTION_SET_SPACE, @{ @"space": selected_space, @"index": space[@"index"], @"setting": key, @"value": for_space[key] });
}

- (void)layoutChanged:(LayoutTile *)sender
{
    [self updateTiles];
    [self save:sender->layout for:SETTING_LAYOUT];
}

- (void)popupChanged:(NSPopUpButton *)sender
{
    [self save:[[sender selectedItem] representedObject] for:(enum setting) [sender tag]];
}

- (void)toggleChanged:(NSSwitch *)sender
{
    [self updateTiles];
    [self save:[sender state] == NSControlStateValueOn ? @"on" : @"off" for:(enum setting) [sender tag]];
}

- (void)dockChanged:(NSSwitch *)sender
{
    menu_bar_set_in_dock([sender state] == NSControlStateValueOn);
}

- (void)updatesChanged:(NSSwitch *)sender
{
    updates_set_enabled([sender state] == NSControlStateValueOn);
}

- (void)sliderChanged:(NSSlider *)sender
{
    // NOTE: A step of 50 is enough for the width of a column.
    int number_value = [sender tag] == SETTING_COLUMN_WIDTH ? (([sender intValue] + 25) / 50) * 50 : [sender intValue];
    char value[SETTINGS_MAX_VALUE];
    settings_value_from_number((enum setting) [sender tag], number_value, value, sizeof(value));
    [self showNumber:number_value for:(enum setting) [sender tag]];
    [self updateTiles];

    // NOTE: A change moves all windows. Wait until the user releases the slider.
    if ([[NSApp currentEvent] type] == NSEventTypeLeftMouseDragged || [[NSApp currentEvent] type] == NSEventTypeLeftMouseDown) return;

    if ([sender tag] == SETTING_ALL_EDGES) {
        [self save:@{ @(SETTING_TOP_PADDING): @(value), @(SETTING_BOTTOM_PADDING): @(value), @(SETTING_LEFT_PADDING): @(value), @(SETTING_RIGHT_PADDING): @(value) }];
    } else {
        [self save:@(value) for:(enum setting) [sender tag]];
    }
}

- (void)showNumber:(int)value for:(enum setting)setting
{
    [number[setting] setStringValue:[NSString stringWithFormat:settings_is_fraction(setting) ? @"%d%%" : @"%d", value]];
}

//
// NOTE: The value is the displays, the space at the top and the space at the bottom, for example "all:40:0".
//

- (void)externalBarChanged:(id)sender
{
    (void) sender;
    NSString *displays = [[(NSPopUpButton *) control[SETTING_EXTERNAL_BAR] selectedItem] representedObject];
    NSString *value = [NSString stringWithFormat:@"%@:%d:%d", displays, max(0, [bar_edge[0] intValue]), max(0, [bar_edge[1] intValue])];
    if (![value isEqualToString:values[@(SETTING_EXTERNAL_BAR)]]) [self save:value for:SETTING_EXTERNAL_BAR];
}

- (void)loadExternalBar:(NSString *)value enabled:(bool)enabled
{
    NSArray *parts = [value componentsSeparatedByString:@":"];
    if ([parts count] != 3) return;

    NSPopUpButton *popup = (NSPopUpButton *) control[SETTING_EXTERNAL_BAR];
    [popup selectItemAtIndex:[popup indexOfItemWithRepresentedObject:parts[0]]];
    for (int i = 0; i < 2; ++i) {
        [bar_edge[i] setStringValue:parts[i + 1]];
        [bar_edge[i] setEnabled:enabled];
    }
}

- (void)colorChanged:(NSColorWell *)sender
{
    NSColor *color = [[sender color] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    if (!color) return;

    // NOTE: yabai does not accept a color with the value zero.
    uint32_t alpha = max(1, (int)([color alphaComponent] * 255.0 + 0.5));
    uint32_t red   = [color redComponent]   * 255.0 + 0.5;
    uint32_t green = [color greenComponent] * 255.0 + 0.5;
    uint32_t blue  = [color blueComponent]  * 255.0 + 0.5;
    [self save:[NSString stringWithFormat:@"0x%02x%02x%02x%02x", alpha, red & 0xff, green & 0xff, blue & 0xff] for:SETTING_FEEDBACK_COLOR];
}

- (void)loadColor:(NSString *)value
{
    uint32_t color = strtoul([value UTF8String], NULL, 16);
    [(NSColorWell *) control[SETTING_FEEDBACK_COLOR] setColor:[NSColor colorWithSRGBRed:((color >> 16) & 0xff) / 255.0
                                                                                  green:((color >>  8) & 0xff) / 255.0
                                                                                   blue:((color >>  0) & 0xff) / 255.0
                                                                                  alpha:((color >> 24) & 0xff) / 255.0]];
}

- (void)chooseApp:(NSButton *)sender
{
    NSMutableSet *names = [NSMutableSet set];
    for (NSRunningApplication *application in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if ([application activationPolicy] != NSApplicationActivationPolicyRegular) continue;
        NSString *name = [application localizedName];
        if (name && !apps[name]) [names addObject:name];
    }

    NSMenu *menu = [[[NSMenu alloc] init] autorelease];
    for (NSString *name in [[names allObjects] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        [[menu addItemWithTitle:name action:@selector(addApp:) keyEquivalent:@""] setTarget:self];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSMaxY([sender bounds])) inView:sender];
}

- (void)addApp:(NSMenuItem *)sender
{
    settings_file_set_app([sender title], @{});
}

- (void)configFile:(id)sender
{
    (void) sender;
    if (!config_file_exists() && !config_file_create()) return;

    config_file_open();
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (void)settingsFile:(id)sender
{
    (void) sender;
    settings_file_open();
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (void)moveSettings:(id)sender
{
    (void) sender;
    settings_ask_to_move();
}

@end

void settings_show(void)
{
    if (!g_settings) g_settings = [[Settings alloc] init];
    [g_settings show];
}

//
// NOTE: The General pane has the row of the config file with the Move button.
//

void settings_show_general(void)
{
    settings_show();
    for (int i = 0; i < array_count(settings_pane); ++i) {
        if (string_equals(settings_pane[i].title, "General")) [g_settings selectPane:i];
    }
    [g_settings fitWindow];
}

//
// NOTE: The title of the menu item, for example "Move 3 Settings and 1 Rule to config.toml…".
//

NSString *settings_move_title(void)
{
    struct settings_file_movable movable = settings_window_movable();
    if (!movable.settings && !movable.rules) return nil;
    NSString *text = [[settings_window_movable_text(movable) capitalizedString] stringByReplacingOccurrencesOfString:@" And " withString:@" and "];
    return [NSString stringWithFormat:@"Move %@ to config.toml…", text];
}

//
// NOTE: Without the notice, a user with a config file from an older version learns about the settings file
// only in the settings window. The notice shows one time.
//

void settings_notify_move(void)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    struct settings_file_movable movable = settings_window_movable();
    if ((!movable.settings && !movable.rules) || [defaults boolForKey:SETTINGS_MOVE_NOTICE_KEY]) return;

    [defaults setBool:YES forKey:SETTINGS_MOVE_NOTICE_KEY];
    NSString *text = [NSString stringWithFormat:@"Your config file has %@ that config.toml can have. Click to see them in the settings.", settings_window_movable_text(movable)];
    notify_deliver(@"Settings", text, NOTIFY_ACTION_SETTINGS);
}

void settings_ask_to_move(void)
{
    struct settings_file_movable movable = settings_window_movable();
    if (!movable.settings && !movable.rules) return;

    NSAlert *alert = [[[NSAlert alloc] init] autorelease];
    [alert setMessageText:[NSString stringWithFormat:@"Move %@ from your config file to config.toml?", settings_window_movable_text(movable)]];
    [alert setInformativeText:@"The settings window can then change them. Yabai keeps a copy of the config file with the extension .bak. Lines with variables or conditions stay in the config file."];
    [alert addButtonWithTitle:@"Move"];
    [alert addButtonWithTitle:@"Cancel"];

    // NOTE: yabai is not in the Dock, so the user cannot find a message that is behind a window.
    [[alert window] setLevel:NSFloatingWindowLevel];
    [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    settings_file_move_from_config_file();
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

void settings_bring_to_front(void)
{
    if (!g_settings || ![g_settings->window isVisible]) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        [NSApp activateIgnoringOtherApps:YES];
        [g_settings->window makeKeyAndOrderFront:nil];
    });
}

//
// NOTE: Without a settings file or a config file, yabai does not tile windows. Show a new user where to turn it on.
//

void settings_show_at_first_start(void)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (config_file_exists() || settings_file_exists() || [defaults boolForKey:SETTINGS_SHOWN_KEY]) return;

    [defaults setBool:YES forKey:SETTINGS_SHOWN_KEY];
    settings_show();
}

void settings_window_load(NSDictionary *values, uint32_t set_at_start, NSDictionary *apps, NSArray *spaces)
{
    [g_settings loadValues:values setAtStart:set_at_start apps:apps spaces:spaces];
}
