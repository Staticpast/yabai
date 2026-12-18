#define LAYOUT_TILE_WIDTH  128
#define LAYOUT_TILE_HEIGHT 110

//
// NOTE: The icons of the menu bar. They are templates, so macOS selects the color.
//

static void layout_icon_window(CGFloat x, CGFloat y, CGFloat width, CGFloat height)
{
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x + 0.6, y + 0.6, width - 1.2, height - 1.2) xRadius:1.6 yRadius:1.6];
    [path setLineWidth:1.2];
    [path stroke];
}

static void layout_icon_line(CGFloat x, CGFloat y, CGFloat width)
{
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, width, 1.2) xRadius:0.6 yRadius:0.6] fill];
}

static NSImage *layout_icon(enum menu_bar_kind kind, NSString *description)
{
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 14) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        (void) rect;
        [[NSColor blackColor] set];

        switch (kind) {
        case MENU_BAR_KIND_BSP:
            layout_icon_window(0,    0,   8.2, 14);
            layout_icon_window(9.8,  7.8, 8.2, 6.2);
            layout_icon_window(9.8,  0,   8.2, 6.2);
            break;
        case MENU_BAR_KIND_STACK:
            layout_icon_window(0, 0, 18, 9);
            layout_icon_line(2, 10.4, 14);
            layout_icon_line(4, 12.8, 10);
            break;
        case MENU_BAR_KIND_FULLSCREEN:
            layout_icon_window(0, 0, 18, 14);
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(2.6, 2.6, 12.8, 8.8) xRadius:0.8 yRadius:0.8] fill];
            break;
        default:
            layout_icon_window(0, 4.6, 12, 9.4);

            // NOTE: The front window hides a part of the other window.
            [[NSGraphicsContext currentContext] setCompositingOperation:NSCompositingOperationClear];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.8, -1.2, 14.4, 11.4) xRadius:2.6 yRadius:2.6] fill];
            [[NSGraphicsContext currentContext] setCompositingOperation:NSCompositingOperationSourceOver];
            layout_icon_window(6, 0, 12, 9);
            break;
        }
        return YES;
    }];

    [image setTemplate:YES];
    [image setAccessibilityDescription:description];
    return image;
}

//
// NOTE: A picture of a layout. It is a radio button, so the keyboard and VoiceOver work as usual.
//

@interface LayoutTile : NSButton
{
@public
    NSString *layout;
    CGFloat scale;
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

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        scale = 1;
        [self setButtonType:NSButtonTypeRadio];
    }
    return self;
}

//
// NOTE: The drawing uses these sizes. The menu shows the same picture at a smaller scale.
//

- (NSSize)intrinsicContentSize
{
    return NSMakeSize(LAYOUT_TILE_WIDTH * scale, LAYOUT_TILE_HEIGHT * scale);
}

- (NSRect)pictureRect
{
    return NSMakeRect(4, 4, LAYOUT_TILE_WIDTH - 8, 72);
}

- (NSRect)focusRingMaskBounds
{
    NSRect rect = [self pictureRect];
    return NSMakeRect(rect.origin.x * scale, rect.origin.y * scale, rect.size.width * scale, rect.size.height * scale);
}

- (void)drawFocusRingMask
{
    [[NSBezierPath bezierPathWithRoundedRect:[self focusRingMaskBounds] xRadius:9 * scale yRadius:9 * scale] fill];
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
    CGContextScaleCTM(context, scale, scale);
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
    [[self title] drawInRect:NSMakeRect(0, NSMaxY(picture) + 7, LAYOUT_TILE_WIDTH, 26) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:(scale < 1 ? [NSFont smallSystemFontSize] : [NSFont systemFontSize]) / scale weight:is_selected ? NSFontWeightSemibold : NSFontWeightRegular],
        NSForegroundColorAttributeName: is_selected ? [NSColor labelColor] : [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: style
    }];

    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
}

//
// NOTE: In a menu, the menu tracks the mouse and can take a quick mouse up before the tracking of the button sees it.
// The tile then acts on the mouse up that the menu sends.
//

- (void)mouseDown:(NSEvent *)event
{
    if (![self enclosingMenuItem]) [super mouseDown:event];
}

- (void)mouseUp:(NSEvent *)event
{
    if (![self enclosingMenuItem]) {
        [super mouseUp:event];
        return;
    }

    if (![self isEnabled]) return;
    if (!NSMouseInRect([self convertPoint:[event locationInWindow] fromView:nil], [self bounds], [self isFlipped])) return;

    [self setState:NSControlStateValueOn];
    [self sendAction:[self action] to:[self target]];
}
@end

//
// NOTE: The layouts in the order of the menu and the settings window.
//

#define LAYOUT_COUNT 3

static const struct { const char *layout; const char *title; const char *help; } layout_info[LAYOUT_COUNT] =
{
    { "bsp",   "Tiled",    "Windows fill the screen side by side" },
    { "stack", "Stacked",  "Windows fill the screen on top of each other" },
    { "float", "Floating", "Yabai does not move your windows" }
};

static LayoutTile *layout_tile(int index, CGFloat scale, id target, SEL action)
{
    LayoutTile *tile = [[[LayoutTile alloc] initWithFrame:NSZeroRect] autorelease];
    tile->scale = scale;
    tile->layout = [[NSString alloc] initWithUTF8String:layout_info[index].layout];
    [tile setTitle:@(layout_info[index].title)];
    [tile setToolTip:@(layout_info[index].help)];
    [tile setAccessibilityHelp:@(layout_info[index].help)];
    [tile setTag:index];
    [tile setTarget:target];
    [tile setAction:action];
    return tile;
}
