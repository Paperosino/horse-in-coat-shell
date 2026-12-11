#!/usr/bin/env python3
"""Check package identity before the 0.57.2 plugin port is enabled."""
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "packaging/arch/hics-hyprland"


class PackageMetadata(unittest.TestCase):
    def test_srcinfo_is_current_and_declares_versioned_replacement(self):
        info = subprocess.check_output(["makepkg", "--printsrcinfo"], cwd=PACKAGE, text=True)
        self.assertEqual(info, (PACKAGE / ".SRCINFO").read_text())
        for line in ("pkgname = hics-hyprland", "pkgver = 0.57.2",
                     "provides = hyprland=0.57.2", "provides = wayland-compositor",
                     "conflicts = hyprland", "conflicts = hyprland-git",
                     "replaces = hyprland"):
            self.assertIn(line, info)


if __name__ == "__main__":
    unittest.main()
