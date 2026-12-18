extern struct event_loop g_event_loop;
extern struct space_manager g_space_manager;
extern struct window_manager g_window_manager;
extern int g_connection;

#define OVERVIEW_MAX_DISPLAYS 8
#define OVERVIEW_MAX_SPACES   64
#define OVERVIEW_MAX_WINDOWS  24

#define OVERVIEW_DELAY_SECONDS 0.4
#define OVERVIEW_FADE_SECONDS  0.12
#define OVERVIEW_TILE_WIDTH    210
#define OVERVIEW_TILE_GAP      14
#define OVERVIEW_MARGIN        18
#define OVERVIEW_TILE_RATIO    0.75
#define OVERVIEW_LABEL_HEIGHT  24
#define OVERVIEW_TITLE_HEIGHT  24
#define OVERVIEW_DRAG_DISTANCE 4

struct overview_window
{
    uint32_t wid;
    CGRect frame;
    pid_t pid;
};

struct overview_space
{
    uint64_t sid;
    int display;
    CGRect tile;
    bool is_user;
    bool is_visible;
    int window_count;
    struct overview_window window[OVERVIEW_MAX_WINDOWS];
    char label[64];
};

struct overview_display
{
    uint32_t did;
    CGRect frame;
    CGFloat title_y;
    int first;
    int count;
};

struct overview_grid
{
    // NOTE: The display that shows the overview.
    uint32_t did;
    int columns;
    int active;
    int count;
    struct overview_space space[OVERVIEW_MAX_SPACES];
    int display_count;
    struct overview_display display[OVERVIEW_MAX_DISPLAYS];
};

struct overview_move
{
    uint32_t wid;
    uint64_t sid;
};

enum overview_action
{
    OVERVIEW_ACTION_LOAD,
    OVERVIEW_ACTION_FOCUS,
    OVERVIEW_ACTION_MOVE,
    OVERVIEW_ACTION_CLOSE
};

static const struct { const char *value; uint32_t modifiers; } overview_modifiers[] =
{
    { "off",          0 },
    { "ctrl",         NSEventModifierFlagControl },
    { "alt",          NSEventModifierFlagOption },
    { "cmd",          NSEventModifierFlagCommand },
    { "ctrl-alt",     NSEventModifierFlagControl | NSEventModifierFlagOption },
    { "ctrl-cmd",     NSEventModifierFlagControl | NSEventModifierFlagCommand },
    { "alt-cmd",      NSEventModifierFlagOption  | NSEventModifierFlagCommand },
    { "ctrl-alt-cmd", NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagCommand }
};

//
// NOTE: Functions without AppKit objects or window server calls. The tests use them.
//

enum overview_state
{
    OVERVIEW_STATE_IDLE,
    OVERVIEW_STATE_WAITING,
    OVERVIEW_STATE_OPEN,

    // NOTE: The keys are for something else, for example a shortcut. Wait until the user releases all of them.
    OVERVIEW_STATE_BLOCKED
};

static enum overview_state overview_state_for_modifiers(enum overview_state state, uint32_t modifiers, uint32_t selected)
{
    if (!modifiers)            return OVERVIEW_STATE_IDLE;
    if (modifiers & ~selected) return OVERVIEW_STATE_BLOCKED;

    if (state == OVERVIEW_STATE_IDLE) return modifiers == selected ? OVERVIEW_STATE_WAITING : OVERVIEW_STATE_IDLE;
    return modifiers == selected ? state : OVERVIEW_STATE_BLOCKED;
}

//
// NOTE: The displays are below each other, and each one has its own grid. Returns the size of the overview.
//

static CGSize overview_layout(struct overview_grid *grid, CGSize screen)
{
    int columns = 1;
    CGFloat tile_ratio[OVERVIEW_MAX_DISPLAYS];
    CGFloat tile_scale[OVERVIEW_MAX_DISPLAYS];
    CGFloat title_height = grid->display_count > 1 ? OVERVIEW_TITLE_HEIGHT : 0;
    CGFloat fixed_height = 2 * OVERVIEW_MARGIN + (grid->display_count - 1) * OVERVIEW_TILE_GAP;
    CGFloat total_ratio  = 0;

    for (int i = 0; i < grid->display_count; ++i) {
        struct overview_display *display = &grid->display[i];
        int rows = (display->count + grid->columns - 1) / grid->columns;
        columns = max(columns, min(grid->columns, display->count));

        // NOTE: The tiles of a display in portrait mode are narrow, so that they are not much higher than the others.
        tile_ratio[i] = display->frame.size.height / display->frame.size.width;
        tile_scale[i] = fmin(1, OVERVIEW_TILE_RATIO / tile_ratio[i]);
        fixed_height += title_height + rows * OVERVIEW_LABEL_HEIGHT + (rows - 1) * OVERVIEW_TILE_GAP;
        total_ratio  += rows * tile_ratio[i] * tile_scale[i];
    }

    CGFloat width = (0.9 * screen.width - 2 * OVERVIEW_MARGIN - (columns - 1) * OVERVIEW_TILE_GAP) / columns;
    width = fmin(fmin(width, (0.9 * screen.height - fixed_height) / total_ratio), OVERVIEW_TILE_WIDTH);

    CGSize size = CGSizeMake(0, OVERVIEW_MARGIN);
    for (int i = 0; i < grid->display_count; ++i) {
        struct overview_display *display = &grid->display[i];
        CGFloat tile_width  = fmax(floor(width * tile_scale[i]), 1);
        CGFloat tile_height = fmax(floor(tile_width * tile_ratio[i]), 1);

        if (i > 0) size.height += OVERVIEW_TILE_GAP;
        display->title_y = size.height;
        size.height += title_height;

        for (int j = 0; j < display->count; ++j) {
            CGFloat x = OVERVIEW_MARGIN + (j % grid->columns) * (tile_width + OVERVIEW_TILE_GAP);
            CGFloat y = size.height + (j / grid->columns) * (tile_height + OVERVIEW_LABEL_HEIGHT + OVERVIEW_TILE_GAP);
            grid->space[display->first + j].tile = CGRectMake(x, y, tile_width, tile_height);
            size.width = fmax(size.width, x + tile_width + OVERVIEW_MARGIN);
        }
        size.height = CGRectGetMaxY(grid->space[display->first + display->count - 1].tile) + OVERVIEW_LABEL_HEIGHT;
    }

    size.height += OVERVIEW_MARGIN;
    return size;
}

static CGRect overview_window_rect(CGRect window, CGRect display, CGRect tile)
{
    CGFloat scale = tile.size.width / display.size.width;
    return CGRectMake(tile.origin.x + (window.origin.x - display.origin.x) * scale,
                      tile.origin.y + (window.origin.y - display.origin.y) * scale,
                      window.size.width * scale, window.size.height * scale);
}

static int overview_space_at_point(const struct overview_grid *grid, CGPoint point)
{
    for (int i = 0; i < grid->count; ++i) {
        CGRect rect = grid->space[i].tile;
        rect.size.height += OVERVIEW_LABEL_HEIGHT;
        if (CGRectContainsPoint(rect, point)) return i;
    }
    return -1;
}

//
// NOTE: The front window is the first one. A window can be partly outside of the display.
//

static int overview_window_at_point(const struct overview_grid *grid, int index, CGPoint point)
{
    const struct overview_space *space = &grid->space[index];
    if (!CGRectContainsPoint(space->tile, point)) return -1;

    for (int i = 0; i < space->window_count; ++i) {
        if (CGRectContainsPoint(overview_window_rect(space->window[i].frame, grid->display[space->display].frame, space->tile), point)) return i;
    }
    return -1;
}

//
// NOTE: macOS does not put a window on the space of a fullscreen window.
//

static bool overview_can_move(const struct overview_grid *grid, int from, int to)
{
    return from != -1 && to != -1 && from != to && grid->space[from].is_user && grid->space[to].is_user;
}

//
// NOTE: Main thread.
//

@interface OverviewView : NSView
{
@public
    struct overview_grid grid;
    NSArray *titles;
    int hovered;
    NSMutableDictionary *icons;

    // NOTE: The window at the mouse down event. The data of the grid can change during the drag.
    struct overview_window pressed_window;
    CGRect pressed_rect;
    uint64_t pressed_sid;
    CGPoint pressed_point;
    CGPoint drag_point;
    bool is_pressed;
    bool is_dragging;
}
@end

@implementation OverviewView
- (void)dealloc
{
    [icons release];
    [titles release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event
{
    (void) event;
    return YES;
}

- (void)updateTrackingAreas
{
    [super updateTrackingAreas];
    for (NSTrackingArea *area in [self trackingAreas]) [self removeTrackingArea:area];

    NSTrackingAreaOptions options = NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect;
    [self addTrackingArea:[[[NSTrackingArea alloc] initWithRect:NSZeroRect options:options owner:self userInfo:nil] autorelease]];
}

- (int)indexForEvent:(NSEvent *)event
{
    return overview_space_at_point(&grid, [self convertPoint:[event locationInWindow] fromView:nil]);
}

- (int)indexForSid:(uint64_t)sid
{
    for (int i = 0; i < grid.count; ++i) {
        if (grid.space[i].sid == sid) return i;
    }
    return -1;
}

- (void)setHovered:(int)index
{
    if (hovered == index) return;
    hovered = index;
    [self setNeedsDisplay:YES];
}

- (void)mouseMoved:(NSEvent *)event
{
    [self setHovered:[self indexForEvent:event]];
}

- (void)mouseExited:(NSEvent *)event
{
    (void) event;
    [self setHovered:-1];
}

- (void)mouseDown:(NSEvent *)event
{
    [self cancelDrag];

    int space = [self indexForEvent:event];
    if (space == -1) return;

    is_pressed = true;
    pressed_sid = grid.space[space].sid;
    pressed_point = [self convertPoint:[event locationInWindow] fromView:nil];

    int window = overview_window_at_point(&grid, space, pressed_point);
    if (window != -1) {
        pressed_window = grid.space[space].window[window];
        pressed_rect = overview_window_rect(pressed_window.frame, grid.display[grid.space[space].display].frame, grid.space[space].tile);
    }
}

- (void)mouseDragged:(NSEvent *)event
{
    if (!is_pressed || !pressed_window.wid) return;

    drag_point = [self convertPoint:[event locationInWindow] fromView:nil];
    if (hypot(drag_point.x - pressed_point.x, drag_point.y - pressed_point.y) >= OVERVIEW_DRAG_DISTANCE) is_dragging = true;
    if (!is_dragging) return;

    int index = [self indexForEvent:event];
    hovered = overview_can_move(&grid, [self indexForSid:pressed_sid], index) ? index : -1;
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event
{
    int index = [self indexForEvent:event];

    if (is_dragging && overview_can_move(&grid, [self indexForSid:pressed_sid], index)) {
        struct overview_move *move = malloc(sizeof(struct overview_move));
        if (move) {
            move->wid = pressed_window.wid;
            move->sid = grid.space[index].sid;
            event_loop_post(&g_event_loop, OVERVIEW_ACTION, move, OVERVIEW_ACTION_MOVE);
        }
    } else if (is_pressed && !is_dragging && index != -1 && grid.space[index].sid == pressed_sid) {
        event_loop_post(&g_event_loop, OVERVIEW_ACTION, (void *)(uintptr_t) pressed_sid, OVERVIEW_ACTION_FOCUS);
    }

    [self cancelDrag];
    [self setHovered:index];
}

- (void)cancelDrag
{
    is_pressed = false;
    is_dragging = false;
    memset(&pressed_window, 0, sizeof(pressed_window));
    [self setNeedsDisplay:YES];
}

//
// NOTE: macOS can send a click with the Control key as a right click.
//

- (void)rightMouseDown:(NSEvent *)event    { [self mouseDown:event]; }
- (void)rightMouseDragged:(NSEvent *)event { [self mouseDragged:event]; }
- (void)rightMouseUp:(NSEvent *)event      { [self mouseUp:event]; }

- (NSImage *)iconForPid:(pid_t)pid
{
    NSImage *icon = icons[@(pid)];
    if (!icon) {
        icon = [[NSRunningApplication runningApplicationWithProcessIdentifier:pid] icon];
        icons[@(pid)] = icon;
    }
    return icon;
}

- (bool)isDark
{
    NSAppearanceName name = [[self effectiveAppearance] bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [name isEqualToString:NSAppearanceNameDarkAqua];
}

//
// NOTE: A color that is lighter than a dark panel, or darker than a light panel.
//

- (NSColor *)shade:(CGFloat)alpha
{
    return [NSColor colorWithWhite:[self isDark] ? 1 : 0 alpha:alpha];
}

- (void)drawWindow:(struct overview_window *)window rect:(CGRect)window_rect alpha:(CGFloat)alpha
{
    // NOTE: The inset keeps windows apart if the layout has no gap.
    CGRect rect = NSInsetRect(window_rect, 1, 1);
    if (rect.size.width < 3 || rect.size.height < 3) return;

    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[[NSShadow alloc] init] autorelease];
    [shadow setShadowColor:[NSColor colorWithWhite:0 alpha:0.25 * alpha]];
    [shadow setShadowBlurRadius:4];
    [shadow setShadowOffset:NSMakeSize(0, -1)];
    [shadow set];
    [[NSColor colorWithWhite:[self isDark] ? 0.29 : 1 alpha:alpha] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:5 yRadius:5] fill];
    [NSGraphicsContext restoreGraphicsState];

    [[self shade:0.14 * alpha] setStroke];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 0.5, 0.5) xRadius:4.5 yRadius:4.5] stroke];

    if (rect.size.width >= 32 && rect.size.height >= 32) {
        [[self shade:0.2 * alpha] setFill];
        for (int i = 0; i < 3; ++i) {
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(rect.origin.x + 5 + i * 5, rect.origin.y + 5, 3, 3)] fill];
        }
    }

    CGFloat size = floor(fmin(fmin(rect.size.width, rect.size.height) * 0.6, 38));
    if (size < 8) return;
    NSRect icon_rect = NSMakeRect(NSMidX(rect) - size / 2, NSMidY(rect) - size / 2 + 1, size, size);
    [[self iconForPid:window->pid] drawInRect:icon_rect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:alpha respectFlipped:YES hints:nil];
}

//
// NOTE: The window follows the pointer at half of its size, so that the spaces stay visible.
//

- (void)drawDraggedWindow
{
    CGRect rect = pressed_rect;
    CGSize size = CGSizeMake(fmax(rect.size.width / 2, 48), fmax(rect.size.height / 2, 48));
    [self drawWindow:&pressed_window rect:CGRectMake(drag_point.x - size.width / 2, drag_point.y - size.height / 2, size.width, size.height) alpha:0.9];
}

- (void)drawSpace:(int)index
{
    struct overview_space *space = &grid.space[index];
    CGRect rect = space->tile;
    bool is_active = index == grid.active;
    bool is_empty  = space->window_count == 0;

    // NOTE: Only one space has a color: the active space, or the target during a drag.
    bool is_marked = is_dragging ? index == hovered : is_active;
    NSColor *accent = [NSColor controlAccentColor];
    NSBezierPath *desktop = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:10 yRadius:10];

    if (is_marked) {
        [[accent colorWithAlphaComponent:0.22] setFill];
    } else {
        [[self shade:(is_empty ? 0.02 : 0.07) + (index == hovered ? 0.06 : 0)] setFill];
    }
    [desktop fill];

    if (is_empty && !is_marked) {
        NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 0.5, 0.5) xRadius:9.5 yRadius:9.5];
        CGFloat dash[] = { 4, 4 };
        [outline setLineDash:dash count:array_count(dash) phase:0];
        [[self shade:0.18] setStroke];
        [outline stroke];
    }

    [NSGraphicsContext saveGraphicsState];
    [desktop addClip];

    // NOTE: The front window is the first one.
    for (int i = space->window_count - 1; i >= 0; --i) {
        bool is_dragged = is_dragging && space->window[i].wid == pressed_window.wid;
        [self drawWindow:&space->window[i] rect:overview_window_rect(space->window[i].frame, grid.display[space->display].frame, rect) alpha:is_dragged ? 0.3 : 1];
    }
    [NSGraphicsContext restoreGraphicsState];

    if (is_marked) {
        NSBezierPath *ring = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, -2.5, -2.5) xRadius:12.5 yRadius:12.5];
        [ring setLineWidth:2.5];
        [accent setStroke];
        [ring stroke];
    }

    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setAlignment:NSTextAlignmentCenter];
    [style setLineBreakMode:NSLineBreakByTruncatingTail];
    [[NSString stringWithUTF8String:space->label] drawInRect:NSMakeRect(rect.origin.x, NSMaxY(rect) + 6, rect.size.width, OVERVIEW_LABEL_HEIGHT - 6) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:is_active ? NSFontWeightSemibold : NSFontWeightRegular],
        NSForegroundColorAttributeName: space->is_visible ? [NSColor labelColor] : is_empty ? [NSColor tertiaryLabelColor] : [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: style
    }];
}

- (void)drawTitle:(int)index
{
    NSRect rect = NSMakeRect(OVERVIEW_MARGIN, grid.display[index].title_y, [self bounds].size.width - 2 * OVERVIEW_MARGIN, OVERVIEW_TITLE_HEIGHT - 6);
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setLineBreakMode:NSLineBreakByTruncatingTail];
    [[titles objectAtIndex:index] drawInRect:rect withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: style
    }];
}

- (void)drawRect:(NSRect)dirty_rect
{
    (void) dirty_rect;
    if (grid.display_count > 1) {
        for (int i = 0; i < grid.display_count; ++i) [self drawTitle:i];
    }
    for (int i = 0; i < grid.count; ++i) [self drawSpace:i];
    if (is_dragging) [self drawDraggedWindow];
}

- (NSSize)setGrid:(const struct overview_grid *)new_grid titles:(NSArray *)new_titles screen:(NSSize)screen
{
    grid = *new_grid;
    [titles release];
    titles = [new_titles copy];
    [self setNeedsDisplay:YES];
    return overview_layout(&grid, screen);
}
@end

static enum overview_state g_overview_state;
static uint32_t g_overview_modifiers;
static uint32_t g_overview_wait_id;
static NSPanel *g_overview_panel;
static OverviewView *g_overview_view;
static NSTimer *g_overview_timer;
static id g_overview_monitor[2];

static const struct { uint16_t key; const char *arguments[4]; } overview_keys[] =
{
    { kVK_LeftArrow,  { "space", "--focus", "west" } },
    { kVK_RightArrow, { "space", "--focus", "east" } },
    { kVK_UpArrow,    { "space", "--focus", "north" } },
    { kVK_DownArrow,  { "space", "--focus", "south" } },
    { kVK_ANSI_1,     { "space", "--focus", "1" } },
    { kVK_ANSI_2,     { "space", "--focus", "2" } },
    { kVK_ANSI_3,     { "space", "--focus", "3" } },
    { kVK_ANSI_4,     { "space", "--focus", "4" } },
    { kVK_ANSI_5,     { "space", "--focus", "5" } },
    { kVK_ANSI_6,     { "space", "--focus", "6" } },
    { kVK_ANSI_7,     { "space", "--focus", "7" } },
    { kVK_ANSI_8,     { "space", "--focus", "8" } },
    { kVK_ANSI_9,     { "space", "--focus", "9" } },
    { kVK_ANSI_0,     { "space", "--focus", "10" } }
};

static EventHotKeyRef g_overview_hot_key[array_count(overview_keys)];

//
// NOTE: A shortcut can have the same keys. While the overview is open, the arrow keys and the number keys select a space.
//

bool overview_key_pressed(uint16_t key, uint32_t modifiers)
{
    if (g_overview_state != OVERVIEW_STATE_OPEN || modifiers != g_overview_modifiers) return false;

    for (int i = 0; i < array_count(overview_keys); ++i) {
        if (overview_keys[i].key != key) continue;
        command_post(overview_keys[i].arguments);
        return true;
    }
    return false;
}

static OSStatus overview_hot_key_handler(EventHandlerCallRef handler, EventRef event, void *context)
{
    (void) handler;
    (void) context;

    EventHotKeyID hot_key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(hot_key), NULL, &hot_key) != noErr) return eventNotHandledErr;
    if (hot_key.signature != 'yabo' || hot_key.id >= array_count(overview_keys)) return eventNotHandledErr;

    overview_key_pressed(overview_keys[hot_key.id].key, g_overview_modifiers);
    return noErr;
}

static void overview_set_hot_keys(bool enabled)
{
    static bool has_handler;
    if (!has_handler) {
        EventTypeSpec type = { .eventClass = kEventClassKeyboard, .eventKind = kEventHotKeyPressed };
        InstallEventHandler(GetEventDispatcherTarget(), overview_hot_key_handler, 1, &type, NULL, NULL);
        has_handler = true;
    }

    for (int i = 0; i < array_count(overview_keys); ++i) {
        if (g_overview_hot_key[i]) UnregisterEventHotKey(g_overview_hot_key[i]);
        g_overview_hot_key[i] = NULL;

        // NOTE: This fails if a shortcut of yabai has the same keys. The shortcut then calls overview_key_pressed.
        EventHotKeyID hot_key = { .signature = 'yabo', .id = i };
        if (enabled) RegisterEventHotKey(overview_keys[i].key, shortcuts_carbon_modifiers(g_overview_modifiers), hot_key, GetEventDispatcherTarget(), 0, &g_overview_hot_key[i]);
    }
}

static void overview_create_panel(void)
{
    g_overview_panel = [[NSPanel alloc] initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:YES];
    [g_overview_panel setReleasedWhenClosed:NO];
    [g_overview_panel setHidesOnDeactivate:NO];
    [g_overview_panel setOpaque:NO];
    [g_overview_panel setBackgroundColor:[NSColor clearColor]];
    [g_overview_panel setHasShadow:YES];
    [g_overview_panel setLevel:NSPopUpMenuWindowLevel];
    [g_overview_panel setAnimationBehavior:NSWindowAnimationBehaviorNone];
    [g_overview_panel setCollectionBehavior:NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle];

    NSVisualEffectView *background = [[[NSVisualEffectView alloc] initWithFrame:NSZeroRect] autorelease];
    [background setMaterial:NSVisualEffectMaterialPopover];
    [background setState:NSVisualEffectStateActive];
    NSImage *mask = [NSImage imageWithSize:NSMakeSize(41, 41) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:20 yRadius:20] fill];
        return YES;
    }];
    [mask setCapInsets:NSEdgeInsetsMake(20, 20, 20, 20)];
    [mask setResizingMode:NSImageResizingModeStretch];
    [background setMaskImage:mask];

    g_overview_view = [[OverviewView alloc] initWithFrame:NSZeroRect];
    g_overview_view->hovered = -1;
    g_overview_view->icons = [[NSMutableDictionary alloc] init];
    [g_overview_view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [background addSubview:g_overview_view];
    [g_overview_panel setContentView:background];
}

static void overview_show(const struct overview_grid *grid)
{
    if (g_overview_state != OVERVIEW_STATE_OPEN) return;
    if (!grid->count) {
        debug("%s: no grid, Mission Control has no spaces\n", __FUNCTION__);
        return;
    }
    if (!g_overview_panel) overview_create_panel();

    NSRect screen_frame = NSZeroRect;
    NSMutableArray *titles = [NSMutableArray array];
    for (int i = 0; i < grid->display_count; ++i) [titles addObject:[NSString stringWithFormat:@"Display %d", i + 1]];

    for (NSScreen *screen in [NSScreen screens]) {
        uint32_t did = [[[screen deviceDescription] objectForKey:@"NSScreenNumber"] unsignedIntValue];
        if (did == grid->did) screen_frame = [screen frame];
        for (int i = 0; i < grid->display_count; ++i) {
            if (did == grid->display[i].did) [titles replaceObjectAtIndex:i withObject:[screen localizedName]];
        }
    }
    if (NSIsEmptyRect(screen_frame)) {
        debug("%s: no grid, display %u of the active space is not a screen\n", __FUNCTION__, grid->did);
        return;
    }
    debug("%s: %d spaces on display %u\n", __FUNCTION__, grid->count, grid->did);

    NSSize size = [g_overview_view setGrid:grid titles:titles screen:screen_frame.size];
    NSRect frame = NSMakeRect(floor(NSMidX(screen_frame) - size.width / 2), floor(NSMidY(screen_frame) - size.height / 2), size.width, size.height);
    [g_overview_panel setFrame:frame display:YES];
    if ([g_overview_panel isVisible]) return;

    [g_overview_panel setAlphaValue:0];
    [g_overview_panel orderFrontRegardless];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        [context setDuration:[[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion] ? 0 : OVERVIEW_FADE_SECONDS];
        [[g_overview_panel animator] setAlphaValue:1];
    }];
}

static void overview_set_state(enum overview_state state);

static void overview_modifiers_changed(NSEventModifierFlags flags)
{
    overview_set_state(overview_state_for_modifiers(g_overview_state, flags & SHORTCUTS_MOD_MASK, g_overview_modifiers));
}

static void overview_set_state(enum overview_state state)
{
    if (state == g_overview_state) return;
    bool was_open = g_overview_state == OVERVIEW_STATE_OPEN;
    g_overview_state = state;

    // NOTE: A new identifier cancels the wait.
    uint32_t wait_id = ++g_overview_wait_id;

    if (state == OVERVIEW_STATE_WAITING) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, OVERVIEW_DELAY_SECONDS * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (wait_id != g_overview_wait_id) return;
            overview_modifiers_changed([NSEvent modifierFlags]);
            if (wait_id == g_overview_wait_id) overview_set_state(OVERVIEW_STATE_OPEN);
        });
    } else if (state == OVERVIEW_STATE_OPEN) {
        event_loop_post(&g_event_loop, OVERVIEW_ACTION, NULL, OVERVIEW_ACTION_LOAD);
        overview_set_hot_keys(true);

        // NOTE: macOS does not always send the event for the release of a key, for example during secure input.
        g_overview_timer = [[NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
            (void) timer;
            overview_modifiers_changed([NSEvent modifierFlags]);
        }] retain];
    }

    if (was_open) {
        [g_overview_timer invalidate];
        [g_overview_timer release];
        g_overview_timer = nil;
        overview_set_hot_keys(false);
        [g_overview_panel orderOut:nil];
        if (g_overview_view) {
            g_overview_view->hovered = -1;
            [g_overview_view->icons removeAllObjects];
            [g_overview_view cancelDrag];
        }
        event_loop_post(&g_event_loop, OVERVIEW_ACTION, NULL, OVERVIEW_ACTION_CLOSE);
    }
}

//
// NOTE: The keys are part of a shortcut or a drag.
//

static void overview_cancel_wait(void)
{
    if (g_overview_state == OVERVIEW_STATE_WAITING) overview_set_state(OVERVIEW_STATE_BLOCKED);
}

static void overview_input_event(NSEvent *event)
{
    if ([event type] != NSEventTypeFlagsChanged) {
        overview_cancel_wait();
    } else if (!shortcuts_is_paused()) {
        overview_modifiers_changed([event modifierFlags]);
    }
}

static void overview_use_modifiers(uint32_t modifiers)
{
    overview_set_state(OVERVIEW_STATE_IDLE);
    g_overview_modifiers = modifiers;

    for (int i = 0; i < array_count(g_overview_monitor); ++i) {
        if (g_overview_monitor[i]) [NSEvent removeMonitor:g_overview_monitor[i]];
        [g_overview_monitor[i] release];
        g_overview_monitor[i] = nil;
    }
    if (!modifiers) return;

    // NOTE: The first monitor gets the events of the other apps, and the second one gets the events of yabai.
    NSEventMask mask = NSEventMaskFlagsChanged | NSEventMaskKeyDown | NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskScrollWheel;
    g_overview_monitor[0] = [[NSEvent addGlobalMonitorForEventsMatchingMask:mask handler:^(NSEvent *event) {
        overview_input_event(event);
    }] retain];
    g_overview_monitor[1] = [[NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *event) {
        overview_input_event(event);
        return event;
    }] retain];
}

//
// NOTE: Event loop thread.
//

static int g_overview_modifier;
static bool g_overview_is_open;

const char *overview_modifier(void)
{
    return overview_modifiers[g_overview_modifier].value;
}

bool overview_set_modifier(const char *value)
{
    for (int i = 0; i < array_count(overview_modifiers); ++i) {
        if (!string_equals(value, overview_modifiers[i].value)) continue;
        if (i == g_overview_modifier) return true;

        g_overview_modifier = i;
        dispatch_async(dispatch_get_main_queue(), ^{ overview_use_modifiers(overview_modifiers[i].modifiers); });
        return true;
    }
    return false;
}

static void overview_load_windows(struct overview_space *space)
{
    int count = 0;
    uint32_t *window_list = space_window_list(space->sid, &count, false);
    if (!window_list) return;

    // NOTE: yabai moves the windows of a space when the space is visible. Until then, only the layout has the new place.
    struct view *view = space->is_visible ? NULL : space_manager_query_view(&g_space_manager, space->sid);

    for (int i = 0; i < count && space->window_count < OVERVIEW_MAX_WINDOWS; ++i) {
        int connection = 0;
        struct overview_window *window = &space->window[space->window_count];
        if (SLSGetWindowBounds(g_connection, window_list[i], &window->frame) != kCGErrorSuccess) continue;
        if (SLSGetWindowOwner(g_connection, window_list[i], &connection) != kCGErrorSuccess) continue;
        if (SLSConnectionGetPID(connection, &window->pid) != kCGErrorSuccess) continue;
        window->wid = window_list[i];

        struct window_node *node = view && view->root && view->layout != VIEW_FLOAT ? view_find_window_node(view, window->wid) : NULL;
        if (node) {
            struct area area = node->zoom ? window_node_zoom_area(node) : node->area;
            window->frame = CGRectMake(area.x, area.y, area.w, area.h);
        }
        ++space->window_count;
    }
}

static void overview_load(void)
{
    struct overview_grid *grid = calloc(1, sizeof(struct overview_grid));
    if (!grid) return;

    uint64_t active_sid = space_manager_active_space();
    grid->did     = space_display_id(active_sid);
    grid->columns = g_space_manager.space_grid_columns;
    grid->active  = -1;
    debug("%s: active space %llu on display %u\n", __FUNCTION__, active_sid, grid->did);

    // NOTE: Mission Control has the spaces of a display after each other.
    while (grid->count < OVERVIEW_MAX_SPACES) {
        uint64_t sid = space_manager_mission_control_space(grid->count + 1);
        if (!sid) break;

        uint32_t did = space_display_id(sid);
        struct overview_display *display = grid->display_count ? &grid->display[grid->display_count - 1] : NULL;
        if (!display || display->did != did) {
            if (grid->display_count == OVERVIEW_MAX_DISPLAYS) break;
            display = &grid->display[grid->display_count++];
            display->did   = did;
            display->frame = CGDisplayBounds(did);
            display->first = grid->count;

            // NOTE: The display can be gone.
            if (CGRectIsEmpty(display->frame)) {
                debug("%s: no grid, display %u of space %llu has no bounds\n", __FUNCTION__, did, sid);
                free(grid);
                return;
            }
        }
        ++display->count;

        struct overview_space *space = &grid->space[grid->count++];
        space->sid        = sid;
        space->display    = grid->display_count - 1;
        space->is_user    = space_is_user(sid);
        space->is_visible = space_is_visible(sid);
        if (sid == active_sid) grid->active = grid->count - 1;

        struct space_label *label = space_manager_get_label_for_space(&g_space_manager, sid);
        if (label && strlen(label->label) + 8 < sizeof(space->label)) {
            snprintf(space->label, sizeof(space->label), "%d  %s", grid->count, label->label);
        } else {
            snprintf(space->label, sizeof(space->label), "%d", grid->count);
        }
        overview_load_windows(space);
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        overview_show(grid);
        free(grid);
    });
}

static void overview_move_window(struct overview_move *move)
{
    // NOTE: The space can change before this runs.
    if (!space_is_user(move->sid)) return;

    struct window *window = window_manager_find_window(&g_window_manager, move->wid);
    if (window) {
        window_manager_send_window_to_space(&g_space_manager, &g_window_manager, window, move->sid, false);
    } else {
        // NOTE: yabai does not know a window on a space that was not visible yet. It tiles the window later.
        space_manager_move_window_list_to_space(move->sid, &move->wid, 1);
    }

    // NOTE: macOS moves the window later, and there is no event for a window that yabai does not know.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0.15 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (g_overview_state == OVERVIEW_STATE_OPEN) event_loop_post(&g_event_loop, OVERVIEW_ACTION, NULL, OVERVIEW_ACTION_LOAD);
    });
}

void overview_event_handled(enum event_type type)
{
    if (!g_overview_modifier) return;

    // NOTE: Another program, for example skhd, can take the key of a shortcut before yabai sees it.
    if (type == SPACE_CHANGED) dispatch_async(dispatch_get_main_queue(), ^{ overview_cancel_wait(); });
    if (!g_overview_is_open) return;

    switch (type) {
    case SPACE_CHANGED:
    case DISPLAY_CHANGED:
    case SLS_SPACE_CREATED:
    case SLS_SPACE_DESTROYED:
    case WINDOW_CREATED:
    case WINDOW_DESTROYED: overview_load(); break;
    default:               break;
    }
}

static EVENT_HANDLER(OVERVIEW_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);

    switch (param1) {
    case OVERVIEW_ACTION_LOAD:
        g_overview_is_open = true;
        overview_load();
        break;
    case OVERVIEW_ACTION_FOCUS:
        space_manager_focus_space((uint64_t)(uintptr_t) context);
        break;
    case OVERVIEW_ACTION_MOVE:
        overview_move_window(context);
        free(context);
        break;
    case OVERVIEW_ACTION_CLOSE:
        g_overview_is_open = false;
        break;
    }
}
