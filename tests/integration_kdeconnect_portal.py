"""Check the real backend's D-Bus contract without granting input access.

Usage: python3 tests/integration_kdeconnect_portal.py /path/to/hics-remote-input
"""
import os
from pathlib import Path
import subprocess
import sys
import time

import dbus

BACKEND = 'org.freedesktop.impl.portal.desktop.hicsInput'
FRONTEND = 'org.freedesktop.portal.Desktop'
PATH = '/org/freedesktop/portal/desktop'
IFACE = 'org.freedesktop.impl.portal.RemoteDesktop'


def check(binary):
    bus = dbus.SessionBus()
    assert bus.request_name(FRONTEND) == dbus.bus.REQUEST_NAME_REPLY_PRIMARY_OWNER
    assert bus.request_name('org.kde.kdeconnect') == dbus.bus.REQUEST_NAME_REPLY_PRIMARY_OWNER
    child = subprocess.Popen([binary], env=dict(os.environ, QT_QPA_PLATFORM='offscreen'))
    try:
        until = time.monotonic() + 5
        while not bus.name_has_owner(BACKEND):
            assert child.poll() is None and time.monotonic() < until
            time.sleep(.025)
        obj = bus.get_object(BACKEND, PATH)
        props = dbus.Interface(obj, 'org.freedesktop.DBus.Properties').GetAll(IFACE)
        assert props['version'] >= 2 and props['AvailableDeviceTypes'] == 3
        sender = bus.get_unique_name()[1:].replace('.', '_')
        session = f'{PATH}/session/{sender}/kdeconnect456'
        request = f'{PATH}/request/{sender}/kdeconnect456'
        api = dbus.Interface(obj, IFACE)
        # Even owning both names and using the expected app ID is insufficient.
        app = 'org.kde.kdeconnect.daemon'
        assert api.CreateSession(request, session, app, {})[0] != 0
        assert api.SelectDevices(request, session, app, {'types': dbus.UInt32(7)})[0] != 0
        assert api.Start(request, session, app, '', {})[0] != 0
        try:
            api.ConnectToEIS(session, app, {})
        except dbus.DBusException as error:
            assert error.get_dbus_name() == 'org.freedesktop.DBus.Error.AccessDenied', error
        else:
            raise AssertionError('unapproved client received input descriptor')
        print('PASS: portal capabilities, client identity and premature EIS refusal')
    finally:
        child.terminate()
        child.wait(timeout=5)


if __name__ == '__main__':
    if len(sys.argv) == 2:
        subprocess.run(['dbus-run-session', '--', sys.executable, __file__,
                        '--private', str(Path(sys.argv[1]).resolve(strict=True))],
                       timeout=15, check=True)
    elif len(sys.argv) == 3 and sys.argv[1] == '--private':
        check(sys.argv[2])
    else:
        sys.exit(__doc__)
