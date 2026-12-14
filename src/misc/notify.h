#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static bool g_notify_init;
static NSImage *g_notify_img;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface NotifyDelegate : NSObject <NSUserNotificationCenterDelegate>
@end

//
// NOTE: A notification can open the settings window when the user clicks it. macOS keeps a notification after
// yabai stops, so the notification has the name of the action and not a pointer.
//

#define NOTIFY_ACTION_KEY      @"action"
#define NOTIFY_ACTION_SETTINGS @"settings"

void settings_show_general(void);

@implementation NotifyDelegate
- (BOOL)userNotificationCenter:(NSUserNotificationCenter *)center shouldPresentNotification:(NSUserNotification *)notification
{
  return YES;
}

- (void)userNotificationCenter:(NSUserNotificationCenter *)center didActivateNotification:(NSUserNotification *)notification
{
    if ([[notification userInfo][NOTIFY_ACTION_KEY] isEqual:NOTIFY_ACTION_SETTINGS]) settings_show_general();
    [center removeDeliveredNotification:notification];
}
@end

static bool notify_init(void)
{
    [[NSUserNotificationCenter defaultUserNotificationCenter] setDelegate:[NotifyDelegate alloc]];
    g_notify_img = [[[NSWorkspace sharedWorkspace] iconForFile:[[[NSBundle mainBundle] executablePath] stringByResolvingSymlinksInPath]] retain];
    g_notify_init = true;

    return true;
}

static void notify_deliver(NSString *subtitle, NSString *text, NSString *action)
{
    if (!g_notify_init) notify_init();

    NSUserNotification *notification = [[NSUserNotification alloc] init];
    notification.title = @"Yabai by Staticpast";
    notification.subtitle = subtitle;
    notification.informativeText = text;
    if (action) notification.userInfo = @{ NOTIFY_ACTION_KEY: action };
    [notification setValue:g_notify_img forKey:@"_identityImage"];
    [notification setValue:@(false) forKey:@"_identityImageHasBorder"];
    [[NSUserNotificationCenter defaultUserNotificationCenter] deliverNotification:notification];
    [notification release];
}

static void notify(const char *subtitle, const char *format, ...)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    va_list args;
    va_start(args, format);
    notify_deliver([NSString stringWithUTF8String:subtitle], [[[NSString alloc] initWithFormat:[NSString stringWithUTF8String:format] arguments:args] autorelease], nil);
    va_end(args);

    [pool drain];
}

#pragma clang diagnostic pop
