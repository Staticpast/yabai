#define UPDATES_ENABLED_KEY @"CheckForUpdates"
#define UPDATES_TIME_KEY    @"LastUpdateCheck"
#define UPDATES_VERSION_KEY @"LatestVersion"

#define UPDATES_API_URL     @"https://api.github.com/repos/Staticpast/yabai/releases/latest"
#define UPDATES_RELEASE_URL @"https://github.com/Staticpast/yabai/releases/latest"
#define UPDATES_COMMAND     @"brew upgrade --cask staticpast/tap/yabai && yabai --restart-service"

#define UPDATES_INTERVAL    (24.0 * 60.0 * 60.0)

//
// NOTE: Accepts "8.2.0" and "v8.2.0", and no other text.
//

static bool updates_parse_version(const char *text, int version[3])
{
    int length = 0;
    if (!text) return false;
    if (*text == 'v') ++text;
    if (strspn(text, "0123456789.") != strlen(text)) return false;
    return sscanf(text, "%4d.%4d.%4d%n", &version[0], &version[1], &version[2], &length) == 3 && text[length] == '\0';
}

static bool updates_is_newer(const char *latest, const char *current)
{
    int a[3], b[3];
    if (!updates_parse_version(latest, a) || !updates_parse_version(current, b)) return false;

    for (int i = 0; i < 3; ++i) {
        if (a[i] != b[i]) return a[i] > b[i];
    }

    return false;
}

bool updates_use_homebrew(void)
{
    return directory_exists("/opt/homebrew/Caskroom/yabai");
}

static NSString *updates_current_version(void)
{
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
}

bool updates_is_enabled(void)
{
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:UPDATES_ENABLED_KEY];
    return value ? [value boolValue] : true;
}

NSString *updates_available_version(void)
{
    NSString *latest = [[NSUserDefaults standardUserDefaults] stringForKey:UPDATES_VERSION_KEY];
    if (!updates_is_enabled() || !updates_is_newer([latest UTF8String], [updates_current_version() UTF8String])) return nil;
    return latest;
}

static void updates_show_result(NSString *title, NSString *text, bool has_update)
{
    NSAlert *alert = [[[NSAlert alloc] init] autorelease];
    [alert setMessageText:title];
    [alert setInformativeText:text];
    [alert addButtonWithTitle:has_update ? @"See Update" : @"OK"];
    if (has_update) [alert addButtonWithTitle:@"Later"];

    // NOTE: yabai is not in the Dock, so the user cannot find a message that is behind a window.
    [[alert window] setLevel:NSFloatingWindowLevel];
    [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] == NSAlertFirstButtonReturn && has_update) updates_open();
}

static void updates_did_load(NSString *latest, bool show_result)
{
    int version[3];
    bool is_valid = updates_parse_version([latest UTF8String], version);

    if (is_valid) {
        latest = [NSString stringWithFormat:@"%d.%d.%d", version[0], version[1], version[2]];
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:latest forKey:UPDATES_VERSION_KEY];
        [defaults setObject:[NSDate date] forKey:UPDATES_TIME_KEY];
        [g_menu_bar refresh];
    }

    if (!show_result) return;

    NSString *current = updates_current_version();
    if (!is_valid) {
        updates_show_result(@"Yabai could not check for updates", @"Check your internet connection and try again.", false);
    } else if (updates_is_newer([latest UTF8String], [current UTF8String])) {
        updates_show_result([NSString stringWithFormat:@"Yabai %@ is available", latest], [NSString stringWithFormat:@"You have version %@.", current], true);
    } else {
        updates_show_result(@"Yabai is up to date", [NSString stringWithFormat:@"You have version %@.", current], false);
    }
}

static void updates_load(bool show_result)
{
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:UPDATES_API_URL] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];

    // NOTE: The default value has the version of macOS. GitHub needs only a name.
    [request setValue:@"yabai" forHTTPHeaderField:@"User-Agent"];

    NSURLSession *session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration ephemeralSessionConfiguration]];
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSString *tag = nil;
        if (!error && data && [(NSHTTPURLResponse *) response statusCode] == 200) {
            id release = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([release isKindOfClass:[NSDictionary class]] && [release[@"tag_name"] isKindOfClass:[NSString class]]) tag = release[@"tag_name"];
        }

        // NOTE: The message waits for the user. A block on the main queue would stop the menu bar item
        // until then, so use the run loop.
        [tag retain];
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
            updates_did_load([tag autorelease], show_result);
        });
        CFRunLoopWakeUp(CFRunLoopGetMain());
    }] resume];
    [session finishTasksAndInvalidate];
}

static void updates_check_if_due(void)
{
    if (!updates_is_enabled()) return;

    NSDate *last = [[NSUserDefaults standardUserDefaults] objectForKey:UPDATES_TIME_KEY];
    NSTimeInterval elapsed = [last isKindOfClass:[NSDate class]] ? -[last timeIntervalSinceNow] : UPDATES_INTERVAL;
    if (elapsed >= 0 && elapsed < UPDATES_INTERVAL) return;

    updates_load(false);
}

void updates_check_now(void)
{
    updates_load(true);
}

void updates_set_enabled(bool enabled)
{
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:UPDATES_ENABLED_KEY];
    [g_menu_bar refresh];
    updates_check_if_due();
}

void updates_open(void)
{
    // NOTE: Homebrew must do the update if it installed the app.
    if (updates_use_homebrew()) {
        [[NSPasteboard generalPasteboard] clearContents];
        [[NSPasteboard generalPasteboard] setString:UPDATES_COMMAND forType:NSPasteboardTypeString];
    }

    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:UPDATES_RELEASE_URL]];
}

//
// NOTE: The timer is short, because a timer does not count the time when the Mac sleeps. The check
// itself runs only if the last one is a day old.
//

void updates_begin(void)
{
    // NOTE: A binary outside the app has no version to compare.
    if (!updates_current_version()) return;

    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), 60 * 60 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ updates_check_if_due(); });
    dispatch_resume(timer);
}
