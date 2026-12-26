"""Run after preparing packaging/arch/hics-hyprland, with the candidate Hyprland on PATH."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

from integration_support import require_wayland_session

require_wayland_session()
repo = Path(__file__).resolve().parents[1]
foreign = repo / 'packaging/arch/hics-hyprland/src/hyprland-source/protocols/wlr-foreign-toplevel-management-unstable-v1.xml'
export = '/usr/share/hyprland-protocols/protocols/hyprland-toplevel-export-v1.xml'


def wait_for(probe):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        if result := probe():
            return result
        time.sleep(.05)
    raise TimeoutError(probe)


with tempfile.TemporaryDirectory(prefix='hics-export-') as name:
    base = Path(name)
    for mode, xml, dest in [('client-header', export, 'export.h'), ('private-code', export, 'export.c'),
                            ('private-code', foreign, 'foreign.c')]:
        subprocess.run(['wayland-scanner', mode, xml, base / dest], check=True)
    subprocess.run(['cc', repo / 'tests/fixtures/closed-export.c', base / 'export.c', base / 'foreign.c',
                    '-I', base, '-lwayland-client', '-o', base / 'probe'], check=True)
    config = base / 'test.lua'
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n')
    env = dict(os.environ, AQ_BACKEND='wayland', XDG_CONFIG_HOME=str(base/'config'),
               XDG_STATE_HOME=str(base/'state'), XDG_DATA_HOME=str(base/'data'), XDG_CACHE_HOME=str(base/'cache'))
    env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)
    comp = subprocess.Popen(['Hyprland', '--config', config], env=env, stdout=subprocess.DEVNULL)
    try:
        instance = wait_for(lambda: next((i for i in json.loads(subprocess.check_output(
            ['hyprctl', 'instances', '-j'])) if i['pid'] == comp.pid), None))
        env.update(WAYLAND_DISPLAY=instance['wl_socket'], HYPRLAND_INSTANCE_SIGNATURE=instance['instance'])

        def clients():
            return json.loads(subprocess.check_output(['hyprctl', '-j', 'clients'], env=env, timeout=3))

        app = subprocess.Popen(['kitty', '-o', 'confirm_os_window_close=0', 'sleep', '30'], env=env)
        try:
            address = wait_for(lambda: next((w['address'] for w in clients() if w['pid'] == app.pid), None))
        finally:
            app.terminate()
            app.wait(timeout=5)
        wait_for(lambda: all(w['address'] != address for w in clients()))
        subprocess.run([base/'probe', address], env=env, check=True, timeout=5)
    finally:
        comp.terminate()
        comp.wait(timeout=5)
