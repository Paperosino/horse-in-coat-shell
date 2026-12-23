"""Run against a temporary private Xwayland. Pass the guard executable as argv[1]."""
import os, subprocess as sp, select, sys, tempfile, secrets
from pathlib import Path
with tempfile.TemporaryDirectory() as tmp:
    auth = Path(tmp) / 'Xauthority'
    auth.touch(mode=0o600)
    cookie = secrets.token_hex(16)

    def authorize(number):
        sp.run(['xauth', '-f', str(auth)], input='add :' + number + ' . ' + cookie + '\n', text=True, check=True)
    authorize('77')
    x = sp.Popen(['/usr/bin/Xwayland', '-displayfd', '1', '-rootless', '-noreset', '-nolisten', 'tcp', '-auth', str(auth)], stdout=sp.PIPE)
    try:
        assert select.select([x.stdout], [], [], 5)[0]
        number = x.stdout.readline().decode().strip()
        assert number.isdecimal()
        authorize(number)
        env = dict(os.environ, DISPLAY=':' + number, XAUTHORITY=str(auth))

        def groups():
            return [line for line in sp.check_output(['xkbcomp', '-xkb', env['DISPLAY'], '-'], env=env, stderr=sp.DEVNULL, text=True).splitlines() if 'name[group' in line]

        def setmap(layout):
            keymap = sp.check_output(['setxkbmap', '-variant', '', '-layout', layout, '-option', '', '-print'], env=env)
            sp.run(['xkbcomp', '-w', '0', '-', env['DISPLAY']], env=env, input=keymap, check=True)
        setmap('us,ru')
        assert len(groups()) == 2
        with sp.Popen([sys.argv[1]], env=env, stdin=sp.PIPE, stdout=sp.PIPE) as guard:
            try:
                guard.stdin.write(b'{"layout":"us,ru","variant":",","options":"grp:alt_shift_toggle","active_keymap":"Russian","active_layout_index":1}\n')
                guard.stdin.flush()
                assert not select.select([guard.stdout], [], [], 0.45)[0]
                setmap('us')
                assert select.select([guard.stdout], [], [], 3)[0]
                assert guard.stdout.readline() == b'repaired\n'
                assert len(groups()) == 2
                from ctypes import CDLL, c_void_p, create_string_buffer
                xlib = CDLL('libX11.so.6')
                xlib.XOpenDisplay.restype = c_void_p
                os.environ['XAUTHORITY'] = str(auth)
                display = c_void_p(xlib.XOpenDisplay(env['DISPLAY'].encode()))
                assert display
                state = create_string_buffer(64)
                assert xlib.XkbGetState(display, 256, state) == 0 and state.raw[0] == 1
                xlib.XCloseDisplay(display)
            finally:
                guard.stdin.close()
    finally:
        x.terminate()
        x.wait(timeout=4)
