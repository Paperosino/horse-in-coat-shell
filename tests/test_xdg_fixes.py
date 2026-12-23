"""Private fixtures only, never touch the user's real desktop directories."""
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'shell/assets'))
import xdg_fixes as xdg


class XDGTest(unittest.TestCase):
    def setUp(self):
        tmp = self.enterContext(tempfile.TemporaryDirectory())
        self.home = Path(tmp)
        self.runtime = self.home/'runtime'
        self.runtime.mkdir(mode=0o700)
        self.enterContext(patch.dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=str(self.runtime), clear=True))

    def test_exact_missing_leaf_and_recheck(self):
        (self.home/'.local').mkdir()
        for key in ('xdg-config', 'xdg-state', 'xdg-data', 'xdg-cache', 'font-cache', 'gtk-cache', 'qml-dir', 'pulse-dir'):
            with self.subTest(key=key):
                path = xdg.path_for(key)
                path.parent.mkdir(parents=True, exist_ok=True)
                name = 'pipewire-pulse.service' if key == 'pulse-dir' else 'hics'
                self.assertEqual(xdg.classify(f"GLib: Error opening directory ‘{path}’: No such file or directory"), key)
                self.assertEqual(xdg.propose(name, key), ('mkdir', path))
                self.assertFalse(path.exists())
                path.mkdir()
                self.assertIsNone(xdg.propose(name, key))

    def test_runtime_is_not_modified(self):
        for line in ('QStandardPaths: wrong permissions on runtime directory /run/user/5, 0755 instead of 0700',
                     'XDG_RUNTIME_DIR (/tmp/other) is not owned by us (uid 1), but by uid 2!',
                     'server: no runtime dir found. Set one of PIPEWIRE_RUNTIME_DIR, XDG_RUNTIME_DIR or USERPROFILE',
                     'could not find a suitable runtime directory in$PULSE_RUNTIME_PATH and $XDG_RUNTIME_DIR'):
            self.assertEqual(xdg.classify(line), 'xdg-runtime')
        self.assertIsNone(xdg.propose('pipewire.service','xdg-runtime'))
        self.assertIsNone(xdg.propose('sample','pulse-dir'))
        self.runtime.chmod(0o755)
        self.assertIsNone(xdg.propose('pipewire-pulse.service','pulse-dir'))

    def test_pulse_and_localized_diagnostics(self):
        self.assertEqual(xdg.classify(f'Failed to create secure directory ({self.runtime}/pulse): No such file or directory'), 'pulse-dir')
        self.assertEqual(xdg.classify(f'mkdir() {self.runtime}/pulse failed: No such file or directory'), 'pulse-dir')
        self.assertEqual(xdg.classify(f'Ошибка создания каталога {self.home}/.config: Нет такого файла или каталога'), 'xdg-config')
        self.assertEqual(xdg.classify(f'Ошибка при открытии каталога «{self.home}/.config»: Нет такого файла или каталога'), 'xdg-config')
        os.environ['PULSE_RUNTIME_PATH'] = '/custom'
        self.assertIsNone(xdg.propose('pulseaudio.service','pulse-dir'))

    def test_location_overrides_and_symlinks(self):
        self.assertIsNone(xdg.propose('sample', 'xdg-data'))  # no .local parent
        for invalid in ('relative', '/outside-home', str(self.home/'..'/'child'), str(self.home)):
            with patch.dict(os.environ, XDG_CACHE_HOME=invalid):
                self.assertIsNone(xdg.propose('sample', 'xdg-cache'))
        leaf = self.home/'new cache'
        with patch.dict(os.environ, XDG_CACHE_HOME=str(leaf)):
            self.assertEqual(xdg.propose('sample', 'xdg-cache'), ('mkdir',leaf))
            leaf.symlink_to(self.home/'missing')
            self.assertIsNone(xdg.propose('sample', 'xdg-cache'))
            leaf.unlink()
            leaf.symlink_to(self.runtime)
            self.assertIsNone(xdg.propose('sample', 'font-cache'))
        self.home.chmod(0o777)
        self.assertIsNone(xdg.propose('sample', 'xdg-config'))

    def test_unrelated_errors(self):
        for line in (f'Error creating directory {self.home}/.config: Permission denied',
                     f'Error opening directory {self.home}/.cache/other: No such file or directory',
                     f'Error opening directory {self.home}/.cache/../.config: No such file or directory',
                     'Fontconfig error: No writable cache directories',
                     'Failed to open directory /tmp/session: No such file or directory',
                     'No such file or directory', 'XDG_RUNTIME_DIR=/run/user/123'):
            self.assertEqual(xdg.classify(line), '')
        self.assertIsNone(xdg.propose('sample', '../../other'))


if __name__ == '__main__':
    unittest.main()
