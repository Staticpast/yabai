#ifndef UPDATES_H
#define UPDATES_H

//
// NOTE: yabai asks GitHub for the latest release one time each day and tells the user. It does not
// install the release, because Homebrew must know which version is installed. All functions run on
// the main thread.
//

void updates_begin(void);
void updates_check_now(void);
void updates_open(void);

bool updates_use_homebrew(void);
bool updates_is_enabled(void);
void updates_set_enabled(bool enabled);
NSString *updates_available_version(void);

#endif
