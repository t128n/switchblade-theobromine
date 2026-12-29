// What the user sees while Keep Awake runs, for the systems where Blood needs native UI code.
// Text is UTF-8 and not NUL-terminated.
#pragma once

#include <stddef.h>
#include <stdint.h>

enum {
    THEOBROMINE_NO_UI = -1, // there is no desktop to draw on
    THEOBROMINE_TIME_PASSED = 0,
    THEOBROMINE_ALLOW_SLEEP = 1,
    THEOBROMINE_TOGGLE_SCREEN = 2,
    THEOBROMINE_CLOSE = 3,
};

// Shows a large message in the middle of the screen for a moment, and returns when it is gone.
// A newer message replaces an older one.
int32_t theobromine_announce(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t awake);

// Shows the icon in the menu bar or the notification area, and returns what the user chose from its
// menu, or THEOBROMINE_TIME_PASSED after `seconds`. Call it again to keep the icon.
int32_t theobromine_wait(const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len, int32_t screen_on, uint32_t seconds);

// Asks the process that shows the icon to remove it and end. Returns 0 when there is none to ask.
int32_t theobromine_close(void);
