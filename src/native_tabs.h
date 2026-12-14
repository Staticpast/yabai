#ifndef NATIVE_TABS_H
#define NATIVE_TABS_H

//
// NOTE: A native tab is a window. The application shows one window of a tab group and orders out the
// others. Only the selected tab has a tile. The hidden tabs are tracked and have the flag
// WINDOW_TAB_MEMBER. The functions do nothing when the setting window_native_tabs is off.
//

void native_tabs_enable(void);
void native_tabs_disable(void);
void native_tabs_add_hidden(struct application *application);

bool native_tabs_is_outgoing(struct window *outgoing, struct window *incoming);
bool native_tabs_accept_focus(struct window *window);
void native_tabs_promote(struct window *window);

bool native_tabs_window_created(struct window *window);
uint64_t native_tabs_window_space(struct window *window);
bool native_tabs_window_destroyed(struct window *window, struct view *view);
bool native_tabs_window_selected(uint32_t wid);
void native_tabs_window_added_to_space(uint32_t wid);
void native_tabs_window_removed_from_space(uint32_t wid);

#endif
