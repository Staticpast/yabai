#ifndef OVERVIEW_H
#define OVERVIEW_H

//
// NOTE: The overview shows the space grid of each display while the user holds the modifier keys. Each
// space is a map of its windows with the icons of the apps, so it does not need the Screen Recording permission.
//
// The main thread has the keys and the panel. The event loop thread reads the spaces and the windows.
//

// Main thread.
bool overview_key_pressed(uint16_t key, uint32_t modifiers);

// Event loop thread.
const char *overview_modifier(void);
bool overview_set_modifier(const char *value);
void overview_event_handled(enum event_type type);

#endif
