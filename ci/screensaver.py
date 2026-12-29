"""A stand-in for the desktop's org.freedesktop.ScreenSaver, on a real session bus.

Writes "held" or "released" to the file named by its argument.
"""
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

NAME = "org.freedesktop.ScreenSaver"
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


owned = dbus.service.BusName(NAME, bus)
service = ScreenSaver(bus, "/org/freedesktop/ScreenSaver")
log("ready")
GLib.MainLoop().run()
