"""Launch classification must keep unrelated failures and consent failures apart."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'shell/assets'))
from issue_patterns import classify, status


class IssuePatterns(unittest.TestCase):
    def test_manager_exit(self):
        for code, key in [(200, 'folder'), (203, 'missing'), (204, 'memory'), (205, 'limits'),
                          (208, 'unit-io'), (215, 'unit-scheduling'), (217, 'identity'),
                          (224, 'credentials'), (225, 'namespace'), (226, 'namespace'),
                          (228, 'unit-policy'), (233, 'unit-directory'), (241, 'unit-directory'),
                          (243, 'credentials'), (244, 'unit-policy')]:
            with self.subTest(code=code):
                self.assertEqual(status(str(code)), key)
        for code in ('0', '1', '9', '137', '221', '223', '234', '255', '203/EXEC', '2000'):
            self.assertEqual(status(code), '')

    def test_dbus_names_and_portals(self):
        for name, result in [('ServiceUnknown', 'bus-service'), ('NameHasNoOwner', 'bus-service'),
                             ('UnknownObject', 'bus-api'), ('UnknownMethod', 'bus-api'),
                             ('NoReply', 'timeout'), ('Disconnected', 'bus'),
                             ('NoMemory', 'memory'), ('AccessDenied', 'permission'),
                             ('Spawn.PermissionsInvalid', 'permission'), ('Spawn.NoMemory', 'memory')]:
            self.assertEqual(classify('GDBus.Error:org.freedesktop.DBus.Error.'+name+': …'), result)
        self.assertEqual(classify('org.freedesktop.DBus.Error.ServiceUnknown: The name org.freedesktop.portal.Desktop was not provided'), 'portal')
        self.assertEqual(classify('No such interface “org.freedesktop.portal.ScreenCast”'), 'portal')
        self.assertEqual(classify('org.freedesktop.portal.Error.NotAllowed: user denied'), 'permission')
        self.assertEqual(classify('org.freedesktop.DBus.Error.AccessDenied: org.freedesktop.portal.Desktop'), 'permission')
        self.assertEqual(classify('org.freedesktop.DBus.Error.UnknownMethodExtra'), '')

    def test_specific_connections(self):
        for text in ('connect to \'pipewire-0\' failed: No such file or directory',
                     'pa_context_connect() failed: Connection refused',
                     'WirePlumber: не удалось подключиться',
                     'Could not connect to PipeWire'):
            self.assertEqual(classify(text), 'audio')
        self.assertEqual(classify('PipeWire failed to connect: Permission denied'), 'permission')
        self.assertEqual(classify('Invalid MIT-MAGIC-COOKIE-1 key'), 'xwayland')
        self.assertEqual(classify('app: bad interpreter: No such file or directory'), 'interpreter')
        self.assertEqual(classify('Failed to execute: Exec format error'), 'invalid')

    def test_bounded_and_unrelated(self):
        for message in ('', None, 'connection refused', 'PipeWire: started', 'GIO: user cancelled',
                        'wireplumber active\nFTP connection refused', 'org.freedesktop.portal.Desktop available',
                        'a' * 16384 + ' PipeWire: connection refused'):
            self.assertEqual(classify(message), '')


if __name__ == '__main__':
    unittest.main()
