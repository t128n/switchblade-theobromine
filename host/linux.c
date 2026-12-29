#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <poll.h>
#include <stdbool.h>
#include <stdio.h>
#include <sys/inotify.h>
#include <time.h>
#include <unistd.h>

#include "host.h"

#define WHO "Switchblade Theobromine"

typedef struct sd_bus sd_bus;
typedef struct sd_bus_message sd_bus_message;

static struct {
    int (*open_system)(sd_bus **);
    int (*open_user)(sd_bus **);
    int (*call_method)(sd_bus *, const char *, const char *, const char *, const char *, void *, sd_bus_message **, const char *, ...);
    int (*read)(sd_bus_message *, const char *, ...);
    int (*process)(sd_bus *, sd_bus_message **);
    int (*get_fd)(sd_bus *);
    sd_bus_message *(*message_unref)(sd_bus_message *);
    sd_bus *(*close)(sd_bus *);
} sd;

static bool load(void) {
    static int loaded = -1;
    if (loaded >= 0) return loaded;
    void *lib = dlopen("libsystemd.so.0", RTLD_NOW);
    // https://github.com/elogind/elogind/releases/tag/v241.1 has the same functions as libsystemd
    if (!lib) lib = dlopen("libelogind.so.0", RTLD_NOW);
    loaded = lib && (sd.open_system = dlsym(lib, "sd_bus_open_system")) && (sd.open_user = dlsym(lib, "sd_bus_open_user")) &&
             (sd.call_method = dlsym(lib, "sd_bus_call_method")) && (sd.read = dlsym(lib, "sd_bus_message_read")) &&
             (sd.process = dlsym(lib, "sd_bus_process")) && (sd.get_fd = dlsym(lib, "sd_bus_get_fd")) &&
             (sd.message_unref = dlsym(lib, "sd_bus_message_unref")) && (sd.close = dlsym(lib, "sd_bus_flush_close_unref"));
    return loaded;
}

static sd_bus *session(void) {
    static sd_bus *bus;
    if (!bus && load() && sd.open_user(&bus) < 0) bus = NULL;
    return bus;
}

// https://systemd.io/INHIBITOR_LOCKS: the lock lasts until this descriptor closes
static int block_sleep(const char *what) {
    sd_bus *bus = NULL;
    sd_bus_message *reply = NULL;
    int lock = -1, borrowed;
    if (!load() || sd.open_system(&bus) < 0) return -1;
    if (sd.call_method(bus, "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "Inhibit", NULL,
                       &reply, "ssss", what, WHO, "Keep Awake is on", "block") >= 0 &&
        sd.read(reply, "h", &borrowed) > 0)
        lock = fcntl(borrowed, F_DUPFD_CLOEXEC, 3);
    sd.message_unref(reply);
    sd.close(bus);
    return lock;
}

static sd_bus *hold_screen(void) {
    sd_bus *bus = NULL;
    if (!load() || sd.open_user(&bus) < 0) return NULL;
    if (sd.call_method(bus, "org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver", "org.freedesktop.ScreenSaver", "Inhibit",
                       NULL, NULL, "ss", WHO, "Keep Awake is on") >= 0)
        return bus;
    sd.close(bus);
    return NULL;
}

int32_t theobromine_keep(int32_t mode) {
    static int sleep_lock = -1;
    static sd_bus *screen;
    int new_lock = -1;
    sd_bus *new_screen = NULL;
    if (mode != SLEEP_ALLOWED) {
        new_lock = block_sleep(mode == SCREEN_AWAKE ? "idle:sleep" : "sleep");
        if (new_lock < 0) return SYSTEM_REFUSED;
        if (mode == SCREEN_AWAKE && !(new_screen = hold_screen())) {
            close(new_lock);
            return SCREEN_REFUSED;
        }
    }
    if (sleep_lock >= 0) close(sleep_lock);
    if (screen) sd.close(screen);
    sleep_lock = new_lock;
    screen = new_screen;
    return KEPT;
}

void theobromine_show(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t mode) {
    char title_text[128], detail_text[256];
    snprintf(title_text, sizeof title_text, "%.*s", (int)title_len, title);
    snprintf(detail_text, sizeof detail_text, "%.*s", (int)detail_len, detail);
    if (!session()) return;
    sd.call_method(session(), "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications",
                   "Notify", NULL, NULL, "susssasa{sv}i", "Keep Awake", 0u,
                   mode == SLEEP_ALLOWED ? "caffeine-cup-empty" : "caffeine-cup-full", title_text, detail_text, 0u, 1u,
                   "x-canonical-private-synchronous", "s", "switchblade-theobromine", 4000);
}

int32_t theobromine_wait(int32_t mode, const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len,
                         const uint8_t *folder, size_t folder_len, uint32_t seconds) {
    (void)status, (void)status_len, (void)badge, (void)badge_len;
    static int changes = -1;
    if (changes < 0) {
        char path[4096];
        snprintf(path, sizeof path, "%.*s", (int)folder_len, folder);
        changes = inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
        inotify_add_watch(changes, path, IN_MOVED_TO);
    }
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    int64_t end = now.tv_sec * 1000 + now.tv_nsec / 1000000 + (int64_t)seconds * 1000;
    for (;;) {
        int handled = 0;
        while (session() && (handled = sd.process(session(), NULL)) > 0) {}
        bool logged_out = handled < 0;
        if (logged_out) return mode == SLEEP_ALLOWED ? TIME_PASSED : USER_ALLOWS_SLEEP;

        clock_gettime(CLOCK_MONOTONIC, &now);
        int64_t left = end - (now.tv_sec * 1000 + now.tv_nsec / 1000000);
        if (left <= 0) return TIME_PASSED;
        struct pollfd on[] = {{.fd = changes, .events = POLLIN}, {.fd = session() ? sd.get_fd(session()) : -1, .events = POLLIN}};
        poll(on, 2, (int)left);
        if (on[0].revents) {
            char events[4096];
            while (read(changes, events, sizeof events) > 0) {}
            return FOLDER_CHANGED;
        }
    }
}
