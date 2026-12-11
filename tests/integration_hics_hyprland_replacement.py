#!/usr/bin/env python3
"""Exercise real pacman replacement in a disposable user-namespace root.

Usage: integration_hics_hyprland_replacement.py OFFICIAL_PACKAGE HICS_PACKAGE
This checks the conflict, replacement, names and virtual provider. It does not
install dependencies or run package scriptlets in the artificial root.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

if len(sys.argv) != 3:
    raise SystemExit(__doc__)
official, custom = (Path(arg).resolve(strict=True) for arg in sys.argv[1:])
with tempfile.TemporaryDirectory(prefix='hics-pacman-replace-') as name:
    root = Path(name)
    (root / 'var/lib/pacman').mkdir(parents=True)
    (root / 'var/cache/pacman/pkg').mkdir(parents=True)
    config = root / 'pacman.conf'
    config.write_text('[options]\nArchitecture = auto\nSigLevel = Never\nDisableSandbox\n')
    pacman = ['pacman', '--config', str(config), '--root', str(root), '--dbpath', str(root / 'var/lib/pacman'),
              '--cachedir', str(root / 'var/cache/pacman/pkg')]
    sandbox = ['bwrap', '--ro-bind', '/', '/', '--dev-bind', '/dev', '/dev', '--proc', '/proc',
               '--bind', str(root), str(root), '--unshare-user', '--uid', '0', '--gid', '0', '--']
    def run(*args, answers=''):
        # Force the C locale so the assertions do not depend on the host language.
        return subprocess.run([*sandbox, 'env', 'LC_ALL=C', 'LANG=C', *pacman, *args], input=answers, capture_output=True, text=True, check=True, timeout=30)
    # The disposable root has no system dependency database. Conflict handling
    # remains enabled; scriptlets and dependency checks deliberately do not run.
    run('--noscriptlet', '-U', '-dd', str(official), answers='y\n')
    assert run('-Qq').stdout.splitlines() == ['hyprland']
    replacement = run('--noscriptlet', '-U', '-dd', str(custom), answers='y\ny\n')
    assert 'removing hyprland' in replacement.stdout.lower(), replacement.stdout + replacement.stderr
    assert run('-Qq').stdout.splitlines() == ['hics-hyprland']
    assert '0.57.2' in run('-Q', 'hics-hyprland').stdout
    assert not run('-T', 'hyprland=0.57.2').stdout.strip()
    for binary in ('Hyprland', 'hyprctl'):
        assert (root / 'usr/bin' / binary).is_file(), binary
    print('PASS: pacman replaces official Hyprland and resolves its versioned virtual dependency')
