#ifndef APP_INFO_H
#define APP_INFO_H

#define APP_NAME @"Yabai by Staticpast"
#define APP_URL  @"https://github.com/Staticpast/yabai"

//
// NOTE: The version is nil for a binary outside the app.
//

static inline NSString *app_version(void)
{
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
}

static inline void app_open_url(NSString *url)
{
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:url]];
}

static inline void app_open_in_editor(const char *path)
{
    // NOTE: -t opens a text editor. Without it, macOS can run an executable file in Terminal.
    pid_t pid;
    char *const args[] = { "/usr/bin/open", "-t", (char *) path, NULL };
    posix_spawn(&pid, args[0], NULL, NULL, args, NULL);
}

#endif
