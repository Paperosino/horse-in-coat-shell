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
    result = ctl('show', '--property=ActiveState,Result,FragmentPath,DropInPaths,NeedDaemonReload,LoadState,UnitFileState', unit)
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


SERVICES = {
    'pipewire.service', 'pipewire-pulse.service', 'wireplumber.service',
    'xdg-desktop-portal.service', 'xdg-desktop-portal-gtk.service',
    'xdg-desktop-portal-hyprland.service', 'hics-desktop.service',
    'hics-displays.service', 'hics-palette-bridge.service',
    'hics-configuration.service', 'hics-equalizer.service',
}


def desktop_repair(unit, key, action):
    """Only modify the user's matching desktop entry, never a packaged file."""
    import shlex
    from gi.repository import GLib, GioUnix
    auto = unit.endswith('@autostart.service') and unit.startswith('app-')
    if unit.endswith('.service') and not auto:
        return {}
    name = unit[4:-len('@autostart.service')].replace(r'\x2d', '-') if auto else unit.removesuffix('.desktop')
    if not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.+-]*', name):
        return {}
    base = (Path(os.environ.get('XDG_CONFIG_HOME', Path.home()/'.config'))/'autostart'
            if auto else Path(os.environ.get('XDG_DATA_HOME', Path.home()/'.local/share'))/'applications')
    path = base/(name+'.desktop')
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 65536 or path.stat().st_uid != os.getuid():
        return {}
    original = path.read_bytes()
    entry = GLib.KeyFile.new()
    section = 'Desktop Entry'
    try:
        entry.load_from_file(str(path), GLib.KeyFileFlags.KEEP_COMMENTS | GLib.KeyFileFlags.KEEP_TRANSLATIONS)
        keys = entry.get_keys(section)[0]
        def get(k):
            return entry.get_string(section, k) if k in keys else ''
        if get('Hidden').lower() == 'true' or get('Type') != 'Application':
            return {}
        args = shlex.split(get('Exec'))
        cwd = Path(get('Path'))
        if key == 'folder' and cwd.is_absolute() and not cwd.exists() and cwd.parent.is_dir():
            entry.remove_key(section, 'Path')
            candidate = 'folder'
        elif (auto and len(args) == 3 and args[:2] == ['/usr/bin/gio','launch']
              and Path(args[2]).name == path.name and not Path(args[2].replace('%%','%')).exists()):
            app = GioUnix.DesktopAppInfo.new(path.name)
            if not app or not app.get_filename() or not Path(app.get_filename()).is_file():
                return {}
            from system_controls import launch_command
            entry.set_string(section, 'Exec', launch_command(app.get_filename()))
            candidate = 'relink'
        elif (not auto and args and Path(args[0]).is_absolute() and not Path(args[0]).exists()
              and key in ('missing','tryexec','shortcut')):
            vendor = Path('/usr/share/applications')/path.name
            if not vendor.is_file() or not GioUnix.DesktopAppInfo.new_from_filename(str(vendor)):
                return {}
            candidate = 'shortcut'
        else:
            return {}
    except (GLib.Error, ValueError):
        return {}
    if action == 'inspect':
        return {'candidate': candidate}
    if action != candidate or path.is_symlink() or path.read_bytes() != original:
        return {'changed': True}
    backup = Path(tempfile.mkdtemp(prefix='.hics-backup-', dir=base))/(path.name+'.bak')
    backup.write_bytes(original)
    if candidate == 'shortcut':
        path.unlink()
    else:
        with tempfile.TemporaryDirectory(dir=base) as tmp:
            new = Path(tmp)/path.name
            new.write_text(entry.to_data()[0])
            new.chmod(path.stat().st_mode & 0o777)
            new.replace(path)
    if auto:
        try:
            ctl('daemon-reload')
        except Exception:
            if path.read_text() == entry.to_data()[0]:
                backup.replace(path)
                ctl('daemon-reload')
            raise
    return {'done': True, 'backup': str(backup)}


def repair(unit, key, action):
    if key in ('folder','missing','shortcut','tryexec','exit','launch'):
        result = desktop_repair(unit, key, action)
        if result:
            return result
    if unit not in SERVICES and not re.fullmatch(r'app-[A-Za-z0-9_.-]+(?:@autostart)?\.service',unit):
        return {}
    info = state(unit)
    candidate = ''
    if info.get('ActiveState')=='failed':
        if unit.startswith('app-') and key in ('flatpak','start-limit-hit') and obsolete(unit, info):
            candidate = 'restore'
        elif info.get('NeedDaemonReload') == 'yes':
            candidate = 'reload'
        elif info.get('Result')=='start-limit-hit':
            candidate = 'reset'
        elif unit in SERVICES and info.get('LoadState') == 'loaded' and info.get('UnitFileState') not in ('disabled','masked'):
            candidate = 'start'
    if action=='inspect':
        return {'candidate':candidate}
    if not candidate or action!=candidate:
        return {'changed':True}
    if action == 'reload':
        ctl('daemon-reload')
        if state(unit).get('NeedDaemonReload') != 'no':
            raise RuntimeError('Unit still requires reload')
        return {'done': True}
    if action == 'start':
        ctl('start',unit)
        if state(unit).get('ActiveState') != 'active':
            raise RuntimeError('Service is not active')
        return {'done': True}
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
