#!/usr/bin/env python3
"""Exercise a Lua mouse binding in Phantomat on a nested Hyprland 0.57.2.

Pass the built 0.57 plugin path as argv[1]; its render-dispatch dependency must
be resolvable through its RUNPATH or LD_LIBRARY_PATH. Never sends input to the
parent compositor.
"""
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time

from integration_support import require_wayland_session

require_wayland_session()
plugin = Path(sys.argv[1]).resolve()
fixtures = Path(__file__).resolve().parent / 'fixtures'
with tempfile.TemporaryDirectory(prefix='hics-phantomat-bind-') as temporary:
    root = Path(temporary)
    for flag, name in [('client-header', 'virtual-pointer.h'), ('private-code', 'virtual-pointer-protocol.c')]:
        subprocess.run(['wayland-scanner', flag, str(fixtures / 'wlr-virtual-pointer-unstable-v1.xml'), str(root / name)], check=True)
    flags = shlex.split(subprocess.check_output(['pkg-config', '--cflags', '--libs', 'wayland-client'], text=True))
    subprocess.run(['cc', str(fixtures / 'virtual-pointer.c'), str(root / 'virtual-pointer-protocol.c'), '-I', str(root), *flags, '-o', str(root / 'pointer')], check=True)
    config = root / 'config.lua'
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
    env = dict(os.environ, AQ_BACKEND='wayland', XDG_CONFIG_HOME=str(root / 'config'), XDG_STATE_HOME=str(root / 'state'),
               XDG_DATA_HOME=str(root / 'data'), XDG_CACHE_HOME=str(root / 'cache'))
    env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)
    compositor = pointer = None
    try:
        with (root / 'hyprland.log').open('w') as log:
            compositor = subprocess.Popen(['Hyprland', '--config', str(config)], env=env, stdout=log, stderr=subprocess.STDOUT)
        instance = None
        for _ in range(100):
            if compositor.poll() is not None:
                raise RuntimeError('Nested compositor exited before starting')
            instance = next((i for i in json.loads(subprocess.check_output(['hyprctl', 'instances', '-j'])) if i['pid'] == compositor.pid), None)
            if instance:
                break
            time.sleep(.1)
        assert instance, 'Nested compositor did not start'
        env.update(WAYLAND_DISPLAY=instance['wl_socket'], HYPRLAND_INSTANCE_SIGNATURE=instance['instance'], HYPRSTACK_POINTER_HEIGHT='900')
        def ctl(*args):
            return subprocess.check_output(['hyprctl', '-i', instance['instance'], *args], env=env, text=True, timeout=10).strip()
        assert ctl('plugin', 'load', str(plugin)) == 'ok'
        assert ctl('repl', 'hl.define_submap("spatialoverview", function() hl.bind("mouse:272", function() hl.plugin.spatialoverview.overview("close") end) end)') == 'ok'
        assert ctl('repl', 'return hl.plugin.spatialoverview._dispatch("overview","open")') == 'ok'
        time.sleep(.5)
        assert not json.loads(ctl('spatialoverview'))['screens'][0]['closing']
        pointer = subprocess.Popen([str(root / 'pointer')], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        assert pointer.stdout.readline().strip() == 'ready'
        for command in ('move 200 200', 'button 272 1', 'button 272 0'):
            pointer.stdin.write(command + '\n')
            pointer.stdin.flush()
            assert pointer.stdout.readline().strip() == 'ok'
        for _ in range(20):
            screens = json.loads(ctl('spatialoverview'))['screens']
            if not screens or screens[0]['closing']:
                break
            time.sleep(.05)
        else:
            raise AssertionError('Lua mouse binding did not close the overview')
        assert compositor.poll() is None
        print('PASS: pointer click invokes Lua overview binding on Hyprland 0.57')
    finally:
        if pointer:
            pointer.stdin.close()
            pointer.wait(timeout=5)
        if compositor and compositor.poll() is None:
            compositor.terminate()
            compositor.wait(timeout=10)
