"""Exercise the actual migration on a private pacman database, without sudo.

Usage: integration_hics_hyprland_replacement.py SHELL_PACKAGE ARCHIVE_CACHE
Requires a host with legacy hics-hyprland and the matching repository archives.
"""
import os
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
if len(sys.argv) != 3:
    raise SystemExit(__doc__)
before = subprocess.check_output(['pacman', '-Q', 'hic-shell', 'hics-hyprland'])
result = subprocess.check_output([root / 'install.sh', '--migrate-hyprland', sys.argv[1], '--dry-run'],
                                 env=dict(os.environ, HICS_ARCHIVE_CACHE=str(Path(sys.argv[2]).resolve())), text=True)
assert 'Matching native ABI:' in result and '\nhyprland 0.57.2-' in result and '\nhics-hyprland 0.57.2-7' in result, result
assert before == subprocess.check_output(['pacman', '-Q', 'hic-shell', 'hics-hyprland'])
print('PASS: coordinated stock Hyprland migration in disposable database')
