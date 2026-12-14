#define SETTINGS_SAVED_KEY @"Settings"
#define SETTINGS_SHOWN_KEY @"SettingsShown"

static const char *settings_command[SETTING_COUNT] =
{
    [SETTING_LAYOUT]              = "layout",
    [SETTING_GAP]                 = "window_gap",
    [SETTING_TOP_PADDING]         = "top_padding",
    [SETTING_BOTTOM_PADDING]      = "bottom_padding",
    [SETTING_LEFT_PADDING]        = "left_padding",
    [SETTING_RIGHT_PADDING]       = "right_padding",
    [SETTING_CENTERED]            = "centered_layout",
    [SETTING_COLUMN_WIDTH]        = "centered_column_width",
    [SETTING_CENTERED_HEIGHT]     = "centered_height",
    [SETTING_PLACEMENT]           = "window_placement",
    [SETTING_INSERTION_POINT]     = "window_insertion_point",
    [SETTING_SPLIT_TYPE]          = "split_type",
    [SETTING_SPLIT_RATIO]         = "split_ratio",
    [SETTING_ORIGIN_DISPLAY]      = "window_origin_display",
    [SETTING_BALANCE]             = "auto_balance",
    [SETTING_NATIVE_TABS]         = "window_native_tabs",
    [SETTING_ZOOM_PERSIST]        = "window_zoom_persist",
    [SETTING_FOCUS_FOLLOWS_MOUSE] = "focus_follows_mouse",
    [SETTING_MOUSE_FOLLOWS_FOCUS] = "mouse_follows_focus",
    [SETTING_MOUSE_MODIFIER]      = "mouse_modifier",
    [SETTING_MOUSE_ACTION1]       = "mouse_action1",
    [SETTING_MOUSE_ACTION2]       = "mouse_action2",
    [SETTING_MOUSE_DROP_ACTION]   = "mouse_drop_action",
    [SETTING_MENU_BAR_ICON]       = "menu_bar_icon",
    [SETTING_EXTERNAL_BAR]        = "external_bar",
    [SETTING_DISPLAY_ORDER]       = "display_arrangement_order",
    [SETTING_MENUBAR_OPACITY]     = "menubar_opacity",
    [SETTING_SKIP_ANIMATION]      = "skip_window_focus_animation",
    [SETTING_FEEDBACK_COLOR]      = "insert_feedback_color",
    [SETTING_DEBUG_OUTPUT]        = "debug_output"
};

//
// NOTE: Functions without AppKit or window server calls. The tests use them.
//

//
// NOTE: The query of some commands gives a word that the command does not accept.
//

static const char *settings_accepted_value(enum setting setting, const char *value)
{
    if (setting == SETTING_FOCUS_FOLLOWS_MOUSE && string_equals(value, "disabled")) return "off";
    if (setting == SETTING_BALANCE && string_equals(value, "vertical"))             return "y-axis";
    if (setting == SETTING_BALANCE && string_equals(value, "horizontal"))           return "x-axis";
    return value;
}

//
// NOTE: The window shows a fraction as a percentage.
//

static inline bool settings_is_fraction(enum setting setting)
{
    return setting == SETTING_SPLIT_RATIO || setting == SETTING_MENUBAR_OPACITY || setting == SETTING_CENTERED_HEIGHT;
}

static int settings_number_from_value(enum setting setting, const char *value)
{
    return settings_is_fraction(setting) ? (int)(atof(value) * 100.0 + 0.5) : atoi(value);
}

static void settings_value_from_number(enum setting setting, int number, char *value, int size)
{
    if (settings_is_fraction(setting)) {
        snprintf(value, size, "%d.%02d", number / 100, number % 100);
    } else {
        snprintf(value, size, "%d", number);
    }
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

    // NOTE: Skip the space.
    if (string_equals(message, "--space")) {
        message += strlen(message) + 1;
        if (*message) message += strlen(message) + 1;
    }

    while (*message) {
        const char *command = message;
        const char *value = command + strlen(command) + 1;
        if (!*value) break;

        for (int i = 0; i < SETTING_COUNT; ++i) {
            if (string_equals(command, settings_command[i])) result |= 1u << i;
        }

        message = value + strlen(value) + 1;
    }

    return result;
}

static bool settings_message_is_for_space(const char *message)
{
    return string_equals(message, "config") && string_equals(message + strlen(message) + 1, "--space");
}

//
// NOTE: A message is a list of strings, and an empty string ends it.
//

static bool settings_message(const char **arguments, int count, char *buffer, int size)
{
    int length = 0;
    memset(buffer, 0, size);

    for (int i = 0; i < count; ++i) {
        int argument_length = strlen(arguments[i]) + 1;
        if (length + argument_length + 1 > size) return false;
        memcpy(buffer + length, arguments[i], argument_length);
        length += argument_length;
    }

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
    return isalnum((unsigned char) c) || c == '_' || c == '-' || c == '.' || c == ':';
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
                is_simple = false;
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
    int offset, length;
    char *result = NULL;
    if (!settings_find_in_config(text, settings_command[setting], &offset, &length)) return NULL;
    if (asprintf(&result, "%.*s%s%s", offset, text, value, text + offset + length) < 0) return NULL;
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

//
// NOTE: The event loop thread releases the object.
//

static void settings_post_object(enum settings_action action, id object)
{
    event_loop_post(&g_event_loop, SETTINGS_ACTION, [object retain], action);
}

#define SETTINGS_WIDTH      540
#define SETTINGS_MARGIN     20
#define SETTINGS_CARD_WIDTH (SETTINGS_WIDTH - 2 * SETTINGS_MARGIN)

static const struct { const char *title; const char *symbol; } settings_pane[] =
{
    { "Layout",  "rectangle.split.2x1" },
    { "Windows", "macwindow.on.rectangle" },
    { "Apps",      "square.grid.2x2" },
    { "Mouse",     "computermouse" },
    { "Shortcuts", "keyboard" },
    { "General",  "gearshape" },
    { "Advanced", "slider.horizontal.3" }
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
    int height_percent;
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
    NSRect area = NSInsetRect(picture, edge, edge);
    if (is_centered) area = NSInsetRect(area, 16, area.size.height * (100 - height_percent) / 200.0);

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

//
// NOTE: A button that records a shortcut. Escape stops, and Delete removes the shortcut.
//

@interface ShortcutButton : NSButton
{
@public
    int index;
    bool is_recording;
    id owner;
}
- (void)showShortcut;
@end

@implementation ShortcutButton
- (BOOL)acceptsFirstResponder { return YES; }

- (void)showShortcut
{
    struct shortcut shortcut;
    bool has_shortcut = shortcuts_get(index, &shortcut);

    [self setTitle:is_recording ? @"Press keys…" : has_shortcut ? shortcuts_description(&shortcut) : @"None"];
    [self setContentTintColor:is_recording ? [NSColor controlAccentColor] : has_shortcut ? nil : [NSColor tertiaryLabelColor]];
}

- (void)setRecording:(bool)recording
{
    if (is_recording == recording) return;
    is_recording = recording;
    shortcuts_pause(recording);
    [self showShortcut];
}

- (void)toggleRecording:(id)sender
{
    (void) sender;
    bool recording = !is_recording;
    [[self window] makeFirstResponder:recording ? self : nil];
    [self setRecording:recording];
}

- (BOOL)resignFirstResponder
{
    [self setRecording:false];
    return [super resignFirstResponder];
}

- (void)viewWillMoveToWindow:(NSWindow *)new_window
{
    if (!new_window) [self setRecording:false];
    [super viewWillMoveToWindow:new_window];
}

- (void)record:(NSEvent *)event
{
    struct shortcut shortcut = { .key = [event keyCode], .modifiers = [event modifierFlags] & SHORTCUTS_MOD_MASK };

    if (!shortcut.modifiers && shortcut.key == kVK_Escape) {
        [[self window] makeFirstResponder:nil];
    } else if (!shortcut.modifiers && (shortcut.key == kVK_Delete || shortcut.key == kVK_ForwardDelete)) {
        shortcuts_set(index, NULL);
        [[self window] makeFirstResponder:nil];
    } else if (shortcuts_is_valid(&shortcut)) {
        shortcuts_set(index, &shortcut);
        [[self window] makeFirstResponder:nil];
        [owner performSelector:@selector(showShortcuts)];
    } else {
        NSBeep();
    }
}

- (void)keyDown:(NSEvent *)event
{
    if (is_recording) {
        [self record:event];
    } else {
        [super keyDown:event];
    }
}

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
    if (!is_recording) return [super performKeyEquivalent:event];
    [self record:event];
    return YES;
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
    NSControl *control[SETTING_CONTROL_COUNT];
    NSTextField *number[SETTING_CONTROL_COUNT];
    NSImageView *lock[SETTING_CONTROL_COUNT];
    NSView *lock_banner;
    NSSwitch *updates_toggle;
    NSTextField *bar_edge[2];
    uint32_t in_config_file;
    NSStackView *app_rows;
    NSTextField *config_path;
    NSButton *config_button;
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

//
// NOTE: A space can have these settings for itself.
//

static bool settings_is_for_space(int setting)
{
    return (setting >= SETTING_LAYOUT && setting <= SETTING_CENTERED) || setting == SETTING_ALL_EDGES;
}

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
        [self row:@"At screen edges" detail:nil view:[self slider:SETTING_ALL_EDGES min:0 max:50] setting:SETTING_ALL_EDGES]
    ]];

    NSView *large_screens = [self section:@"Large Screens" rows:@[
        [self row:@"Center windows" detail:@"Keeps windows in the middle of a screen that is much wider than one column" view:[self toggle:SETTING_CENTERED] setting:SETTING_CENTERED],
        [self row:@"Column width" detail:nil view:[self slider:SETTING_COLUMN_WIDTH min:600 max:2400] setting:SETTING_COLUMN_WIDTH],
        [self row:@"Height" detail:nil view:[self slider:SETTING_CENTERED_HEIGHT min:40 max:100] setting:SETTING_CENTERED_HEIGHT]
    ]];

    NSArray *actions = @[@[@"Move window", @"move"], @[@"Resize window", @"resize"]];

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

    NSTextField *missing = [self smallLabel:@"Shadow, opacity and animation options are not here, because they do not work on macOS 27." width:SETTINGS_CARD_WIDTH];

    app_rows = [self vertical:@[] spacing:0];
    NSView *app_list = [self section:nil rows:@[app_rows]];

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

    space_popup = [[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO] autorelease];
    [space_popup setBordered:NO];
    [space_popup setTarget:self];
    [space_popup setAction:@selector(spaceSelected:)];
    [space_popup setAccessibilityLabel:@"Settings for"];
    space_reset = [NSButton buttonWithTitle:@"Reset" target:self action:@selector(resetSpace:)];
    [space_reset setToolTip:@"Use the settings for all spaces"];
    NSView *space_card = [self card:@[[self rowWithLeft:@[[NSTextField labelWithString:@"Settings for"]] right:@[space_reset, space_popup]]]];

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

    pane[0] = [self vertical:@[space_card, layout, spacing, large_screens] spacing:20];
    pane[1] = [self vertical:@[new_windows, windows] spacing:20];
    pane[2] = app_list;
    pane[3] = [self vertical:@[mouse_focus, mouse_drag] spacing:20];
    pane[4] = [self vertical:@[skhd_card, shortcuts_content] spacing:20];
    pane[5] = general;
    pane[6] = [self vertical:@[edges, system, missing] spacing:20];

    content = [self vertical:@[lock_banner] spacing:20];
    for (int i = 0; i < array_count(settings_pane); ++i) [content addArrangedSubview:pane[i]];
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
        NSString *space_uuid = entry[PREFERENCES_SPACE];
        bool found = false;
        for (NSDictionary *space in spaces) {
            [space_choice addItemWithTitle:[self titleForSpace:space]];
            [[space_choice lastItem] setRepresentedObject:space[@"uuid"]];
            if ([space[@"uuid"] isEqual:space_uuid]) {
                [space_choice selectItem:[space_choice lastItem]];
                found = true;
            }
        }
        if (space_uuid && !found) {
            [space_choice addItemWithTitle:@"Space not connected"];
            [[space_choice lastItem] setRepresentedObject:space_uuid];
            [space_choice selectItem:[space_choice lastItem]];
        }

        NSPopUpButton *tile_choice = [self appPopup:name action:@selector(appTilingChanged:) label:@"Tiling for %@"];
        [tile_choice addItemWithTitle:@"Tile"];
        [tile_choice addItemWithTitle:@"Never tile"];
        [tile_choice selectItemAtIndex:[entry[PREFERENCES_NEVER_TILE] boolValue] ? 1 : 0];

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

- (void)setEntry:(NSDictionary *)entry forApp:(NSString *)app
{
    settings_post_object(SETTINGS_ACTION_SET_APP, entry ? @{ @"app": app, @"entry": entry } : @{ @"app": app });
}

- (void)appSpaceChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:apps[[sender identifier]]];
    entry[PREFERENCES_SPACE] = [[sender selectedItem] representedObject];
    [self setEntry:entry forApp:[sender identifier]];
}

- (void)appTilingChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:apps[[sender identifier]]];
    entry[PREFERENCES_NEVER_TILE] = [sender indexOfSelectedItem] == 1 ? @YES : nil;
    [self setEntry:entry forApp:[sender identifier]];
}

- (void)removeApp:(NSButton *)sender
{
    [self setEntry:nil forApp:[sender identifier]];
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
    [skhd_show setTitle:show_shortcuts ? @"Hide yabai Shortcuts" : @"Show yabai Shortcuts"];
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
        menu_bar_open_file([path fileSystemRepresentation]);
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

- (void)loadSpacePopup
{
    NSDictionary *own = [[NSUserDefaults standardUserDefaults] dictionaryForKey:PREFERENCES_SPACES_KEY];

    [space_popup removeAllItems];
    [space_popup addItemWithTitle:@"All spaces"];
    [[space_popup menu] addItem:[NSMenuItem separatorItem]];

    NSMenuItem *selected = nil;
    for (NSDictionary *space in spaces) {
        NSString *title = [self titleForSpace:space];
        if (own[space[@"uuid"]]) title = [title stringByAppendingString:@" (own settings)"];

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

    [space_reset setHidden:!selected_space || !own[selected_space]];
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
    if (selected_space) settings_post_object(SETTINGS_ACTION_RESET_SPACE, selected_space);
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

- (void)loadValues:(NSDictionary *)new_values locked:(uint32_t)locked lockedForSpaces:(uint32_t)locked_for_spaces apps:(NSDictionary *)new_apps spaces:(NSArray *)new_spaces
{
    bool apps_changed = !apps || ![apps isEqual:new_apps] || ![spaces isEqual:new_spaces];

    [apps release];
    apps = [new_apps retain];
    [spaces release];
    spaces = [new_spaces retain];

    if (window) [self loadSpacePopup];

    // NOTE: One space can have its own values.
    for (NSDictionary *space in selected_space ? spaces : nil) {
        if (![space[@"uuid"] isEqual:selected_space]) continue;

        NSMutableDictionary *space_values = [[new_values mutableCopy] autorelease];
        [space_values addEntriesFromDictionary:space[@"values"]];
        new_values = space_values;

        for (int i = 0; i < SETTING_COUNT; ++i) {
            if (settings_is_for_space(i)) locked = (locked & ~(1u << i)) | (locked_for_spaces & (1u << i));
        }
    }

    [values release];
    values = [new_values retain];

    if (!window) return;

    // NOTE: The config file sets these values at the next start, so a change must go into the file.
    in_config_file = 0;
    NSString *text = locked ? settings_read_config_file() : nil;
    for (int i = 0; i < SETTING_COUNT; ++i) {
        if (selected_space && settings_is_for_space(i)) continue;
        if ((locked & (1u << i)) && settings_can_edit_config_file(text, i)) in_config_file |= 1u << i;
    }
    locked &= ~in_config_file;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = values[@(i)];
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
        if (![values[@(i)] isEqualToString:values[@(SETTING_TOP_PADDING)]]) is_same_edge = false;
    }

    [control[SETTING_ALL_EDGES] setIntValue:[values[@(SETTING_TOP_PADDING)] intValue]];
    [number[SETTING_ALL_EDGES] setStringValue:is_same_edge ? values[@(SETTING_TOP_PADDING)] : @"Mixed"];
    [control[SETTING_ALL_EDGES] setEnabled:!(locked & edges_mask)];
    [lock[SETTING_ALL_EDGES] setHidden:!(locked & edges_mask)];

    // NOTE: The title of the pictures is necessary only for the lock.
    [[lock[SETTING_LAYOUT] superview] setHidden:!(locked & (1u << SETTING_LAYOUT))];

    for (int i = 0; i < 3; ++i) {
        [tile[i] setState:[tile[i]->layout isEqualToString:values[@(SETTING_LAYOUT)]] ? NSControlStateValueOn : NSControlStateValueOff];
        [tile[i] setEnabled:!(locked & (1u << SETTING_LAYOUT))];
    }
    [self updateTiles];

    // NOTE: The size is the same for all spaces.
    if (selected_space) {
        [control[SETTING_COLUMN_WIDTH] setEnabled:NO];
        [control[SETTING_CENTERED_HEIGHT] setEnabled:NO];
    }

    [updates_toggle setState:updates_is_enabled() ? NSControlStateValueOn : NSControlStateValueOff];

    bool has_config_file = settings_has_config_file();
    [lock_banner setHidden:locked == 0];
    [config_path setStringValue:has_config_file ? [[NSString stringWithUTF8String:g_config_file] stringByAbbreviatingWithTildeInPath] : @"For rules, signals and more options"];
    if (in_config_file) [config_path setStringValue:[[config_path stringValue] stringByAppendingString:@"\nChanges in this window also update the file"]];
    [config_button setTitle:has_config_file ? @"Edit" : @"Create…"];
    [config_button setToolTip:has_config_file ? nil : @"Creates a file with these settings. The file controls them from the next start."];

    [self loadSkhd];
    if (apps_changed) [self loadAppRows];
    [self fitWindow];
}

- (void)updateTiles
{
    for (int i = 0; i < 3; ++i) {
        tile[i]->is_centered = [(NSSwitch *) control[SETTING_CENTERED] state] == NSControlStateValueOn;
        tile[i]->height_percent = [control[SETTING_CENTERED_HEIGHT] intValue];
        tile[i]->gap = [control[SETTING_GAP] intValue];
        tile[i]->padding = [control[SETTING_ALL_EDGES] intValue];
        [tile[i] setNeedsDisplay:YES];
    }
}

- (void)save:(NSString *)value for:(enum setting)setting
{
    if (selected_space && settings_is_for_space(setting)) {
        settings_post_object(SETTINGS_ACTION_SET_SPACE, @{ @"space": selected_space, @"setting": @(setting), @"value": value });
        return;
    }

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

    saved[@(settings_command[setting])] = value;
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
    char value[SETTINGS_MAX_VALUE];
    settings_value_from_number((enum setting) [sender tag], number_value, value, sizeof(value));
    [self showNumber:number_value for:(enum setting) [sender tag]];
    [self updateTiles];

    // NOTE: A change moves all windows. Wait until the user releases the slider.
    if ([[NSApp currentEvent] type] == NSEventTypeLeftMouseDragged || [[NSApp currentEvent] type] == NSEventTypeLeftMouseDown) return;

    if ([sender tag] == SETTING_ALL_EDGES) {
        for (int i = SETTING_TOP_PADDING; i <= SETTING_RIGHT_PADDING; ++i) [self save:@(value) for:i];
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
    [self setEntry:@{} forApp:[sender title]];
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
    for (int i = 0; i < SETTING_COUNT; ++i) {
        [text appendFormat:@"yabai -m config %s %@\n", settings_command[i], values[@(i)]];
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
static uint32_t g_settings_locked_for_spaces;
static uint64_t g_settings_start_time;

void settings_message_received(const char *message)
{
    if (read_os_timer() - g_settings_start_time > SETTINGS_CONFIG_FILE_SECONDS * read_os_freq()) return;

    if (settings_message_is_for_space(message)) {
        g_settings_locked_for_spaces |= settings_changed_by_message(message);
    } else {
        g_settings_locked |= settings_changed_by_message(message);
    }
}

static void settings_run_message(const char **arguments, int count, char *response, int size)
{
    char message[MAXLEN];
    if (!settings_message(arguments, count, message, sizeof(message))) return;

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

static void settings_run_config(const char *command, const char *value, char *response, int size)
{
    const char *arguments[] = { "config", command, value };
    settings_run_message(arguments, array_count(arguments), response, size);
}

static void settings_apply_saved(void)
{
    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:SETTINGS_SAVED_KEY];

    for (int i = 0; i < SETTING_COUNT; ++i) {
        NSString *value = saved[@(settings_command[i])];
        if ([value isKindOfClass:[NSString class]]) settings_run_config(settings_command[i], [value UTF8String], NULL, 0);
    }
}

static void settings_load(void)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    uint32_t locked = g_settings_locked;

    for (int i = 0; i < SETTING_COUNT; ++i) {
        char value[SETTINGS_MAX_VALUE] = {0};
        settings_run_config(settings_command[i], "", value, sizeof(value));
        values[@(i)] = @(settings_accepted_value(i, value));
    }

    NSMutableArray *spaces = [NSMutableArray array];
    for (NSDictionary *space in preferences_spaces()) {
        NSMutableDictionary *entry = [[space mutableCopy] autorelease];
        entry[@"values"] = preferences_space_values([space[@"sid"] unsignedLongLongValue]);
        [spaces addObject:entry];
    }

    NSDictionary *apps = preferences_dictionary(PREFERENCES_APPS_KEY);
    uint32_t locked_for_spaces = g_settings_locked_for_spaces;

    dispatch_async(dispatch_get_main_queue(), ^{
        [g_settings loadValues:values locked:locked lockedForSpaces:locked_for_spaces apps:apps spaces:spaces];
    });
}

static EVENT_HANDLER(SETTINGS_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);

    switch (param1) {
    case SETTINGS_ACTION_APPLY_SAVED:
        g_settings_start_time = read_os_timer();
        settings_apply_saved();
        preferences_apply_spaces();
        return;
    case SETTINGS_ACTION_CHANGE: {
        struct settings_change *change = context;
        settings_run_config(settings_command[change->setting], change->value, NULL, 0);
        free(change);
    } break;
    case SETTINGS_ACTION_SET_APP: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        preferences_set_app(change[@"app"], change[@"entry"]);
    } break;
    case SETTINGS_ACTION_SET_SPACE: {
        NSDictionary *change = [(NSDictionary *) context autorelease];
        preferences_set_space_value(change[@"space"], [change[@"setting"] intValue], change[@"value"]);
    } break;
    case SETTINGS_ACTION_RESET_SPACE: {
        NSString *space = [(NSString *) context autorelease];
        preferences_reset_space(space);
    } break;
    case SETTINGS_ACTION_RUN: {
        const char **arguments = context;
        int count = 0;
        while (arguments[count]) ++count;
        settings_run_message(arguments, count, NULL, 0);
    } return;
    }

    settings_load();
}
