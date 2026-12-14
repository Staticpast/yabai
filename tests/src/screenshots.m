//
// Makes the pictures of the settings window for the README: screenshots <folder>
//

unsigned char __src_osax_payload[1];
unsigned int __src_osax_payload_len;
unsigned char __src_osax_loader[1];
unsigned int __src_osax_loader_len;

#include "../../src/manifest.m"

static BOOL screenshots_yes(id self, SEL command)
{
    (void) self;
    (void) command;
    return YES;
}

static NSDictionary *screenshots_values(void)
{
    static const char *value[SETTING_COUNT] =
    {
        [SETTING_LAYOUT] = "bsp", [SETTING_GAP] = "10", [SETTING_TOP_PADDING] = "10", [SETTING_BOTTOM_PADDING] = "10",
        [SETTING_LEFT_PADDING] = "10", [SETTING_RIGHT_PADDING] = "10", [SETTING_CENTERED] = "on", [SETTING_COLUMN_WIDTH] = "1400",
        [SETTING_CENTERED_HEIGHT] = "0.85", [SETTING_EXTERNAL_BAR] = "off:0:0", [SETTING_FEEDBACK_COLOR] = "0xffd75f5f"
    };

    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (int i = 0; i < SETTING_COUNT; ++i) result[@(i)] = @(value[i] ? value[i] : "off");
    return result;
}

static void screenshots_take(NSWindow *window, NSString *path)
{
    [window setFrameOrigin:NSMakePoint(400, 200)];
    [window orderBack:nil];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.6]];

    NSString *arguments = [NSString stringWithFormat:@"/usr/sbin/screencapture -x -o -l%ld '%@'", (long) [window windowNumber], path];
    printf("%s %s\n", system([arguments UTF8String]) == 0 ? "made" : "could not make", [path UTF8String]);
}

int main(int argc, char **argv)
{
    if (argc != 2) return EXIT_FAILURE;

    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    // NOTE: The window stays behind the other windows. Draw it as the active window.
    static const char *active[] = { "isKeyWindow", "isMainWindow", "hasKeyAppearance", "hasMainAppearance", "_hasActiveAppearance" };
    for (int i = 0; i < array_count(active); ++i) {
        Method method = class_getInstanceMethod([NSWindow class], sel_registerName(active[i]));
        if (method) method_setImplementation(method, (IMP) screenshots_yes);
    }

    NSMutableArray *spaces = [NSMutableArray array];
    for (int i = 1; i <= 3; ++i) [spaces addObject:@{ @"uuid": [@(i) stringValue], @"index": @(i), @"display": @1, @"values": @{} }];
    NSDictionary *apps = @{ @"Calculator": @{ APP_RULE_NEVER_TILE: @YES }, @"Calendar": @{ APP_RULE_SPACE: @"2" }, @"Music": @{ APP_RULE_SPACE: @"3" } };

    static const struct { int pane; const char *name; } pictures[] = { { 0, "settings" }, { 2, "apps" } };
    for (int dark = 0; dark < 2; ++dark) {
        [NSApp setAppearance:[NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua]];

        Settings *settings = [[Settings alloc] init];
        [settings createWindow];
        [settings loadValues:screenshots_values() setAtStart:0 apps:apps spaces:spaces];

        for (int i = 0; i < array_count(pictures); ++i) {
            [settings selectPane:pictures[i].pane];
            [settings fitWindow];
            screenshots_take(settings->window, [NSString stringWithFormat:@"%s/%s-%s.png", argv[1], pictures[i].name, dark ? "dark" : "light"]);
        }
        [settings->window orderOut:nil];
    }

    [pool drain];
    return EXIT_SUCCESS;
}
