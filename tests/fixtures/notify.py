#!/usr/bin/env python3
"""Send or close a desktop notification on the session bus of the caller.

Tests run this under dbus-run-session, so it only ever reaches a private bus.
Usage: notify.py send '<json>' | notify.py close <id>
"""
import json
import sys
from gi.repository import Gio, GLib

NAME = 'org.freedesktop.Notifications'
PATH = '/org/freedesktop/Notifications'


def call(method, signature, arguments):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    return bus.call_sync(NAME, PATH, NAME, method, GLib.Variant(signature, arguments), None, Gio.DBusCallFlags.NO_AUTO_START, 3000, None)


if __name__ == '__main__':
    if sys.argv[1] == 'close':
        call('CloseNotification', '(u)', (int(sys.argv[2]),))
    else:
        request = json.loads(sys.argv[2])
        hints = {key: GLib.Variant(kind, value) for key, (kind, value) in request.get('hints', {}).items()}
        print(call('Notify', '(susssasa{sv}i)', (
            request.get('app', 'App'), request.get('replaces', 0), request.get('icon', ''), request['summary'],
            request.get('body', ''), request.get('actions', []), hints, request.get('timeout', -1))).unpack()[0])
