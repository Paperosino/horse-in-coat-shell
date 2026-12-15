"""The settings importer must only publish complete, locally playable themes."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import wave
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'shell/assets'))
import sound_themes as sounds


class Themes(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        mock = patch.object(sounds, 'DATA', self.base/'user')
        mock.start()
        self.addCleanup(mock.stop)
        self.index = '[Sound Theme]\nName=Local theme\nDirectories=stereo\n'
        self.ogg = (sounds.BASE/'sounds/gnome/click.ogg').read_bytes()

    def archive(self, files):
        path = self.base/'theme.zip'
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('Test/index.theme', self.index)
            for name, data in files.items():
                archive.writestr(name, data)
        return path

    def test_bundled_files(self):
        catalogue = {item['id']:item['files'] for item in sounds.catalogue()}
        self.assertEqual(set(catalogue), {'freedesktop','gnome','ocean','dew'})
        self.assertEqual(set(catalogue['dew']), set(sounds.events()))
        self.assertEqual(len(set(catalogue['dew'].values())), 64)
        for files in catalogue.values():
            for value in files.values():
                self.assertTrue(Path(value).is_file(), value)
        for name in ('gnome','ocean'):
            self.assertIn('message', catalogue[name])

    def test_pack_import_is_repeatable_and_survives_source_removal(self):
        archive = self.archive({'Test/stereo/message-new-instant.ogg':self.ogg})
        key = sounds.import_theme(archive)
        self.assertEqual(sounds.import_theme(archive), key)
        archive.unlink()
        item, = sounds.catalogue()[4:]
        self.assertEqual(item['id'], key)
        self.assertEqual(item['name'], 'Local theme')
        with wave.open(item['files']['message']) as audio:
            self.assertEqual(audio.getframerate(),48000)
            self.assertGreater(audio.getnframes(),0)

    def test_index_and_hics_specific_event(self):
        index = self.base/'index.theme'
        index.write_text(self.index)
        (self.base/'stereo').mkdir()
        (self.base/'stereo/btConnected.oga').write_bytes(self.ogg)
        sounds.import_theme(index)
        self.assertEqual(list(sounds.catalogue()[-1]['files']),['btConnected'])

    def test_invalid_archive_never_installs_a_partial_scheme(self):
        for name in ('../outside.wav','/absolute.wav','Test/stereo/message.wav'):
            path=self.archive({name:b'bad','Test/stereo/login.ogg':self.ogg})
            with self.assertRaises((ValueError,subprocess.CalledProcessError)):
                sounds.import_theme(path)
        self.assertEqual(len(sounds.catalogue()),4)

    def test_cannot_read_outside_directory_or_follow_symlink(self):
        index = self.base/'index.theme'
        index.write_text(self.index.replace('stereo','../other'))
        with self.assertRaises(ValueError):
            sounds.import_theme(index)
        link = self.base/'fake.ogg'
        link.symlink_to(sounds.BASE/'sounds/gnome/click.ogg')
        with self.assertRaises(ValueError):
            sounds.import_clip(link)

    def test_custom_clip_is_content_addressed(self):
        path = self.base/'my clip.oga'
        path.write_bytes(self.ogg)
        stored = sounds.import_clip(path)
        self.assertEqual(stored,sounds.import_clip(path))
        path.unlink()
        self.assertTrue(Path(stored).is_file())
