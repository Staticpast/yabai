#ifndef SPACE_GESTURE_H
#define SPACE_GESTURE_H

//
// NOTE: Posts trackpad swipes that go to the next or the previous space without the animation. The swipe
// goes to the display with the pointer.
//

bool space_gesture_post(int step_count, bool is_right);

#endif
