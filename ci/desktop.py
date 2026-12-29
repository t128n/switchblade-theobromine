"""A stand-in for a Linux desktop, on a real session bus: its screen saver and its notifications.

Writes "held", "released" and each notification to the file named by its argument.
"""
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

NAME = "org.freedesktop.ScreenSaver"
NOTIFICATIONS = "org.freedesktop.Notifications"
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()


def log(line):
    with open(sys.argv[1], "a") as f:
        f.write(line + "\n")


class ScreenSaver(dbus.service.Object):
    @dbus.service.method(NAME, in_signature="ss", out_signature="u", sender_keyword="sender")
    def Inhibit(self, app, reason, sender=None):
        def gone(owner):
            if not owner:
                log("released")
                watch.cancel()

        log(f"app={app} reason={reason}")
        log("held")
        watch = bus.watch_name_owner(sender, gone)
        return 7


class Notifications(dbus.service.Object):
    @dbus.service.method(NOTIFICATIONS, in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, replaces, icon, title, detail, actions, hints, timeout):
        assert hints["x-canonical-private-synchronous"] == "switchblade-theobromine" and timeout == 4000
        log(f"notification: {title} | {detail}")
        return 1


owned = [dbus.service.BusName(name, bus) for name in (NAME, NOTIFICATIONS)]
services = [ScreenSaver(bus, "/org/freedesktop/ScreenSaver"), Notifications(bus, "/org/freedesktop/Notifications")]
log("ready")
GLib.MainLoop().run()
