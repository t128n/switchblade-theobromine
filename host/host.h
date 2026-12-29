// What Keep Awake needs from the operating system. Each system implements it in one file.
// Only the session process calls this, from its main thread. Text is UTF-8 and not NUL-terminated.
#pragma once

#include <stddef.h>
#include <stdint.h>

typedef enum { SLEEP_ALLOWED, SYSTEM_AWAKE, SCREEN_AWAKE } Mode;
typedef enum { KEPT, SYSTEM_REFUSED, SCREEN_REFUSED } Kept;
typedef enum { TIME_PASSED, FOLDER_CHANGED, USER_ALLOWS_SLEEP, USER_SWITCHES_SCREEN } Event;

// Replaces the stay-awake request. After a refusal, the one before stays active.
// The system also drops the request when the process ends, however it ends.
int32_t theobromine_keep(int32_t mode);

// Shows a message for about two seconds, without waiting. It replaces the message before.
void theobromine_show(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t mode);

// Shows the icon unless `mode` is SLEEP_ALLOWED, then waits for the first Event. A change in
// `folder` counts from the first call on, also between calls.
int32_t theobromine_wait(int32_t mode, const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len,
                         const uint8_t *folder, size_t folder_len, uint32_t seconds);

#ifdef _WIN32
// Starts this program with the argument "session", outside the job object that ends with the command.
int32_t theobromine_start_session(void);
#endif
