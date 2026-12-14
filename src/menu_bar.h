#ifndef MENU_BAR_H
#define MENU_BAR_H

//
// NOTE: The menu bar item lives on the main thread. The event loop thread owns the spaces and the
// views, so it makes a copy of the state that the item needs and sends the copy to the main thread.
// The menu sends its actions to the event loop thread as events.
//

#define APP_NAME @"Yabai by Staticpast"
#define MENU_BAR_MAX_DISPLAYS 16
#define MENU_BAR_MAX_APP_NAME 128

enum menu_bar_kind
{
    MENU_BAR_KIND_UNKNOWN,
    MENU_BAR_KIND_BSP,
    MENU_BAR_KIND_STACK,
    MENU_BAR_KIND_FLOAT,
    MENU_BAR_KIND_FULLSCREEN
};

enum menu_bar_problem
{
    MENU_BAR_PROBLEM_NONE,
    MENU_BAR_PROBLEM_ACCESSIBILITY,
    MENU_BAR_PROBLEM_SEPARATE_SPACES
};

enum menu_bar_action
{
    MENU_BAR_ACTION_BEGIN,
    MENU_BAR_ACTION_LAYOUT_BSP,
    MENU_BAR_ACTION_LAYOUT_STACK,
    MENU_BAR_ACTION_LAYOUT_FLOAT,
    MENU_BAR_ACTION_BALANCE,
    MENU_BAR_ACTION_TOGGLE_CENTERED,
    MENU_BAR_ACTION_TOGGLE_FLOAT,
    MENU_BAR_ACTION_TOGGLE_NEVER_TILE,
    MENU_BAR_ACTION_REPORT
};

struct menu_bar_space
{
    uint64_t sid;
    uint32_t did;
    enum menu_bar_kind kind;
    bool is_centered;
};

//
// NOTE: The focused window. The identifier is zero if yabai does not know the window.
//

struct menu_bar_window
{
    uint32_t wid;
    bool can_tile;
    bool is_floating;
    bool is_never_tiled;
    char app[MENU_BAR_MAX_APP_NAME];
};

struct menu_bar_state
{
    struct menu_bar_window window;
    int active;
    int count;
    struct menu_bar_space space[MENU_BAR_MAX_DISPLAYS];
};

// Main thread.
void menu_bar_wait(enum menu_bar_problem problem, double seconds);
void menu_bar_begin(bool is_service);
bool menu_bar_is_in_dock(void);
void menu_bar_set_in_dock(bool in_dock);

// Event loop thread.
bool menu_bar_is_enabled(void);
void menu_bar_set_enabled(bool enabled);
void menu_bar_event_handled(enum event_type type);

#endif
