"""The shell pins upstream Hyprland and its plugins must match the candidate ABI."""
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'distribution'))
from check_headers import version_abi


class PackageMetadata(unittest.TestCase):
    def test_upstream_dependency(self):
        info = subprocess.check_output(['makepkg', '--printsrcinfo'], cwd=ROOT / 'packaging/arch', text=True)
        self.assertIn('depends = hyprland=0.57.2', info)
        self.assertIn("'hics-hyprland=0.57.2-7'", (ROOT / 'packaging/arch/PKGBUILD').read_text())
        directory = ROOT / 'packaging/arch/hics-hyprland'
        pin = subprocess.check_output(['makepkg', '--printsrcinfo'], cwd=directory, text=True)
        self.assertEqual(pin, (directory / '.SRCINFO').read_text())
        self.assertIn('depends = hyprland=0.57.2', pin)
        self.assertNotIn('provides = hyprland', pin)
        self.assertNotIn('source =', pin)

    def test_same_release_different_graphics_abi(self):
        header = '\n'.join(f'#define {key}_VERSION "0.8.0"' for key in
                          ('HYPRGRAPHICS', 'HYPRUTILS', 'AQUAMARINE', 'HYPRCURSOR', 'HYPRLANG'))
        with self.assertRaises(ValueError):
            version_abi(header)
        header += '\n#define GIT_COMMIT_HASH "example"'
        self.assertNotEqual(version_abi(header), version_abi(header.replace('HYPRGRAPHICS_VERSION "0.8.0"',
                                                                          'HYPRGRAPHICS_VERSION "0.9.0"')))
