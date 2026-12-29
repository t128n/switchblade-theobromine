#pragma once

#include <stddef.h>
#include <stdint.h>

typedef enum { SLEEP_ALLOWED, SYSTEM_AWAKE, SCREEN_AWAKE } Mode;
typedef enum { KEPT, SYSTEM_REFUSED, SCREEN_REFUSED } Kept;
typedef enum { TIME_PASSED, FOLDER_CHANGED, USER_ALLOWS_SLEEP, USER_SWITCHES_SCREEN } Event;

int32_t theobromine_keep(int32_t mode);

void theobromine_show(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t mode);

int32_t theobromine_wait(int32_t mode, const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len,
                         const uint8_t *folder, size_t folder_len, uint32_t seconds);

#ifdef _WIN32
int32_t theobromine_start_session(void);
#endif
