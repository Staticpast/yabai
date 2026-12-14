#define SETTINGS_SAVED_KEY @"Settings"
#define SETTINGS_SHOWN_KEY @"SettingsShown"

//
// NOTE: Some settings change more than one config command. The first command gives the value that the window shows.
//

static const struct { const char *command; enum setting setting; } settings_command[] =
{
    { "layout",              SETTING_LAYOUT },
    { "window_gap",          SETTING_GAP },
    { "top_padding",         SETTING_PADDING },
    { "bottom_padding",      SETTING_PADDING },
    { "left_padding",        SETTING_PADDING },
    { "right_padding",       SETTING_PADDING },
    { "centered_layout",     SETTING_CENTERED },
    { "centered_column_width", SETTING_COLUMN_WIDTH },
    { "window_placement",    SETTING_PLACEMENT },
    { "auto_balance",        SETTING_BALANCE },
    { "focus_follows_mouse", SETTING_FOCUS_FOLLOWS_MOUSE },
    { "window_native_tabs",  SETTING_NATIVE_TABS },
    { "menu_bar_icon",       SETTING_MENU_BAR_ICON }
};

//
// NOTE: Functions without AppKit or window server calls. The tests use them.
//

static const char *settings_command_for(enum setting setting)
{
    for (int i = 0; i < array_count(settings_command); ++i) {
        if (settings_command[i].setting == setting) return settings_command[i].command;
    }

    return "";
}

//
// NOTE: Returns a bit for each setting that a message changes. A message is a list of strings, and an
// empty string ends it. A command without a value is a query.
//

static uint32_t settings_changed_by_message(const char *message)
{
    uint32_t result = 0;

    if (!string_equals(message, "config")) return 0;
    message += strlen(message) + 1;

    // NOTE: The window shows the global values. A value for one space does not change them.
    if (string_equals(message, "--space")) return 0;

    while (*message) {
        const char *command = message;
        const char *value = command + strlen(command) + 1;
        if (!*value) break;

        for (int i = 0; i < array_count(settings_command); ++i) {
            if (string_equals(command, settings_command[i].command)) result |= 1u << settings_command[i].setting;
        }

        message = value + strlen(value) + 1;
    }

    return result;
}

static bool settings_config_message(const char *command, const char *value, char *buffer, int size)
{
    int length = strlen("config") + 1 + strlen(command) + 1 + strlen(value) + 1 + 1;
    if (length > size) return false;

    memset(buffer, 0, size);
    char *cursor = buffer;
    cursor = stpcpy(cursor, "config") + 1;
    cursor = stpcpy(cursor, command) + 1;
    stpcpy(cursor, value);
    return true;
}

//
// NOTE: The config file is a shell script, so the window changes only a value that is safe to change:
//
//          1. The command starts at the first column, so it is not in a condition or a loop.
//          2. The command has only plain words. It has no variables, quotes or other commands.
//          3. The option is in the file one time.
//
//       A command can use a backslash to continue on the next line.
//

static inline bool settings_is_word_char(char c)
{
    return isalnum((unsigned char) c) || c == '_' || c == '-' || c == '.';
}

static bool settings_find_in_config(const char *text, const char *option, int *offset, int *length)
{
    int option_count = 0;
    int option_length = strlen(option);
    bool found = false;

    // NOTE: The file can be a script for another program.
    if (strncmp(text, "#!", 2) == 0) {
        int end = strcspn(text, "\n");
        if (end < 4 || strncmp(text + end - 2, "sh", 2) != 0) return false;
    }

    for (const char *line = text; *line;) {
        bool is_simple = strncmp(line, "yabai", 5) == 0;
        bool is_option_next = false;
        bool found_in_line = false;
        int word_count = 0;
        const char *c = line;

        while (*c && *c != '\n') {
            if (c[0] == '\\' && c[1] == '\n') { c += 2; continue; }
            if (*c == ' ' || *c == '\t')        { c += 1; continue; }

            if (*c == '#' && (c == line || c[-1] == ' ' || c[-1] == '\t')) {
                c += strcspn(c, "\n");
                break;
            }

            if (!settings_is_word_char(*c)) {
                if (*c != ':') is_simple = false;
                c += 1;
                continue;
            }

            const char *word = c;
            while (settings_is_word_char(*c)) ++c;
            int size = c - word;

            bool is_option = size == option_length && strncmp(word, option, size) == 0;
            if (is_option) ++option_count;

            if (word_count == 0 && !(size == 5 && strncmp(word, "yabai", 5) == 0))  is_simple = false;
            if (word_count == 1 && !(size == 2 && strncmp(word, "-m", 2) == 0))     is_simple = false;
            if (word_count == 2 && !(size == 6 && strncmp(word, "config", 6) == 0)) is_simple = false;
            if (word_count == 3 && *word == '-')                                    is_simple = false;

            // NOTE: The words after "config" are pairs of an option and a value.
            if (is_option_next) {
                *offset = word - text;
                *length = size;
                is_option_next = false;
                found_in_line = true;
            } else if (is_option && word_count >= 3 && word_count % 2 == 1) {
                is_option_next = true;
            }

            ++word_count;
        }

        if (found_in_line && !is_simple) return false;
        if (found_in_line) found = true;
        line = *c ? c + 1 : c;
    }

    return found && option_count == 1;
}

//
// NOTE: Returns a new text, or NULL if the value is not safe to change. Free the result.
//

static char *settings_edit_config(const char *text, enum setting setting, const char *value)
{
    char *result = strdup(text);

    for (int i = 0; result && i < array_count(settings_command); ++i) {
        if (settings_command[i].setting != setting) continue;

        int offset, length;
        char *next = NULL;
        if (settings_find_in_config(result, settings_command[i].command, &offset, &length)) {
            if (asprintf(&next, "%.*s%s%s", offset, result, value, result + offset + length) < 0) next = NULL;
        }

        free(result);
        result = next;
    }

    return result;
}

//
// NOTE: Main thread.
//

static NSString *settings_read_config_file(void)
{
    if (!settings_has_config_file()) return nil;
    return [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:g_config_file] encoding:NSUTF8StringEncoding error:nil];
}

static bool settings_can_edit_config_file(NSString *text, enum setting setting)
{
    char *result = text ? settings_edit_config([text UTF8String], setting, "x") : NULL;
    free(result);
    return result != NULL;
}

//
// NOTE: Replaces the file with a rename, so that the file is never incomplete. The file can be a link
// into a repository. Change the target and keep the link.
//

static bool settings_write_config_file(const char *text)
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

static void settings_post_change(enum setting setting, NSString *value)
{
    struct settings_change *change = malloc(sizeof(struct settings_change));
    change->setting = setting;
    snprintf(change->value, sizeof(change->value), "%s", [value UTF8String]);
    event_loop_post(&g_event_loop, SETTINGS_ACTION, change, SETTINGS_ACTION_CHANGE);
}

static void settings_post_never_tile(NSString *app)
{
    event_loop_post(&g_event_loop, SETTINGS_ACTION, string_copy((char *) [app UTF8String]), SETTINGS_ACTION_TOGGLE_NEVER_TILE);
}

#define SETTINGS_WIDTH      480
#define SETTINGS_MARGIN     20
#define SETTINGS_CARD_WIDTH (SETTINGS_WIDTH - 2 * SETTINGS_MARGIN)

static const struct { const char *title; const char *symbol; } settings_pane[] =
{
    { "Layout",  "rectangle.split.2x1" },
    { "Windows", "macwindow.on.rectangle" },
    { "General", "gearshape" }
};

//
// NOTE: A picture of a layout. It is a radio button, so the keyboard and VoiceOver work as usual.
//

@interface LayoutTile : NSButton
{
@public
    NSString *layout;
    int gap;
    int padding;
    bool is_centered;
}
@end

@implementation LayoutTile
- (void)dealloc
{
    [layout release];
    [super dealloc];
}

- (NSSize)intrinsicContentSize
{
    return NSMakeSize(128, 104);
}

- (NSRect)pictureRect
{
    return NSMakeRect(4, 4, [self bounds].size.width - 8, 72);
}

- (NSRect)focusRingMaskBounds
{
    return [self pictureRect];
}

- (void)drawFocusRingMask
{
    [[NSBezierPath bezierPathWithRoundedRect:[self pictureRect] xRadius:9 yRadius:9] fill];
}

- (void)drawWindow:(NSRect)rect front:(bool)front
{
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:3 yRadius:3];
    [[NSColor colorWithWhite:1 alpha:front ? 0.95 : 0.6] setFill];
    [path fill];

    if (!front) return;
    [[NSColor colorWithWhite:0 alpha:0.22] setFill];
    for (int i = 0; i < 3; ++i) {
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(rect.origin.x + 4 + i * 5, rect.origin.y + 4, 3, 3)] fill];
    }
}

- (void)drawRect:(NSRect)dirty_rect
{
    (void) dirty_rect;

    bool is_selected = [self state] == NSControlStateValueOn;
    NSRect picture = [self pictureRect];
    CGFloat alpha = [self isEnabled] ? 1.0 : 0.45;

    CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
    CGContextSaveGState(context);
    CGContextSetAlpha(context, alpha);
    CGContextBeginTransparencyLayer(context, NULL);

    // NOTE: The desktop.
    NSColor *accent = [NSColor controlAccentColor];
    NSBezierPath *desktop = [NSBezierPath bezierPathWithRoundedRect:picture xRadius:9 yRadius:9];
    NSGradient *gradient = [[[NSGradient alloc] initWithStartingColor:[accent colorWithAlphaComponent:is_selected ? 0.85 : 0.40]
                                                         endingColor:[accent colorWithAlphaComponent:is_selected ? 0.50 : 0.20]] autorelease];
    [gradient drawInBezierPath:desktop angle:60];

    // NOTE: The windows. The picture shows the gaps at a smaller scale.
    CGFloat edge = 4 + padding * 0.16;
    CGFloat space = 1.5 + gap * 0.16;
    NSRect area = NSInsetRect(picture, edge + (is_centered ? 16 : 0), edge);

    if ([layout isEqualToString:@"bsp"]) {
        CGFloat width = (area.size.width - space) / 2;
        CGFloat height = (area.size.height - space) / 2;
        [self drawWindow:NSMakeRect(area.origin.x, area.origin.y, width, area.size.height) front:true];
        [self drawWindow:NSMakeRect(area.origin.x + width + space, area.origin.y, width, height) front:true];
        [self drawWindow:NSMakeRect(area.origin.x + width + space, area.origin.y + height + space, width, height) front:true];
    } else if ([layout isEqualToString:@"stack"]) {
        [self drawWindow:NSMakeRect(area.origin.x + 10, area.origin.y,     area.size.width - 20, 20) front:false];
        [self drawWindow:NSMakeRect(area.origin.x + 5,  area.origin.y + 4, area.size.width - 10, 20) front:false];
        [self drawWindow:NSMakeRect(area.origin.x, area.origin.y + 8, area.size.width, area.size.height - 8) front:true];
    } else {
        [self drawWindow:NSMakeRect(picture.origin.x + 14, picture.origin.y + 10, 58, 36) front:false];
        [self drawWindow:NSMakeRect(picture.origin.x + 44, picture.origin.y + 24, 62, 38) front:true];
    }

    if (is_selected) {
        NSBezierPath *ring = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(picture, -2, -2) xRadius:11 yRadius:11];
        [ring setLineWidth:2.5];
        [accent setStroke];
        [ring stroke];
    }

    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setAlignment:NSTextAlignmentCenter];
    [[self title] drawInRect:NSMakeRect(0, NSMaxY(picture) + 7, [self bounds].size.width, 18) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:[NSFont systemFontSize] weight:is_selected ? NSFontWeightSemibold : NSFontWeightRegular],
        NSForegroundColorAttributeName: is_selected ? [NSColor labelColor] : [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: style
    }];

    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
}
@end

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
    LayoutTile *tile[3];
    NSControl *control[SETTING_COUNT];
    NSTextField *number[SETTING_COUNT];
    NSImageView *lock[SETTING_COUNT];
    NSView *lock_banner;
    NSSwitch *updates_toggle;
    uint32_t in_config_file;
    NSStackView *app_rows;
    NSTextField *config_path;
    NSButton *config_button;
    NSArray *apps;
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
    [[number[setting] widthAnchor] constraintEqualToConstant:34].active = YES;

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
    NSArray *choices = @[@[@"Tiled", @"bsp", @"Windows fill the screen side by side"],
                         @[@"Stacked", @"stack", @"Windows fill the screen on top of each other"],
                         @[@"Floating", @"float", @"yabai does not move your windows"]];

    NSMutableArray *tiles = [NSMutableArray array];
    for (int i = 0; i < 3; ++i) {
        tile[i] = [[[LayoutTile alloc] initWithFrame:NSZeroRect] autorelease];
        [tile[i] setButtonType:NSButtonTypeRadio];
        [tile[i] setTitle:choices[i][0]];
        [tile[i] setToolTip:choices[i][2]];
        [tile[i] setAccessibilityHelp:choices[i][2]];
        [tile[i] setTarget:self];
        [tile[i] setAction:@selector(layoutChanged:)];
        tile[i]->layout = [choices[i][1] copy];
        [[tile[i] widthAnchor] constraintEqualToConstant:128].active = YES;
        [[tile[i] heightAnchor] constraintEqualToConstant:104].active = YES;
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
    NSTextField *text = [self smallLabel:@"To change a setting with a lock, edit your config file." width:SETTINGS_CARD_WIDTH - 54];
    return [self card:@[[self rowWithLeft:@[icon, text] right:@[]]]];
}

- (void)createWindow
{
    lock_banner = [self createLockBanner];

    NSView *spacing = [self section:@"Spacing" rows:@[
        [self row:@"Between windows" detail:nil view:[self slider:SETTING_GAP min:0 max:50]     setting:SETTING_GAP],
        [self row:@"At screen edges" detail:nil view:[self slider:SETTING_PADDING min:0 max:50] setting:SETTING_PADDING]
    ]];

    NSView *large_screens = [self section:@"Large Screens" rows:@[
        [self row:@"Center windows" detail:@"Keeps windows in the middle of a screen that is much wider than one column" view:[self toggle:SETTING_CENTERED] setting:SETTING_CENTERED],
        [self row:@"Column width" detail:nil view:[self slider:SETTING_COLUMN_WIDTH min:600 max:2400] setting:SETTING_COLUMN_WIDTH]
    ]];

    NSView *windows = [self section:nil rows:@[
        [self row:@"New windows open" detail:nil view:[self popup:SETTING_PLACEMENT choices:@[@[@"Right or below", @"second_child"], @[@"Left or above", @"first_child"]]] setting:SETTING_PLACEMENT],
        [self row:@"Keep sizes balanced" detail:@"Makes windows equal again when one opens or closes" view:[self toggle:SETTING_BALANCE] setting:SETTING_BALANCE],
        [self row:@"Keep window tabs together" detail:@"Tabs of one window share its place in the layout" view:[self toggle:SETTING_NATIVE_TABS] setting:SETTING_NATIVE_TABS],
        [self row:@"Focus follows mouse" detail:nil view:[self popup:SETTING_FOCUS_FOLLOWS_MOUSE choices:@[@[@"Off", @"off"], @[@"Focus", @"autofocus"], @[@"Focus and raise", @"autoraise"]]] setting:SETTING_FOCUS_FOLLOWS_MOUSE]
    ]];

    app_rows = [self vertical:@[] spacing:0];
    NSView *never_tile = [self section:@"Never Tile" rows:@[app_rows]];

    config_path = [self smallLabel:@"" width:320];
    config_button = [NSButton buttonWithTitle:@"" target:self action:@selector(configFile:)];
    NSStackView *config_text = [self vertical:@[[NSTextField labelWithString:@"Config file"], config_path] spacing:2];
    [config_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];

    updates_toggle = [[[NSSwitch alloc] initWithFrame:NSZeroRect] autorelease];
    [updates_toggle setControlSize:NSControlSizeSmall];
    [updates_toggle setTarget:self];
    [updates_toggle setAction:@selector(updatesChanged:)];
    [updates_toggle setAccessibilityLabel:@"Check for updates"];
    NSStackView *updates_text = [self vertical:@[[NSTextField labelWithString:@"Check for updates"], [self smallLabel:@"Asks GitHub for the latest version each day" width:330]] spacing:2];
    [updates_text setEdgeInsets:NSEdgeInsetsMake(8, 0, 8, 0)];

    NSView *general = [self section:nil rows:@[
        [self row:@"Show menu bar icon" detail:@"If it is off, open yabai from Applications to get here" view:[self toggle:SETTING_MENU_BAR_ICON] setting:SETTING_MENU_BAR_ICON],
        [self rowWithLeft:@[updates_text] right:@[updates_toggle]],
        [self rowWithLeft:@[config_text] right:@[config_button]]
    ]];

    NSTextField *layout_title = [NSTextField labelWithString:@"Layout"];
    [layout_title setFont:[NSFont systemFontOfSize:[NSFont systemFontSize] weight:NSFontWeightSemibold]];
    NSStackView *layout_header = [NSStackView stackViewWithViews:@[layout_title, [self lockFor:SETTING_LAYOUT]]];
    NSView *layout = [self vertical:@[layout_header, [self card:@[[self layoutPicker]]]] spacing:8];

    pane[0] = [self vertical:@[layout, spacing, large_screens] spacing:20];
    pane[1] = [self vertical:@[windows, never_tile] spacing:20];
    pane[2] = general;

    content = [self vertical:@[lock_banner, pane[0], pane[1], pane[2]] spacing:20];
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

    // NOTE: yabai has no visible main menu, but Command-W needs one.
    if (![NSApp mainMenu]) {
        NSMenu *main_menu = [[[NSMenu alloc] init] autorelease];
        NSMenu *window_menu = [[[NSMenu alloc] initWithTitle:@"Window"] autorelease];
        [window_menu addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
        [[main_menu addItemWithTitle:@"Window" action:NULL keyEquivalent:@""] setSubmenu:window_menu];
        [NSApp setMainMenu:main_menu];
    }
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

- (void)loadAppRows
{
    for (NSView *view in [[[app_rows views] copy] autorelease]) {
        [app_rows removeView:view];
    }

    for (NSString *name in apps) {
        NSImageView *icon = [NSImageView imageViewWithImage:[self iconForApp:name]];
        [[icon widthAnchor] constraintEqualToConstant:22].active = YES;
        [[icon heightAnchor] constraintEqualToConstant:22].active = YES;

        NSButton *remove = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"minus.circle.fill" accessibilityDescription:[@"Remove " stringByAppendingString:name]] target:self action:@selector(removeNeverTile:)];
        [remove setBordered:NO];
        [remove setContentTintColor:[NSColor tertiaryLabelColor]];
        [remove setIdentifier:name];

        [app_rows addArrangedSubview:[self rowWithLeft:@[icon, [NSTextField labelWithString:name]] right:@[remove]]];
        [app_rows addArrangedSubview:[self separator]];
    }

    NSTextField *hint = [self smallLabel:[apps count] ? @"These apps keep their own window sizes" : @"Choose apps that keep their own window sizes" width:280];
    NSButton *add = [NSButton buttonWithTitle:@"Add App…" target:self action:@selector(chooseNeverTile:)];
    [app_rows addArrangedSubview:[self rowWithLeft:@[hint] right:@[add]]];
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

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    (void) notification;
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (void)loadValues:(NSDictionary *)new_values locked:(uint32_t)locked apps:(NSArray *)new_apps
{
    bool apps_changed = !apps || ![apps isEqualToArray:new_apps];

    [values release];
    values = [new_values retain];
    [apps release];
    apps = [new_apps retain];

    if (!window) return;

    // NOTE: The config file sets these values at the next start, so a change must go into the file.
    in_config_file = 0;
    NSString *text = locked ? settings_read_config_file() : nil;
    for (int i = 0; i < SETTING_COUNT; ++i) {
        if ((locked & (1u << i)) && settings_can_edit_config_file(text, i)) in_config_file |= 1u << i;
    }
    locked &= ~in_config_file;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
        bool is_locked = locked & (1u << i);

        if ([control[i] isKindOfClass:[NSPopUpButton class]]) {
            NSPopUpButton *popup = (NSPopUpButton *) control[i];
            [popup selectItemAtIndex:[popup indexOfItemWithRepresentedObject:value]];
        } else if ([control[i] isKindOfClass:[NSSwitch class]]) {
            [(NSSwitch *) control[i] setState:[value isEqualToString:@"off"] ? NSControlStateValueOff : NSControlStateValueOn];
        } else {
            [control[i] setIntValue:[value intValue]];
            [number[i] setStringValue:value];
        }

        [control[i] setEnabled:!is_locked];
        [lock[i] setHidden:!is_locked];
    }

    // NOTE: The title of the pictures is necessary only for the lock.
    [[lock[SETTING_LAYOUT] superview] setHidden:!(locked & (1u << SETTING_LAYOUT))];

    for (int i = 0; i < 3; ++i) {
        [tile[i] setState:[tile[i]->layout isEqualToString:values[@(SETTING_LAYOUT)]] ? NSControlStateValueOn : NSControlStateValueOff];
        [tile[i] setEnabled:!(locked & (1u << SETTING_LAYOUT))];
    }
    [self updateTiles];

    [updates_toggle setState:updates_is_enabled() ? NSControlStateValueOn : NSControlStateValueOff];

    bool has_config_file = settings_has_config_file();
    [lock_banner setHidden:locked == 0];
    [config_path setStringValue:has_config_file ? [[NSString stringWithUTF8String:g_config_file] stringByAbbreviatingWithTildeInPath] : @"For rules, signals and more options"];
    if (in_config_file) [config_path setStringValue:[[config_path stringValue] stringByAppendingString:@"\nChanges in this window also update the file"]];
    [config_button setTitle:has_config_file ? @"Edit" : @"Create…"];
    [config_button setToolTip:has_config_file ? nil : @"Creates a file with these settings. The file controls them from the next start."];

    if (apps_changed) [self loadAppRows];
    [self fitWindow];
}

- (void)updateTiles
{
    for (int i = 0; i < 3; ++i) {
        tile[i]->is_centered = [(NSSwitch *) control[SETTING_CENTERED] state] == NSControlStateValueOn;
        tile[i]->gap = [control[SETTING_GAP] intValue];
        tile[i]->padding = [control[SETTING_PADDING] intValue];
        [tile[i] setNeedsDisplay:YES];
    }
}

- (void)save:(NSString *)value for:(enum setting)setting
{
    if (in_config_file & (1u << setting)) {
        // NOTE: Read the file again, because the user can have it open in an editor.
        NSString *text = settings_read_config_file();
        char *new_text = text ? settings_edit_config([text UTF8String], setting, [value UTF8String]) : NULL;
        bool success = new_text && settings_write_config_file(new_text);
        free(new_text);

        if (success) {
            settings_post_change(setting, value);
        } else {
            warn("yabai: could not change config file '%s'\n", g_config_file);
            notify("configuration", "could not change file '%s'", g_config_file);
            event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
        }
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *saved = [[[defaults dictionaryForKey:SETTINGS_SAVED_KEY] mutableCopy] autorelease];
    if (!saved) saved = [NSMutableDictionary dictionary];

    saved[@(settings_command_for(setting))] = value;
    [defaults setObject:saved forKey:SETTINGS_SAVED_KEY];
    settings_post_change(setting, value);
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

- (void)updatesChanged:(NSSwitch *)sender
{
    updates_set_enabled([sender state] == NSControlStateValueOn);
}

- (void)sliderChanged:(NSSlider *)sender
{
    // NOTE: A step of 50 is enough for the width of a column.
    int number_value = [sender tag] == SETTING_COLUMN_WIDTH ? (([sender intValue] + 25) / 50) * 50 : [sender intValue];
    NSString *value = [NSString stringWithFormat:@"%d", number_value];
    [number[[sender tag]] setStringValue:value];
    [self updateTiles];

    // NOTE: A change moves all windows. Wait until the user releases the slider.
    if ([[NSApp currentEvent] type] == NSEventTypeLeftMouseDragged || [[NSApp currentEvent] type] == NSEventTypeLeftMouseDown) return;
    [self save:value for:(enum setting) [sender tag]];
}

- (void)removeNeverTile:(NSButton *)sender
{
    settings_post_never_tile([sender identifier]);
}

- (void)chooseNeverTile:(NSButton *)sender
{
    NSMutableSet *names = [NSMutableSet set];
    for (NSRunningApplication *application in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if ([application activationPolicy] != NSApplicationActivationPolicyRegular) continue;
        NSString *name = [application localizedName];
        if (name && ![apps containsObject:name]) [names addObject:name];
    }

    NSMenu *menu = [[[NSMenu alloc] init] autorelease];
    for (NSString *name in [[names allObjects] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        [[menu addItemWithTitle:name action:@selector(addNeverTile:) keyEquivalent:@""] setTarget:self];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSMaxY([sender bounds])) inView:sender];
}

- (void)addNeverTile:(NSMenuItem *)sender
{
    settings_post_never_tile([sender title]);
}

- (void)configFile:(id)sender
{
    (void) sender;
    if (!settings_has_config_file() && ![self createConfigFile]) return;

    menu_bar_open_file(g_config_file);
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_LOAD);
}

- (bool)createConfigFile
{
    char path[sizeof(g_config_file)];
    if (!menu_bar_new_config_path(getenv("XDG_CONFIG_HOME"), getenv("HOME"), path, sizeof(path))) return false;

    NSMutableString *text = [NSMutableString stringWithString:@"#!/usr/bin/env sh\n\n# The commands are in the documentation: https://github.com/Staticpast/yabai/blob/staticpast/doc/yabai.asciidoc\n\n"];
    for (int i = 0; i < array_count(settings_command); ++i) {
        [text appendFormat:@"yabai -m config %s %@\n", settings_command[i].command, values[@(settings_command[i].setting)]];
    }

    [[NSFileManager defaultManager] createDirectoryAtPath:[[NSString stringWithUTF8String:path] stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];

    // NOTE: "x" fails if the file exists, so this does not replace a config file.
    FILE *handle = fopen(path, "wx");
    if (!handle) {
        warn("yabai: could not create config file '%s': %s\n", path, strerror(errno));
        notify("configuration", "could not create file '%s'", path);
        return false;
    }

    fputs([text UTF8String], handle);
    fclose(handle);
    snprintf(g_config_file, sizeof(g_config_file), "%s", path);
    return true;
}
@end

bool settings_has_config_file(void)
{
    return g_config_file[0] && file_exists(g_config_file);
}

void settings_begin(void)
{
    event_loop_post(&g_event_loop, SETTINGS_ACTION, NULL, SETTINGS_ACTION_APPLY_SAVED);
}

void settings_show(void)
{
    if (!g_settings) g_settings = [[Settings alloc] init];
    [g_settings show];
}

//
// NOTE: Without a config file, yabai does not tile windows. Show a new user where to turn it on.
//

void settings_show_at_first_start(void)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (settings_has_config_file() || [defaults boolForKey:SETTINGS_SHOWN_KEY]) return;

    [defaults setBool:YES forKey:SETTINGS_SHOWN_KEY];
    settings_show();
}

//
// NOTE: Event loop thread.
//

//
// NOTE: The config file runs in another process, and its commands come through the socket. A command
// that comes later, for example from a shortcut, changes the value only until the next start. It is
// not from the config file, so it does not control the setting.
//

#define SETTINGS_CONFIG_FILE_SECONDS 10

static uint32_t g_settings_locked;
static uint64_t g_settings_start_time;

void settings_message_received(const char *message)
{
    if (read_os_timer() - g_settings_start_time > SETTINGS_CONFIG_FILE_SECONDS * read_os_freq()) return;
    g_settings_locked |= settings_changed_by_message(message);
}

static void settings_run_config(const char *command, const char *value, char *response, int size)
{
    char message[MAXLEN];
    if (!settings_config_message(command, value, message, sizeof(message))) return;

    char *output = NULL;
    size_t length = 0;
    FILE *rsp = open_memstream(&output, &length);
    if (!rsp) return;

    handle_message(rsp, message);
    fclose(rsp);

    if (response) {
        snprintf(response, size, "%s", output);
        response[strcspn(response, "\n")] = '\0';
    }
    free(output);
}

static void settings_apply(enum setting setting, const char *value)
{
    for (int i = 0; i < array_count(settings_command); ++i) {
        if (settings_command[i].setting == setting) settings_run_config(settings_command[i].command, value, NULL, 0);
    }
}

static void settings_apply_saved(void)
{
    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:SETTINGS_SAVED_KEY];

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = saved[@(settings_command_for(i))];
        if ([value isKindOfClass:[NSString class]]) settings_apply(i, [value UTF8String]);
    }
}

static void settings_load(void)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    uint32_t locked = g_settings_locked;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        char value[SETTINGS_MAX_VALUE] = {0};
        settings_run_config(settings_command_for(i), "", value, sizeof(value));

        // NOTE: The query of focus_follows_mouse gives a word that the command does not accept.
        values[@(i)] = string_equals(value, "disabled") ? @"off" : [NSString stringWithUTF8String:value];
    }

    NSArray *apps = [menu_bar_never_tile_apps() sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];

    dispatch_async(dispatch_get_main_queue(), ^{
        [g_settings loadValues:values locked:locked apps:apps];
    });
}

static EVENT_HANDLER(SETTINGS_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);

    switch (param1) {
    case SETTINGS_ACTION_APPLY_SAVED:
        g_settings_start_time = read_os_timer();
        settings_apply_saved();
        return;
    case SETTINGS_ACTION_CHANGE: {
        struct settings_change *change = context;
        settings_apply(change->setting, change->value);
        free(change);
    } break;
    case SETTINGS_ACTION_TOGGLE_NEVER_TILE:
        menu_bar_toggle_never_tile(context);
        free(context);
        break;
    }

    settings_load();
}
