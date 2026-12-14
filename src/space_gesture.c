//
// NOTE: On macOS 27, the Dock ignores a swipe event without the raw data of the trackpad (IOHID). This file
// adds that data to the event.
//
// :Attribution
// https://github.com/jurplel/InstantSpaceSwitcher (Sources/ISS/event_serialize.c and Sources/ISS/ISS.c)
//
// MIT License
//
// Copyright (c) 2026 jurplel
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//

#define SPACE_GESTURE_TIMEOUT_MS 1000.0f

#define SPACE_GESTURE_PHASE_BEGAN   1
#define SPACE_GESTURE_PHASE_CHANGED 2
#define SPACE_GESTURE_PHASE_ENDED   4

// NOTE: The smallest progress that is not zero, so that there is nothing to animate. The velocity switches the space.
#define SPACE_GESTURE_PROGRESS   0.000016
#define SPACE_GESTURE_VELOCITY   9999.0
#define SPACE_GESTURE_POSITION   0.1
#define SPACE_GESTURE_DATA_FIELD 4205

#pragma pack(push, 1)
struct space_gesture_data
{
    uint64_t timestamp;
    uint64_t sender_id;
    uint32_t options;
    uint32_t attribute_length;
    uint32_t event_count;

    struct
    {
        uint32_t size;
        uint32_t type;
        uint32_t options;
        uint32_t depth;
        int32_t position[3];
        uint32_t mask;
        uint16_t motion;
        uint16_t flavor;
        int32_t progress;
    } swipe;

    // NOTE: Only the last phase has a velocity.
    struct
    {
        uint32_t size;
        uint32_t type;
        uint32_t options;
        uint32_t depth;
        int32_t velocity[3];
    } velocity;
};
#pragma pack(pop)

_Static_assert(offsetof(struct space_gesture_data, swipe) == 28, "unexpected layout of the IOHID header");
_Static_assert(offsetof(struct space_gesture_data, velocity) == 68, "unexpected layout of the IOHID swipe");
_Static_assert(sizeof(struct space_gesture_data) == 96, "unexpected layout of the IOHID velocity");

static int32_t space_gesture_fixed(double value)
{
    int32_t result = (int32_t)(value * 65536.0);
    if (result == 0 && value != 0.0) return value > 0.0 ? 1 : -1;
    return result;
}

//
// NOTE: Returns the number of bytes to use.
//

static int space_gesture_data(struct space_gesture_data *data, uint64_t timestamp, int phase, double sign)
{
    bool is_last = phase == SPACE_GESTURE_PHASE_ENDED;

    memset(data, 0, sizeof(struct space_gesture_data));
    data->timestamp         = timestamp;
    data->event_count       = is_last ? 2 : 1;
    data->swipe.size        = sizeof(data->swipe);
    data->swipe.type        = /* kIOHIDEventTypeDockSwipe */ 23;
    data->swipe.options     = (uint32_t) phase << 24;
    data->swipe.position[0] = space_gesture_fixed(SPACE_GESTURE_POSITION);
    data->swipe.motion      = /* kCGGestureMotionHorizontal */ 1;
    data->swipe.flavor      = /* kIOHIDGestureFlavorDockPrimary */ 3;
    data->swipe.progress    = space_gesture_fixed(sign * SPACE_GESTURE_PROGRESS);
    if (!is_last) return offsetof(struct space_gesture_data, velocity);

    data->velocity.size        = sizeof(data->velocity);
    data->velocity.type        = /* kIOHIDEventTypeVelocity */ 9;
    data->velocity.depth       = 1;
    data->velocity.velocity[0] = space_gesture_fixed(sign * SPACE_GESTURE_VELOCITY);
    return sizeof(struct space_gesture_data);
}

//
// NOTE: There is no function to set the raw data. Add it to the serialized event, after a tag with the
// size and the number of the field.
//

static CGEventRef space_gesture_copy_event_with_data(CGEventRef event, struct space_gesture_data *data, int size)
{
    CFDataRef serialized = CGEventCreateData(NULL, event);
    if (!serialized) return NULL;

    CGEventRef result = NULL;
    static const uint8_t version[] = { 0, 0, 0, 2 };
    if (CFDataGetLength(serialized) >= (CFIndex) sizeof(version) && memcmp(CFDataGetBytePtr(serialized), version, sizeof(version)) == 0) {
        uint8_t tag[] = { size >> 8, size & 0xff, SPACE_GESTURE_DATA_FIELD >> 8, SPACE_GESTURE_DATA_FIELD & 0xff };
        CFMutableDataRef bytes = CFDataCreateMutableCopy(NULL, 0, serialized);
        CFDataAppendBytes(bytes, tag, sizeof(tag));
        CFDataAppendBytes(bytes, (const uint8_t *) data, size);
        result = CGEventCreateFromData(NULL, bytes);
        CFRelease(bytes);
    }

    CFRelease(serialized);
    return result;
}

static CGEventRef space_gesture_create_event(int phase, double sign)
{
    CGEventRef event = CGEventCreate(NULL);
    if (!event) return NULL;

    uint64_t timestamp = CGEventGetTimestamp(event);
    if (!timestamp) timestamp = mach_absolute_time();

    CGEventSetIntegerValueField(event, /* kCGSEventTypeField            */  55, /* kCGSEventDockControl       */ 30);
    CGEventSetIntegerValueField(event, /* kCGEventGestureHIDType        */ 110, /* kIOHIDEventTypeDockSwipe   */ 23);
    CGEventSetIntegerValueField(event, /* kCGEventGestureSwipeMotion    */ 123, /* kCGGestureMotionHorizontal */  1);
    CGEventSetDoubleValueField(event,  /* kCGEventGestureSwipeProgress  */ 124, sign * SPACE_GESTURE_PROGRESS);
    CGEventSetDoubleValueField(event,  /* kCGEventGestureSwipePositionX */ 125, SPACE_GESTURE_POSITION);
    CGEventSetIntegerValueField(event, /* kCGEventGesturePhase          */ 132, phase);
    CGEventSetIntegerValueField(event, /* kCGEventGesturePhaseAlias     */ 134, phase);
    CGEventSetDoubleValueField(event,  /* kCGEventGestureZoomDeltaY     */ 138, 3.0);
    CGEventSetDoubleValueField(event,  /* kCGEventSourceUnixProcessID   */ 169, (double) mach_absolute_time());
    if (phase == SPACE_GESTURE_PHASE_ENDED) {
        CGEventSetDoubleValueField(event, /* kCGEventGestureSwipeVelocityX */ 129, sign * SPACE_GESTURE_VELOCITY);
    }

    struct space_gesture_data data;
    int size = space_gesture_data(&data, timestamp, phase, sign);
    CGEventRef result = space_gesture_copy_event_with_data(event, &data, size);
    CFRelease(event);
    return result;
}

//
// NOTE: The Dock applies the natural scrolling option to the direction.
//

static double space_gesture_sign(bool is_right)
{
    Boolean is_valid = false;
    CFPreferencesAppSynchronize(kCFPreferencesAnyApplication);
    Boolean is_natural = CFPreferencesGetAppBooleanValue(CFSTR("com.apple.swipescrolldirection"), kCFPreferencesAnyApplication, &is_valid);
    return is_right == (!is_valid || is_natural) ? -1.0 : 1.0;
}

static bool space_gesture_post(int step_count, bool is_right)
{
    static const int phase[] = { SPACE_GESTURE_PHASE_BEGAN, SPACE_GESTURE_PHASE_CHANGED, SPACE_GESTURE_PHASE_ENDED };
    double sign = space_gesture_sign(is_right);
    bool result = true;

    for (int i = 0; i < step_count && result; ++i) {
        CGEventRef event[array_count(phase)][2] = {0};

        // NOTE: Make all events of a swipe before the first one is posted. The Dock waits for the last phase.
        for (int j = 0; j < array_count(phase); ++j) {
            event[j][0] = space_gesture_create_event(phase[j], sign);

            // NOTE: The Dock ignores a swipe event without a gesture event after it.
            event[j][1] = CGEventCreate(NULL);
            if (event[j][1]) CGEventSetIntegerValueField(event[j][1], /* kCGSEventTypeField */ 55, /* kCGSEventGesture */ 29);
            if (!event[j][0] || !event[j][1]) result = false;
        }

        for (int j = 0; j < array_count(phase); ++j) {
            for (int k = 0; k < 2; ++k) {
                if (result) CGEventPost(kCGSessionEventTap, event[j][k]);
                if (event[j][k]) CFRelease(event[j][k]);
            }
        }
    }

    return result;
}

static uint64_t g_space_gesture_sid;
static uint64_t g_space_gesture_time;

//
// NOTE: If macOS ignores the swipe, there is no end, so do not wait for a long time. Always log this, because
// it is rare and the cause is not known. The space can also be visible for too short a time to see it here.
//

bool space_gesture_is_active(void)
{
    if (!g_space_gesture_sid) return false;

    float elapsed = ((float) (read_os_timer() - g_space_gesture_time)) * (1000.0f / (float) read_os_freq());
    if (elapsed < SPACE_GESTURE_TIMEOUT_MS) {
        debug("%s: the switch to space %lld is not complete after %.0f ms\n", __FUNCTION__, g_space_gesture_sid, elapsed);
        return true;
    }

    warn("yabai: the switch to space %d was not confirmed after %.0f ms\n", space_manager_mission_control_index(g_space_gesture_sid), elapsed);
    g_space_gesture_sid = 0;
    return false;
}

bool space_gesture_start(uint64_t sid, int step_count, bool is_right)
{
    if (!space_gesture_post(step_count, is_right)) {
        warn("yabai: could not create the swipe to focus a space\n");
        return false;
    }

    g_space_gesture_sid  = sid;
    g_space_gesture_time = read_os_timer();
    return true;
}

void space_gesture_space_changed(void)
{
    // NOTE: A switch can go through other spaces.
    if (g_space_gesture_sid && space_is_visible(g_space_gesture_sid)) g_space_gesture_sid = 0;
}
