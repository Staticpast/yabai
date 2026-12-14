extern struct event_loop g_event_loop;
extern struct space_manager g_space_manager;
extern struct window_manager g_window_manager;
extern char g_config_file[4096];

//
// NOTE: Functions without AppKit or window server calls. The tests use them.
//

static enum menu_bar_kind menu_bar_kind_for_space(bool is_user, bool is_fullscreen, struct view *view)
{
    if (is_fullscreen)     return MENU_BAR_KIND_FULLSCREEN;
    if (!is_user || !view) return MENU_BAR_KIND_UNKNOWN;

    switch (view->layout) {
    case VIEW_BSP:   return MENU_BAR_KIND_BSP;
    case VIEW_STACK: return MENU_BAR_KIND_STACK;
    case VIEW_FLOAT: return MENU_BAR_KIND_FLOAT;
    default:         return MENU_BAR_KIND_UNKNOWN;
    }
}

static struct menu_bar_space menu_bar_space_for_display(const struct menu_bar_state *state, uint32_t did)
{
    for (int i = 0; i < state->count; ++i) {
        if (state->space[i].did == did) return state->space[i];
    }

    if (state->active < state->count) return state->space[state->active];
    return (struct menu_bar_space) { 0 };
}

static bool menu_bar_event_can_change_state(enum event_type type)
{
    switch (type) {
    case SPACE_CHANGED:
    case SLS_SPACE_CREATED:
    case SLS_SPACE_DESTROYED:
    case DISPLAY_ADDED:
    case DISPLAY_REMOVED:
    case DISPLAY_MOVED:
    case DISPLAY_RESIZED:
    case DISPLAY_CHANGED:
    case MISSION_CONTROL_CHECK:
    case SYSTEM_WOKE:
    case APPLICATION_FRONT_SWITCHED:
    case APPLICATION_TERMINATED:
    case APPLICATION_HIDDEN:
    case APPLICATION_VISIBLE:
    case WINDOW_CREATED:
    case WINDOW_DESTROYED:
    case WINDOW_FOCUSED:
    case WINDOW_MINIMIZED:
    case WINDOW_DEMINIMIZED:
    case DAEMON_MESSAGE:
    case SETTINGS_ACTION:
    case MENU_BAR_ACTION: return true;
    default:              return false;
    }
}

//
// NOTE: The path where get_config_file looks first.
//

static bool menu_bar_new_config_path(const char *xdg_home, const char *home, char *buffer, int size)
{
    int length = 0;

    if (xdg_home && *xdg_home) {
        length = snprintf(buffer, size, "%s/yabai/yabairc", xdg_home);
    } else if (home && *home) {
        length = snprintf(buffer, size, "%s/.config/yabai/yabairc", home);
    }

    return length > 0 && length < size;
}

//
// NOTE: Main thread.
//

@interface MenuBar : NSObject <NSApplicationDelegate, NSMenuDelegate>
{
@public
    NSStatusItem *item;
    struct menu_bar_state state;
    enum menu_bar_problem problem;
    bool is_service;
    bool is_enabled;
    bool is_ready;
}
@end

static MenuBar *g_menu_bar;

static NSImage *menu_bar_image(NSString *symbol, NSString *description)
{
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:description];
    [image setTemplate:YES];
    return image;
}

//
// NOTE: Adds a dot at the top right corner. The space around the dot is clear, so that it is visible on the symbol.
//

static NSImage *menu_bar_image_with_dot(NSImage *symbol, NSString *description)
{
    NSSize size = NSMakeSize([symbol size].width + 4, [symbol size].height + 4);
    NSImage *image = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [symbol drawInRect:NSMakeRect(2, 2, [symbol size].width, [symbol size].height)];

        NSRect dot = NSMakeRect(NSMaxX(rect) - 7, NSMaxY(rect) - 7, 6, 6);
        [[NSGraphicsContext currentContext] setCompositingOperation:NSCompositingOperationClear];
        [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(dot, -1.5, -1.5)] fill];
        [[NSGraphicsContext currentContext] setCompositingOperation:NSCompositingOperationSourceOver];
        [[NSColor blackColor] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:dot] fill];
        return YES;
    }];

    [image setTemplate:YES];
    [image setAccessibilityDescription:description];
    return image;
}

static void menu_bar_open_file(const char *path)
{
    // NOTE: -t opens a text editor. Without it, macOS can run an executable file in Terminal.
    pid_t pid;
    char *const args[] = { "/usr/bin/open", "-t", (char *) path, NULL };
    posix_spawn(&pid, args[0], NULL, NULL, args, NULL);
}

@implementation MenuBar
- (void)refresh
{
    bool is_visible = problem != MENU_BAR_PROBLEM_NONE || (is_ready && is_enabled);

    if (!is_visible) {
        if (item) {
            [[NSStatusBar systemStatusBar] removeStatusItem:item];
            [item release];
            item = nil;
        }
        return;
    }

    if (!item) {
        NSMenu *menu = [[[NSMenu alloc] init] autorelease];
        [menu setAutoenablesItems:NO];
        [menu setDelegate:self];

        item = [[[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength] retain];
        [item setMenu:menu];
        [[item button] setToolTip:APP_NAME];
    }

    enum menu_bar_kind kind = menu_bar_space_for_display(&state, 0).kind;
    NSString *description = @"Yabai";
    NSImage *image;

    switch (kind) {
    case MENU_BAR_KIND_BSP:        description = @"Yabai: tiled";            break;
    case MENU_BAR_KIND_STACK:      description = @"Yabai: stacked";          break;
    case MENU_BAR_KIND_FLOAT:      description = @"Yabai: floating";         break;
    case MENU_BAR_KIND_FULLSCREEN: description = @"Yabai: fullscreen space"; break;
    case MENU_BAR_KIND_UNKNOWN:    break;
    }

    if (problem != MENU_BAR_PROBLEM_NONE) {
        image = menu_bar_image(@"exclamationmark.triangle", @"Yabai: needs action");
    } else {
        image = layout_icon(kind, description);
    }

    if (problem == MENU_BAR_PROBLEM_NONE && updates_available_version()) {
        image = menu_bar_image_with_dot(image, [description stringByAppendingString:@", update available"]);
    }
    [[item button] setImage:image];
    [[item button] setAppearsDisabled:problem == MENU_BAR_PROBLEM_NONE && (kind == MENU_BAR_KIND_UNKNOWN || kind == MENU_BAR_KIND_FULLSCREEN)];
}

- (NSMenuItem *)add:(NSString *)title action:(SEL)action to:(NSMenu *)menu
{
    NSMenuItem *menu_item = [menu addItemWithTitle:title action:action keyEquivalent:@""];
    [menu_item setTarget:self];
    [menu_item setEnabled:action != NULL];
    return menu_item;
}

//
// NOTE: macOS draws the state of a menu item on the left. A key equivalent is on the right, and no
// key types this character.
//

- (void)addTickTo:(NSMenuItem *)menu_item
{
    [menu_item setKeyEquivalent:@"✓"];
    [menu_item setKeyEquivalentModifierMask:0];
    [menu_item setAccessibilityLabel:[[menu_item title] stringByAppendingString:@", selected"]];
}

- (void)addSpaceAction:(enum menu_bar_action)action title:(NSString *)title space:(struct menu_bar_space)space checked:(bool)checked to:(NSMenu *)menu
{
    NSMenuItem *menu_item = [self add:title action:@selector(runSpaceAction:) to:menu];
    [menu_item setTag:action];
    [menu_item setRepresentedObject:@(space.sid)];
    if (checked) [self addTickTo:menu_item];
}

- (void)addWindowAction:(enum menu_bar_action)action title:(NSString *)title checked:(bool)checked to:(NSMenu *)menu
{
    NSMenuItem *menu_item = [self add:title action:@selector(runWindowAction:) to:menu];
    [menu_item setTag:action];
    [menu_item setRepresentedObject:@(state.window.wid)];
    if (checked) [self addTickTo:menu_item];
}

- (struct menu_bar_space)clickedSpace
{
    uint32_t did = 0;

    // NOTE: A click opens the menu on the display of the cursor. The keyboard opens it on the active display.
    NSEventType type = [[NSApp currentEvent] type];
    if (type == NSEventTypeLeftMouseDown || type == NSEventTypeRightMouseDown) {
        for (NSScreen *screen in [NSScreen screens]) {
            if (NSMouseInRect([NSEvent mouseLocation], [screen frame], NO)) {
                did = [[[screen deviceDescription] objectForKey:@"NSScreenNumber"] unsignedIntValue];
            }
        }
    }

    return menu_bar_space_for_display(&state, did);
}

- (void)menuNeedsUpdate:(NSMenu *)menu
{
    [menu removeAllItems];
    [menu setShowsStateColumn:NO];

    // NOTE: The user can remove the permission while yabai runs.
    enum menu_bar_problem current = problem;
    if (current == MENU_BAR_PROBLEM_NONE && !AXIsProcessTrusted()) current = MENU_BAR_PROBLEM_ACCESSIBILITY;

    if (current == MENU_BAR_PROBLEM_ACCESSIBILITY) {
        [menu addItem:[NSMenuItem sectionHeaderWithTitle:@"Yabai Needs Your Permission"]];
        [self add:@"Open Accessibility Settings…" action:@selector(openAccessibilitySettings:) to:menu];
    } else if (current == MENU_BAR_PROBLEM_SEPARATE_SPACES) {
        [menu addItem:[NSMenuItem sectionHeaderWithTitle:@"Turn On “Displays have separate Spaces”, Then Log Out"]];
        [self add:@"Open Desktop & Dock Settings…" action:@selector(openSpacesSettings:) to:menu];
    } else {
        NSString *update = updates_available_version();
        if (update) {
            NSMenuItem *update_item = [self add:[@"Update Available: " stringByAppendingString:update] action:@selector(openUpdate:) to:menu];
            if (updates_use_homebrew()) [update_item setSubtitle:@"Copies the Homebrew command"];
            [menu addItem:[NSMenuItem separatorItem]];
        }

        [self addSpaceItemsTo:menu];
        [self addWindowItemsTo:menu];
    }

    [menu addItem:[NSMenuItem separatorItem]];

    if (problem == MENU_BAR_PROBLEM_NONE) {
        [self add:@"Settings…" action:@selector(openSettings:) to:menu];

        if (is_service) {
            NSMenuItem *reload = [self add:@"Reload Config" action:@selector(restart:) to:menu];
            [reload setToolTip:@"Restarts Yabai. Window sizes that you changed by hand are lost."];
        }
    }

    [self addHelpTo:menu];
    [menu addItem:[NSMenuItem separatorItem]];

    [self add:@"About Yabai" action:@selector(showAbout:) to:menu];
    NSMenuItem *quit = [self add:@"Quit Yabai" action:@selector(quit:) to:menu];
    if (is_service) [quit setToolTip:@"Yabai starts again at the next login"];
}

- (void)addSpaceItemsTo:(NSMenu *)menu
{
    struct menu_bar_space space = [self clickedSpace];
    bool is_user = space.kind == MENU_BAR_KIND_BSP || space.kind == MENU_BAR_KIND_STACK || space.kind == MENU_BAR_KIND_FLOAT;

    [self addLayoutTilesTo:menu space:space enabled:is_user];

    if (space.kind == MENU_BAR_KIND_BSP || space.kind == MENU_BAR_KIND_STACK) {
        [self addSpaceAction:MENU_BAR_ACTION_TOGGLE_CENTERED title:@"Center Windows" space:space checked:space.is_centered to:menu];
    }

    if (space.kind == MENU_BAR_KIND_BSP) {
        [self addSpaceAction:MENU_BAR_ACTION_BALANCE title:@"Balance Sizes" space:space checked:false to:menu];
    }
}

- (void)addLayoutTilesTo:(NSMenu *)menu space:(struct menu_bar_space)space enabled:(bool)enabled
{
    static const struct { enum menu_bar_action action; enum menu_bar_kind kind; NSString *title; NSString *layout; } layouts[] = {
        { MENU_BAR_ACTION_LAYOUT_BSP,   MENU_BAR_KIND_BSP,   @"Tiled",    @"bsp" },
        { MENU_BAR_ACTION_LAYOUT_STACK, MENU_BAR_KIND_STACK, @"Stacked",  @"stack" },
        { MENU_BAR_ACTION_LAYOUT_FLOAT, MENU_BAR_KIND_FLOAT, @"Floating", @"float" }
    };

    NSMutableArray *tiles = [NSMutableArray array];
    for (int i = 0; i < array_count(layouts); ++i) {
        LayoutTile *tile = [[[LayoutTile alloc] initWithFrame:NSZeroRect] autorelease];
        tile->scale = 0.6;
        tile->sid = space.sid;
        tile->layout = [layouts[i].layout retain];
        tile->gap = 10;
        tile->padding = 10;
        tile->height_percent = 85;
        tile->is_centered = space.is_centered;
        [tile setTitle:layouts[i].title];
        [tile setTag:layouts[i].action];
        [tile setState:space.kind == layouts[i].kind ? NSControlStateValueOn : NSControlStateValueOff];
        [tile setEnabled:enabled];
        [tile setTarget:self];
        [tile setAction:@selector(layoutSelected:)];
        [tiles addObject:tile];
    }

    NSStackView *row = [NSStackView stackViewWithViews:tiles];
    [row setSpacing:6];
    [row setEdgeInsets:NSEdgeInsetsMake(4, 12, 6, 12)];
    [row setFrameSize:[row fittingSize]];

    NSMenuItem *menu_item = [[[NSMenuItem alloc] init] autorelease];
    [menu_item setView:row];
    [menu addItem:menu_item];
}

- (void)layoutSelected:(LayoutTile *)sender
{
    event_loop_post(&g_event_loop, MENU_BAR_ACTION, (void *)(uintptr_t) sender->sid, (int) [sender tag]);
    [[item menu] cancelTracking];
}

//
// NOTE: The items act on the focused window. They are in the menu only if they have an effect.
//

- (void)addWindowItemsTo:(NSMenu *)menu
{
    NSString *app = state.window.app[0] ? [NSString stringWithUTF8String:state.window.app] : nil;
    enum menu_bar_kind kind = menu_bar_space_for_display(&state, 0).kind;
    bool has_tiles = kind == MENU_BAR_KIND_BSP || kind == MENU_BAR_KIND_STACK;
    if (!app || !has_tiles) return;

    [menu addItem:[NSMenuItem sectionHeaderWithTitle:app]];
    if (state.window.can_tile && !state.window.is_never_tiled) {
        [self addWindowAction:MENU_BAR_ACTION_TOGGLE_FLOAT title:state.window.is_floating ? @"Tile This Window" : @"Float This Window" checked:false to:menu];
    }
    [self addWindowAction:MENU_BAR_ACTION_TOGGLE_NEVER_TILE title:@"Never Tile This App" checked:state.window.is_never_tiled to:menu];
}

- (void)addHelpTo:(NSMenu *)menu
{
    NSMenu *help = [[[NSMenu alloc] init] autorelease];
    [help setAutoenablesItems:NO];

    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (version) [self add:@"Check for Updates…" action:@selector(checkForUpdates:) to:help];
    [self add:@"Documentation" action:@selector(openDocumentation:) to:help];
    [[self add:@"Report a Problem…" action:@selector(reportProblem:) to:help] setToolTip:@"Opens GitHub and copies the log"];

    NSMenuItem *help_item = [self add:@"Help" action:NULL to:menu];
    [help_item setEnabled:YES];
    [help_item setSubmenu:help];
}

//
// NOTE: yabai does not observe its own menus. These events turn off focus follows mouse while the menu is open.
//

- (void)menuWillOpen:(NSMenu *)menu
{
    (void) menu;
    if (problem == MENU_BAR_PROBLEM_NONE) event_loop_post(&g_event_loop, MENU_OPENED, NULL, 0);
}

- (void)menuDidClose:(NSMenu *)menu
{
    (void) menu;
    if (problem == MENU_BAR_PROBLEM_NONE) event_loop_post(&g_event_loop, MENU_CLOSED, NULL, 0);
}

- (void)runSpaceAction:(NSMenuItem *)sender
{
    uint64_t sid = [[sender representedObject] unsignedLongLongValue];
    event_loop_post(&g_event_loop, MENU_BAR_ACTION, (void *)(uintptr_t) sid, (int) [sender tag]);
}

- (void)runWindowAction:(NSMenuItem *)sender
{
    uint32_t wid = [[sender representedObject] unsignedIntValue];
    event_loop_post(&g_event_loop, MENU_BAR_ACTION, (void *)(uintptr_t) wid, (int) [sender tag]);
}

- (void)openAccessibilitySettings:(id)sender
{
    (void) sender;
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

- (void)openSpacesSettings:(id)sender
{
    (void) sender;
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.Desktop-Settings.extension"]];
}

- (void)openUpdate:(id)sender
{
    (void) sender;
    updates_open();
}

- (void)checkForUpdates:(id)sender
{
    (void) sender;
    updates_check_now();
}

- (void)showAbout:(id)sender
{
    (void) sender;
    about_show();
}

- (void)openDocumentation:(id)sender
{
    (void) sender;
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/Staticpast/yabai#readme"]];
}

- (void)openSettings:(id)sender
{
    (void) sender;
    settings_show();
}

//
// NOTE: macOS calls this when the user opens the app while the service runs.
//

- (BOOL)applicationShouldHandleReopen:(NSApplication *)application hasVisibleWindows:(BOOL)has_visible_windows
{
    (void) application;
    (void) has_visible_windows;
    if (problem == MENU_BAR_PROBLEM_NONE) settings_show();
    return NO;
}

//
// NOTE: The link has only details that are safe to send. The log and the window list go to the
// clipboard, so that the user can read them before they are public.
//

- (void)reportProblem:(id)sender
{
    (void) sender;

    if (problem == MENU_BAR_PROBLEM_NONE) {
        event_loop_post(&g_event_loop, MENU_BAR_ACTION, NULL, MENU_BAR_ACTION_REPORT);
    } else {
        [self reportProblemWithWindows:@"Yabai did not start."];
    }
}

- (void)reportProblemWithWindows:(NSString *)windows
{
    NSString *log = [NSString stringWithContentsOfFile:[NSString stringWithFormat:@"/tmp/yabai_%@.err.log", NSUserName()] encoding:NSUTF8StringEncoding error:nil];
    NSArray *lines = [[log stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsSeparatedByString:@"\n"];
    if ([lines count] > 20) lines = [lines subarrayWithRange:NSMakeRange([lines count] - 20, 20)];
    log = [[lines componentsJoinedByString:@"\n"] stringByReplacingOccurrencesOfString:NSHomeDirectory() withString:@"~"];

    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:[NSString stringWithFormat:@"Windows:\n```\n%@\n```\n\nLog:\n```\n%@\n```\n", windows, log ? log : @""] forType:NSPasteboardTypeString];

    NSMutableArray *displays = [NSMutableArray array];
    for (NSScreen *screen in [NSScreen screens]) {
        [displays addObject:[NSString stringWithFormat:@"%.0fx%.0f", [screen frame].size.width, [screen frame].size.height]];
    }

    NSString *layout = @"unknown";
    switch (menu_bar_space_for_display(&state, 0).kind) {
    case MENU_BAR_KIND_BSP:        layout = @"bsp";        break;
    case MENU_BAR_KIND_STACK:      layout = @"stack";      break;
    case MENU_BAR_KIND_FLOAT:      layout = @"float";      break;
    case MENU_BAR_KIND_FULLSCREEN: layout = @"fullscreen"; break;
    case MENU_BAR_KIND_UNKNOWN:    break;
    }

    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *body = [NSString stringWithFormat:@"### What happened?\n\n\n### What did you expect?\n\n\n### Details\n\n"
                                                 "- Yabai: %@\n- macOS: %@\n- Displays: %@\n- Layout: %@\n- Accessibility permission: %@\n\n"
                                                 "### Windows and log\n\n<!-- Yabai copied a list of your windows and its log. Paste here, and remove what you do not want to share. -->\n",
                                                version ? version : @"unknown",
                                                [[NSProcessInfo processInfo] operatingSystemVersionString],
                                                [displays componentsJoinedByString:@", "],
                                                layout,
                                                AXIsProcessTrusted() ? @"yes" : @"no"];

    NSURLComponents *url = [NSURLComponents componentsWithString:@"https://github.com/Staticpast/yabai/issues/new"];
    [url setQueryItems:@[[NSURLQueryItem queryItemWithName:@"body" value:body]]];
    [[NSWorkspace sharedWorkspace] openURL:[url URL]];
}

//
// NOTE: launchd starts the service again only after a failure. Both actions use _exit, because
// the other threads still run.
//

- (void)restart:(id)sender
{
    (void) sender;
    _exit(EXIT_FAILURE);
}

- (void)quit:(id)sender
{
    (void) sender;
    _exit(EXIT_SUCCESS);
}

//
// NOTE: The Dock has its own Quit.
//

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)application
{
    [self quit:application];
    return NSTerminateNow;
}
@end

//
// NOTE: The app has no main menu without the Dock, but Command-W and Command-Q need one.
//

static void menu_bar_create_main_menu(void)
{
    NSMenu *main_menu = [[[NSMenu alloc] init] autorelease];

    NSMenu *app_menu = [[[NSMenu alloc] initWithTitle:APP_NAME] autorelease];
    [[app_menu addItemWithTitle:@"About Yabai" action:@selector(showAbout:) keyEquivalent:@""] setTarget:g_menu_bar];
    [app_menu addItem:[NSMenuItem separatorItem]];
    [[app_menu addItemWithTitle:@"Settings…" action:@selector(openSettings:) keyEquivalent:@","] setTarget:g_menu_bar];
    [app_menu addItem:[NSMenuItem separatorItem]];
    [[app_menu addItemWithTitle:@"Quit Yabai" action:@selector(quit:) keyEquivalent:@"q"] setTarget:g_menu_bar];
    [[main_menu addItemWithTitle:APP_NAME action:NULL keyEquivalent:@""] setSubmenu:app_menu];

    NSMenu *window_menu = [[[NSMenu alloc] initWithTitle:@"Window"] autorelease];
    [window_menu addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    [[main_menu addItemWithTitle:@"Window" action:NULL keyEquivalent:@""] setSubmenu:window_menu];

    [NSApp setMainMenu:main_menu];
}

#define MENU_BAR_DOCK_KEY @"ShowInDock"

bool menu_bar_is_in_dock(void)
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:MENU_BAR_DOCK_KEY];
}

void menu_bar_set_in_dock(bool in_dock)
{
    [[NSUserDefaults standardUserDefaults] setBool:in_dock forKey:MENU_BAR_DOCK_KEY];
    [NSApp setActivationPolicy:in_dock ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory];

    // NOTE: macOS hides the windows of an app that leaves the Dock.
    settings_bring_to_front();
}

static void menu_bar_init(void)
{
    if (g_menu_bar) return;

    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    g_menu_bar = [[MenuBar alloc] init];
    [NSApp setDelegate:g_menu_bar];
    menu_bar_create_main_menu();
    g_menu_bar->is_enabled = true;
}

static void menu_bar_show_problem(enum menu_bar_problem problem)
{
    if (g_menu_bar->problem == problem) return;

    g_menu_bar->problem = problem;
    [g_menu_bar refresh];
}

//
// NOTE: Shows the problem and handles the events of the menu for some time. Use it in a loop
// before [NSApp run]. Only the service calls this function.
//

void menu_bar_wait(enum menu_bar_problem problem, double seconds)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    if (!g_menu_bar) {
        menu_bar_init();
        g_menu_bar->is_service = true;
        [NSApp finishLaunching];
    }

    menu_bar_show_problem(problem);

    NSEvent *event;
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES])) {
        [NSApp sendEvent:event];
    }

    [pool drain];
}

void menu_bar_begin(bool is_service)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    menu_bar_init();
    g_menu_bar->is_service = is_service;
    menu_bar_show_problem(MENU_BAR_PROBLEM_NONE);
    shortcuts_begin();
    if (menu_bar_is_in_dock()) [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

    // NOTE: The config file can turn the item off. Give it time to run, so that the item does not flash.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1.0f * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        g_menu_bar->is_ready = true;
        [g_menu_bar refresh];
        settings_show_at_first_start();
        updates_begin();
    });

    event_loop_post(&g_event_loop, MENU_BAR_ACTION, NULL, MENU_BAR_ACTION_BEGIN);

    [pool drain];
}

//
// NOTE: Event loop thread.
//

static bool g_menu_bar_enabled = true;
static bool g_menu_bar_started;

bool menu_bar_is_enabled(void)
{
    return g_menu_bar_enabled;
}

void menu_bar_set_enabled(bool enabled)
{
    g_menu_bar_enabled = enabled;

    dispatch_async(dispatch_get_main_queue(), ^{
        g_menu_bar->is_enabled = enabled;
        [g_menu_bar refresh];
    });
}

static struct menu_bar_window menu_bar_focused_window(void)
{
    struct menu_bar_window result;
    memset(&result, 0, sizeof(result));

    struct window *window = window_manager_find_window(&g_window_manager, g_window_manager.focused_window_id);

    // NOTE: yabai does not know the focused window until the first focus event after some changes of the front app.
    if (!window) window = window_manager_focused_window(&g_window_manager);

    // NOTE: The front app can have no window that yabai knows, for example the settings window. Use the window before it.
    static uint32_t last_wid;
    if (!window) {
        window = window_manager_find_window(&g_window_manager, last_wid);
        if (window && window_space(window->id) != space_manager_active_space()) window = NULL;
    }
    if (!window || !window->application->name) return result;
    last_wid = window->id;

    result.wid = window->id;
    result.can_tile = window_is_standard(window) && window_level_is_standard(window) && window_can_move(window);
    result.is_floating = window_check_flag(window, WINDOW_FLOAT);

    // NOTE: Do not cut a long name, because the name identifies the app.
    if (strlen(window->application->name) < sizeof(result.app)) {
        snprintf(result.app, sizeof(result.app), "%s", window->application->name);
        NSString *app = [NSString stringWithUTF8String:result.app];
        result.is_never_tiled = app && preferences_is_never_tiled(app);
    }

    return result;
}

static struct menu_bar_state menu_bar_current_state(void)
{
    struct menu_bar_state state;
    memset(&state, 0, sizeof(state));
    state.window = menu_bar_focused_window();

    int count;
    uint32_t *display_list = display_manager_active_display_list(&count);
    if (!display_list) return state;

    uint32_t active_did = display_manager_active_display_id();

    for (int i = 0; i < count && state.count < MENU_BAR_MAX_DISPLAYS; ++i) {
        uint64_t sid = display_space_id(display_list[i]);
        if (!sid) continue;

        if (display_list[i] == active_did) state.active = state.count;

        struct menu_bar_space *space = &state.space[state.count++];
        space->did  = display_list[i];
        space->sid  = sid;

        struct view *view = space_manager_query_view(&g_space_manager, sid);
        space->kind = menu_bar_kind_for_space(space_is_user(sid), space_is_fullscreen(sid), view);
        space->is_centered = view && view_is_centered(view);
    }

    return state;
}

void menu_bar_event_handled(enum event_type type)
{
    static struct menu_bar_state last_state;

    if (!g_menu_bar_started) return;
    preferences_event_handled(type);
    if (!menu_bar_event_can_change_state(type)) return;

    struct menu_bar_state state = menu_bar_current_state();
    if (memcmp(&state, &last_state, sizeof(state)) == 0) return;
    last_state = state;

    dispatch_async(dispatch_get_main_queue(), ^{
        g_menu_bar->state = state;
        [g_menu_bar refresh];
    });
}

static void menu_bar_set_layout(uint64_t sid, enum view_type layout)
{
    // NOTE: A new layout clears the tree. Do not lose the splits when the layout stays the same.
    struct view *view = space_manager_find_view(&g_space_manager, sid);
    if (view->layout != layout) space_manager_set_layout_for_space(&g_space_manager, sid, layout);
}

//
// NOTE: The list has no window titles, because they can be private.
//

static NSString *menu_bar_window_description(struct window *window)
{
    char *role = window_role_ts(window);
    char *subrole = window_subrole_ts(window);

    return [NSString stringWithFormat:@"%u %s: space %llu, %s%s%s, %s/%s, %.0fx%.0f at %.0f,%.0f\n",
                                      window->id,
                                      window->application->name ? window->application->name : "unknown",
                                      window_space(window->id),
                                      window_manager_find_managed_window(&g_window_manager, window) ? "in layout" : "not in layout",
                                      window_check_flag(window, WINDOW_FLOAT) ? ", floating" : "",
                                      window_check_flag(window, WINDOW_MINIMIZE) ? ", minimized" : "",
                                      role ? role : "unknown", subrole ? subrole : "unknown",
                                      window->frame.size.width, window->frame.size.height, window->frame.origin.x, window->frame.origin.y];
}

static void menu_bar_report(void)
{
    NSMutableString *windows = [NSMutableString string];

    table_for (struct window *window, g_window_manager.window, {
        [windows appendString:menu_bar_window_description(window)];
    })

    dispatch_async(dispatch_get_main_queue(), ^{
        [g_menu_bar reportProblemWithWindows:windows];
    });
}

static EVENT_HANDLER(MENU_BAR_ACTION)
{
    debug("%s: %d\n", __FUNCTION__, param1);
    g_menu_bar_started = true;

    if (param1 == MENU_BAR_ACTION_BEGIN) {
        preferences_begin();
        return;
    }

    if (param1 == MENU_BAR_ACTION_REPORT) {
        menu_bar_report();
        return;
    }

    if (param1 == MENU_BAR_ACTION_TOGGLE_FLOAT || param1 == MENU_BAR_ACTION_TOGGLE_NEVER_TILE) {
        struct window *window = window_manager_find_window(&g_window_manager, (uint32_t)(uintptr_t) context);
        if (!window || !window->application->name) return;

        if (param1 == MENU_BAR_ACTION_TOGGLE_FLOAT) {
            window_manager_make_window_floating(&g_space_manager, &g_window_manager, window, !window_check_flag(window, WINDOW_FLOAT), false);
        } else {
            NSString *app = [NSString stringWithUTF8String:window->application->name];
            if (app) preferences_toggle_never_tile(app);
        }
        return;
    }

    // NOTE: The space can be gone, because the menu was open for some time.
    uint64_t sid = (uint64_t)(uintptr_t) context;
    if (!sid || !space_is_visible(sid) || !space_is_user(sid)) return;

    switch (param1) {
    case MENU_BAR_ACTION_LAYOUT_BSP:   menu_bar_set_layout(sid, VIEW_BSP);   break;
    case MENU_BAR_ACTION_LAYOUT_STACK: menu_bar_set_layout(sid, VIEW_STACK); break;
    case MENU_BAR_ACTION_LAYOUT_FLOAT: menu_bar_set_layout(sid, VIEW_FLOAT); break;
    case MENU_BAR_ACTION_BALANCE:
        space_manager_balance_space(&g_space_manager, sid, SPLIT_X | SPLIT_Y);
        break;
    case MENU_BAR_ACTION_TOGGLE_CENTERED:
        space_manager_toggle_centered_for_space(&g_space_manager, sid);
        break;
    }
}
