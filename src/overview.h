#ifndef OVERVIEW_H
#define OVERVIEW_H

//
// NOTE: The overview shows the space grid of each display while the user holds the modifier keys. Each
// space is a map of its windows with the icons of the apps, so it does not need the Screen Recording permission.
//
// The main thread has the keys and the panel. The event loop thread reads the spaces and the windows.
//

#define OVERVIEW_MAX_DISPLAYS 8
#define OVERVIEW_MAX_SPACES   64
#define OVERVIEW_MAX_WINDOWS  24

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

// Main thread.
bool overview_key_pressed(uint16_t key, uint32_t modifiers);

// Event loop thread.
const char *overview_modifier(void);
bool overview_set_modifier(const char *value);
void overview_event_handled(enum event_type type);

#endif
