//
// NOTE: The About window. The MIT License needs the copyright notice of the original author, and
// LICENSE.txt in the app has it. Keep the credit here too.
//

@interface About : NSObject
{
@public
    NSWindow *window;
}
@end

static About *g_about;

@implementation About
- (NSTextField *)label:(NSString *)text font:(NSFont *)font color:(NSColor *)color
{
    NSTextField *label = [NSTextField labelWithString:text];
    [label setFont:font];
    [label setTextColor:color];
    return label;
}

- (NSButton *)link:(NSString *)title url:(NSString *)url
{
    NSButton *button = [NSButton buttonWithTitle:title target:self action:@selector(openLink:)];
    [button setBezelStyle:NSBezelStyleAccessoryBarAction];
    [button setToolTip:url];
    return button;
}

- (void)openLink:(NSButton *)sender
{
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:[sender toolTip]]];
}

- (NSView *)contentWithIcon:(NSImage *)image version:(NSString *)version
{
    NSImageView *icon = [NSImageView imageViewWithImage:image];
    [icon setImageScaling:NSImageScaleProportionallyUpOrDown];
    [[icon widthAnchor] constraintEqualToConstant:88].active = YES;
    [[icon heightAnchor] constraintEqualToConstant:88].active = YES;

    NSTextField *name = [self label:APP_NAME font:[NSFont systemFontOfSize:17 weight:NSFontWeightSemibold] color:[NSColor labelColor]];
    NSTextField *number = [self label:[@"Version " stringByAppendingString:version] font:[NSFont systemFontOfSize:12] color:[NSColor secondaryLabelColor]];
    NSTextField *copyright = [self label:@"© 2026 Staticpast" font:[NSFont systemFontOfSize:11] color:[NSColor secondaryLabelColor]];
    NSTextField *credit = [self label:@"Based on Yabai by Åsmund Vikane" font:[NSFont systemFontOfSize:11] color:[NSColor tertiaryLabelColor]];

    NSStackView *links = [NSStackView stackViewWithViews:@[
        [self link:@"GitHub" url:@"https://github.com/Staticpast/yabai"],
        [self link:@"License" url:@"https://github.com/Staticpast/yabai/blob/staticpast/LICENSE.txt"]
    ]];
    [links setSpacing:8];

    NSStackView *content = [NSStackView stackViewWithViews:@[icon, name, number, links, copyright, credit]];
    [content setOrientation:NSUserInterfaceLayoutOrientationVertical];
    [content setEdgeInsets:NSEdgeInsetsMake(36, 24, 22, 24)];
    [content setSpacing:4];
    [content setCustomSpacing:10 afterView:icon];
    [content setCustomSpacing:18 afterView:number];
    [content setCustomSpacing:18 afterView:links];
    [[content widthAnchor] constraintEqualToConstant:280].active = YES;
    return content;
}

- (void)show
{
    if (!window) {
        NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        NSView *content = [self contentWithIcon:[NSApp applicationIconImage] version:version ? version : @""];

        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 280, 280) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView backing:NSBackingStoreBuffered defer:YES];
        [window setTitle:@"About Yabai"];
        [window setTitleVisibility:NSWindowTitleHidden];
        [window setTitlebarAppearsTransparent:YES];
        [window setMovableByWindowBackground:YES];
        [window setReleasedWhenClosed:NO];
        [window setCollectionBehavior:NSWindowCollectionBehaviorMoveToActiveSpace];
        [window setContentView:content];
        [window setContentSize:[content fittingSize]];
        [[window standardWindowButton:NSWindowMiniaturizeButton] setHidden:YES];
        [[window standardWindowButton:NSWindowZoomButton] setHidden:YES];
    }

    if (![window isVisible]) [window center];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
    [window makeFirstResponder:nil];
}
@end

static void about_show(void)
{
    if (!g_about) g_about = [[About alloc] init];
    [g_about show];
}
