"""Desktop repairs must preserve bytes outside the selected metadata."""
from pathlib import Path
import sys
import tempfile
import unittest

from gi.repository import GLib, GioUnix

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'shell/assets'))
from desktop_fixes import propose, validate_target

ID = 'org.example.HicsFixture.desktop'
ENTRY = b'[Desktop Entry]\nType=Application\nName=Probe\nExec=/usr/bin/true %U\n'


class DesktopFixes(unittest.TestCase):
    def assert_fix(self, key, before, action, after):
        self.assertEqual(propose(ID, key, before), (action, after))
        self.assertIsNone(propose(ID, key, after))
        self.assertTrue(validate_target(action, after))
        parsed = GLib.KeyFile.new()
        parsed.load_from_bytes(GLib.Bytes.new(after), GLib.KeyFileFlags.NONE)
        self.assertEqual(GioUnix.DesktopAppInfo.new_from_keyfile(parsed).get_executable(), '/usr/bin/true')

    def test_bom(self):
        raw = b'# Original\r\n' + ENTRY.replace(b'\n', b'\r\n')
        self.assert_fix('invalid', b'\xef\xbb\xbf'+raw, 'desktop_bom', raw)

    def test_preserve_actions_comments_translations(self):
        extra = b'Name[es]=Prueba\n# comment\nX-Vendor=keep\n[Desktop Action Help]\nName=Help\nExec=help'
        self.assert_fix('invalid', ENTRY+b'Name=Probe\n'+extra, 'desktop_duplicates', ENTRY+extra)
        self.assertIsNone(propose(ID, 'invalid', ENTRY+b'Name=Other\n'+extra))
        self.assertIsNone(propose(ID, 'invalid', ENTRY+ENTRY))

    def test_name(self):
        localized = 'Name[ru]=Пример\r\n'.encode()
        raw = ENTRY.replace(b'Name=Probe\n', localized)
        expected = ENTRY.replace(b'Name=Probe\n', 'Name=Пример\r\n'.encode() + localized)
        self.assert_fix('invalid', raw, 'desktop_name', expected)
        self.assertIsNone(propose(ID, 'invalid', raw+b'Name[es]=Prueba\n'))

    def test_paths(self):
        with tempfile.TemporaryDirectory(prefix='hics path ') as path:
            literal = path.encode()
            after = ENTRY+b'Path='+literal+b'\n'
            self.assert_fix('folder', ENTRY+b'Path="'+literal+b'"\n', 'desktop_path', after)
        self.assertFalse(validate_target('desktop_path', after))
        self.assert_fix('tryexec', ENTRY+b'TryExec="/usr/bin/true"', 'desktop_tryexec', ENTRY+b'TryExec=/usr/bin/true')
        self.assertIsNone(propose(ID, 'tryexec', ENTRY+b'TryExec="/usr/bin/false"'))
        self.assertFalse(validate_target('desktop_tryexec', ENTRY+b'TryExec=/usr/bin'))

    def test_opt_out_and_ambiguous_values(self):
        for line in (b'Hidden=true', b'X-systemd-skip=true', b'NotShowIn=GNOME;', b'OnlyShowIn=KDE;',
                     b'DBusActivatable=true', b'X-GNOME-Autostart-enabled=false', b'AutostartCondition=foo',
                     b'X-GNOME-Autostart-Phase=Panel', b'Exec=other', b'Bad', b'X-Test=\xff', b'X-Test=\0'):
            with self.subTest(line=line):
                self.assertIsNone(propose(ID, 'invalid', b'\xef\xbb\xbf'+ENTRY+line))
        for path in (b'"$HOME"', b'"/var/../tmp"', b'/tmp', b'"relative"', b'"/tmp" --arg'):
            self.assertIsNone(propose(ID, 'folder', ENTRY+b'Path='+path))
        self.assertIsNone(propose('../bad.desktop', 'invalid', b'\xef\xbb\xbf'+ENTRY))
        self.assertIsNone(propose(ID, 'desktop', b'\xef\xbb\xbf'+ENTRY))


if __name__ == '__main__':
    unittest.main()
