#ifndef SPACE_GESTURE_H
#define SPACE_GESTURE_H

//
// NOTE: Posts trackpad swipes that go to the next or the previous space without the animation. The swipe
// goes to the display with the pointer.
//

// Event loop thread. Only one switch at a time, because the index of the space is not correct before its end.
bool space_gesture_is_active(void);
bool space_gesture_start(uint64_t sid, int step_count, bool is_right);
void space_gesture_space_changed(void);

#endif
