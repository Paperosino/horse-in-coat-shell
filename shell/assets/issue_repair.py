"""Recheck a specific user service before offering or applying a repair."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

USER = Path(os.environ.get('XDG_CONFIG_HOME', Path.home()/'.config'))/'systemd/user'
VENDOR = Path('/usr/lib/systemd/user')


def run(*args):
    return subprocess.run(args, timeout=6, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True).stdout


def ctl(*args):
    return run('systemctl', '--user', *args)


def state(unit):
    result = ctl('show', '--property=ActiveState,Result,FragmentPath,DropInPaths', unit)
    return dict(line.split('=',1) for line in result.splitlines() if '=' in line)


def obsolete(unit, info):
    local, vendor = USER/unit, VENDOR/unit
    if info.get('DropInPaths') or info.get('FragmentPath') != str(local):
        return False
    for path in (local,vendor):
        if path.is_symlink() or not path.is_file() or path.stat().st_size > 32768:
            return False
    # Reject edited services. Only the two old Flatpak directives may differ.
    app = unit[4:-8]
    original = vendor.read_text()
    starts = re.findall(r'^ExecStart=/usr/bin/([\w.+-]+)$', original, re.M)
    if len(starts)!=1 or not os.access('/usr/bin/'+starts[0], os.X_OK):
        return False
    cmd = starts[0]
    old = original.replace(f'ExecStart=/usr/bin/{cmd}\n\n',
                           f'ExecStart=flatpak run --command={cmd} {app}\nExecStop=flatpak kill {app}\n')
    if old==original or local.read_text()!=old:
        return False
    return app not in run('flatpak','list','--app','--columns=application').splitlines()


def repair(unit, key, action):
    if not re.fullmatch(r'app-[A-Za-z0-9_.-]+(?:@autostart)?\.service',unit) or key not in ('flatpak','start-limit-hit'):
        return {}
    info = state(unit)
    candidate = ''
    if info.get('ActiveState')=='failed':
        if obsolete(unit, info):
            candidate = 'restore'
        elif info.get('Result')=='start-limit-hit':
            candidate = 'reset'
    if action=='inspect':
        return {'candidate':candidate}
    if not candidate or action!=candidate:
        return {'changed':True}
    if action=='reset':
        ctl('reset-failed',unit)
        return {'done':True}
    local = USER/unit
    folder = Path(tempfile.mkdtemp(prefix='.hics-backup-',dir=USER))
    backup = folder/unit
    local.rename(backup)
    try:
        ctl('daemon-reload')
        if state(unit).get('FragmentPath')!=str(VENDOR/unit):
            raise RuntimeError('Unexpected service path after reload')
    except Exception:
        if not os.path.lexists(local):
            backup.rename(local)
            ctl('daemon-reload')
        raise
    if state(unit).get('ActiveState')=='failed':
        ctl('reset-failed',unit)
    return {'done':True,'backup':str(backup)}


if __name__=='__main__':
    try:
        print(json.dumps(repair(*sys.argv[1:])))
    except (OSError,ValueError,RuntimeError,subprocess.SubprocessError) as error:
        print(json.dumps({'error':str(error)}))
