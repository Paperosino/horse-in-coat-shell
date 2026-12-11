#!/usr/bin/env python3
"""Transfer an actual file from a Wayland GTK app to a GTK XWayland app.

Run with Hyprland 0.57.2 and matching libraries on PATH/LD_LIBRARY_PATH. When
HICS_TEST_NATIVE_DIR is set, also load hics-bars and Phantomat from that tree.
HICS_DND_SOURCE_TOOLKIT and HICS_DND_TARGET_TOOLKIT select gtk or qt.
Input is delivered only to the nested compositor.
"""
import json
import os
from pathlib import Path
import shlex
import subprocess
import tempfile
import time

from integration_support import require_wayland_session

require_wayland_session()
fixtures = Path(__file__).resolve().parent / 'fixtures'
with tempfile.TemporaryDirectory(prefix='hics-xwayland-dnd-') as name:
    root = Path(name)
    payload = root / 'dragged file.txt'
    payload.write_text('drag and drop fixture')
    for flag, output in [('client-header', 'virtual-pointer.h'), ('private-code', 'virtual-pointer-protocol.c')]:
        subprocess.run(['wayland-scanner', flag, str(fixtures / 'wlr-virtual-pointer-unstable-v1.xml'), str(root / output)], check=True)
    flags = shlex.split(subprocess.check_output(['pkg-config', '--cflags', '--libs', 'wayland-client'], text=True))
    subprocess.run(['cc', str(fixtures / 'virtual-pointer.c'), str(root / 'virtual-pointer-protocol.c'), '-I', str(root), *flags, '-o', str(root / 'pointer')], check=True)
    config = root / 'config.lua'
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
    env = dict(os.environ, AQ_BACKEND='wayland', XDG_CONFIG_HOME=str(root / 'config'), XDG_STATE_HOME=str(root / 'state'),
               XDG_DATA_HOME=str(root / 'data'), XDG_CACHE_HOME=str(root / 'cache'))
    env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)
    processes = []
    pointer = None
    try:
        with (root / 'hyprland.log').open('w') as log:
            compositor = subprocess.Popen(['Hyprland', '--config', str(config)], env=env, stdout=log, stderr=subprocess.STDOUT)
        processes.append(compositor)
        instance = None
        for _ in range(100):
            if compositor.poll() is not None:
                raise RuntimeError('Nested compositor exited before starting')
            instance = next((i for i in json.loads(subprocess.check_output(['hyprctl', 'instances', '-j'])) if i['pid'] == compositor.pid), None)
            if instance:
                break
            time.sleep(.1)
        assert instance, 'Nested compositor did not start'
        env.update(WAYLAND_DISPLAY=instance['wl_socket'], HYPRLAND_INSTANCE_SIGNATURE=instance['instance'],
                   HYPRSTACK_POINTER_WIDTH='1280', HYPRSTACK_POINTER_HEIGHT='900', HICS_DND_TEST_PATH=str(payload))
        def ctl(*args):
            return subprocess.check_output(['hyprctl', '-i', instance['instance'], *args], env=env, text=True, timeout=10).strip()
        if native := os.environ.get('HICS_TEST_NATIVE_DIR'):
            for plugin in ('hics-bars.so', 'libspatialoverview.so'):
                assert ctl('plugin', 'load', str(Path(native) / plugin)) == 'ok'
        display = ctl('repl', 'return os.getenv("DISPLAY")').strip('"')
        assert display.startswith(':'), display
        apps = []
        for role, backend in [('source', 'wayland'), ('target', 'x11')]:
            toolkit = os.environ.get('HICS_DND_' + role.upper() + '_TOOLKIT', 'gtk')
            assert toolkit in ('gtk', 'qt'), toolkit
            fixture = 'wayland-x11-file-dnd.py' if toolkit == 'gtk' else 'qt-file-dnd.py'
            platform = 'wayland' if backend == 'wayland' else 'xcb'
            with (root / (role + '.log')).open('w') as log:
                app = subprocess.Popen(['python3', str(fixtures / fixture), role],
                                       env=dict(env, GDK_BACKEND=backend, QT_QPA_PLATFORM=platform, DISPLAY=display), stdout=log, stderr=subprocess.STDOUT)
            apps.append(app)
            processes.append(app)
        for _ in range(100):
            clients = json.loads(ctl('-j', 'clients'))
            if all(any(window['pid'] == app.pid for window in clients) for app in apps):
                break
            if any(app.poll() is not None for app in apps):
                raise RuntimeError('DnD application exited before mapping')
            time.sleep(.1)
        else:
            raise AssertionError('DnD applications did not map')
        windows = [next(window for window in clients if window['pid'] == app.pid) for app in apps]
        assert not windows[0]['xwayland'] and windows[1]['xwayland'], windows
        for window, x in zip(windows, (100, 700)):
            ctl('repl', 'local w=hl.get_window("address:' + window['address'] + '");'
                'hl.dispatch(hl.dsp.window.float({window=w,action="enable"}));'
                'hl.dispatch(hl.dsp.window.resize({window=w,x=360,y=300,relative=false}));'
                'hl.dispatch(hl.dsp.window.move({window=w,x=' + str(x) + ',y=200,relative=false}))')
        time.sleep(1)
        clients = json.loads(ctl('-j', 'clients'))
        windows = [next(window for window in clients if window['pid'] == app.pid) for app in apps]
        (sx, sy), (tx, ty) = [(round(w['at'][0] + w['size'][0] / 2), round(w['at'][1] + w['size'][1] / 2)) for w in windows]
        pointer = subprocess.Popen([str(root / 'pointer')], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        assert pointer.stdout.readline().strip() == 'ready'
        def send(op, x, y):
            pointer.stdin.write(f'{op} {x} {y}\n')
            pointer.stdin.flush()
            assert pointer.stdout.readline().strip() == 'ok'
            time.sleep(.03)
        send('move', sx, sy)
        send('button', 272, 1)
        for n in range(1, 41):
            send('move', round(sx + (tx - sx) * n / 40), round(sy + (ty - sy) * n / 40))
        time.sleep(.4)
        send('button', 272, 0)
        for _ in range(40):
            if 'DROP ' + str(payload) in (root / 'target.log').read_text():
                break
            time.sleep(.05)
        else:
            raise AssertionError('XWayland target did not receive the file')
        assert compositor.poll() is None
        print('PASS: Wayland-to-XWayland file drag delivered the exact path')
    except Exception:
        for log in root.glob('*.log'):
            print(log.name, log.read_text(errors='replace')[-3000:])
        raise
    finally:
        if pointer:
            pointer.stdin.close()
            pointer.wait(timeout=5)
        for process in reversed(processes):
            if process.poll() is None:
                process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
