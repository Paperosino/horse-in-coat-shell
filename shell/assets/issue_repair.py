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
    from desktop_fixes import propose, validate_target
    proposal = propose(path.name, key, original)
    if proposal:
        candidate, updated = proposal
        if not validate_target(candidate, updated):
            return {}
    else:
        proposal = launcher_change(path, auto, key)
        if not proposal:
            return {}
        candidate, updated = proposal
    if action == 'preview':
        return {'candidate':candidate, 'updated':updated, 'original':original}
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
            new.write_bytes(updated)
            new.chmod(path.stat().st_mode & 0o777)
            new.replace(path)
    if auto:
        try:
            ctl('daemon-reload')
        except Exception:
            if path.read_bytes() == updated:
                backup.replace(path)
                ctl('daemon-reload')
            raise
    return {'done': True, 'backup': str(backup)}


def launcher_change(path, auto, key):
    import shlex
    from gi.repository import GLib, GioUnix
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
        elif (key in ('missing','tryexec','exit','launch') and args
              and Path(args[0]).is_absolute() and not Path(args[0]).exists()
              and re.fullmatch(r'[\w.+-]+', Path(args[0]).name)
              and get('Exec').startswith(args[0]) and get('Exec').split(maxsplit=1)[0] == args[0]
              and Path('/usr/bin', Path(args[0]).name).is_file()
              and os.access(Path('/usr/bin', Path(args[0]).name), os.X_OK)):
            installed = '/usr/bin/' + Path(args[0]).name
            # Require the same application ID and executable in the vendor entry.
            vendor = GioUnix.DesktopAppInfo.new_from_filename(str(Path('/usr/share/applications')/path.name))
            if not vendor or vendor.get_executable() not in (installed, Path(installed).name):
                return {}
            entry.set_string(section, 'Exec', installed + get('Exec')[len(args[0]):])
            if get('TryExec') == args[0]:
                entry.set_string(section, 'TryExec', installed)
            candidate = 'executable'
        elif (key in ('tryexec','missing','launch') and args and get('TryExec')
              and Path(get('TryExec')).is_absolute() and not Path(get('TryExec')).exists()
              and Path(args[0]).name == Path(get('TryExec')).name
              and args[0] in (Path(args[0]).name, '/usr/bin/'+Path(args[0]).name)
              and Path('/usr/bin',Path(args[0]).name).is_file()
              and os.access(Path('/usr/bin',Path(args[0]).name), os.X_OK)):
            entry.set_string(section, 'TryExec', '/usr/bin/'+Path(args[0]).name)
            candidate = 'tryexec'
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
    return candidate, entry.to_data()[0].encode()


DEPENDENCIES = {
    'audio': ('pipewire.service', 'wireplumber.service', 'pipewire-pulse.service'),
    'portal': ('xdg-desktop-portal.service', 'xdg-desktop-portal-hyprland.service',
               'xdg-desktop-portal-gtk.service'),
}


def missing_environment():
    # Do not redirect services belonging to another live graphical session.
    runtime = Path(os.environ.get('XDG_RUNTIME_DIR', '/'))
    wl = os.getenv('WAYLAND_DISPLAY', '')
    if not os.environ.get('XDG_RUNTIME_DIR') or not re.fullmatch(r'wayland-\d+', wl) or not (runtime/wl).is_socket() or (runtime/wl).stat().st_uid != os.getuid():
        return []
    manager = dict(line.split('=', 1) for line in ctl('show-environment').splitlines() if '=' in line)
    old = manager.get('WAYLAND_DISPLAY')
    if old and old != wl and (runtime/old).exists():
        return []
    keys = ['WAYLAND_DISPLAY']
    display = os.getenv('DISPLAY', '')
    auth = os.getenv('XAUTHORITY', '')
    if (re.fullmatch(r':\d+', display) and manager.get('DISPLAY', display) == display
            and auth and auth == os.getenv('HICS_XWAYLAND_AUTHORITY')
            and Path(auth).is_file() and Path(auth).stat().st_uid == os.getuid()
            and Path('/tmp/.X11-unix/X'+display[1:]).is_socket()):
        keys += ['DISPLAY','XAUTHORITY']
    return [k for k in keys if manager.get(k) != os.environ[k]]


def xkb_spec():
    option = json.loads(run('hyprctl','-j','getoption','input:kb_file'))
    if option.get('str') not in ('','[[EMPTY]]'):
        return None
    keyboards = json.loads(run('hyprctl','-j','devices'))['keyboards']
    kb = next((k for k in keyboards if k.get('main')), None)
    if not kb or ',' not in kb.get('layout',''):
        return None
    return json.dumps({k:kb.get(k) for k in ('layout','variant','model','rules','options',
                                              'active_keymap','active_layout_index')})


def session_repair(unit, key, action):
    import xwayland_auth
    candidate = ''
    label = unit.replace('hics _ ', 'hics · ')
    if key in ('xwayland','xkb','display','platform') and xwayland_auth.missing_socket():
        candidate = 'socket'
    elif key == 'xkb' and unit == 'hics':
        spec = xkb_spec()
        if spec and run('hics-xkb-guard','--check',spec).strip() == 'missing':
            candidate = 'xkb'
    elif key in ('display','platform','portal','bus') and missing_environment():
        candidate = 'environment'
    elif key == 'dns' and Path('/run/systemd/resolve/io.systemd.Resolve').is_socket():
        candidate = 'dns'
    elif label == 'hics · GTK' and key in ('startup','permission','missing'):
        scheme = Path(os.environ.get('XDG_STATE_HOME', Path.home()/'.local/state'))/'hics/scheme.json'
        if scheme.is_file():
            candidate = 'palette'
    elif label == 'hics · appearance' and key == 'startup':
        from appearance_themes import STATE
        if STATE.is_file():
            candidate = 'cursor'
    elif unit in ('hics','hics-qs','quickshell') and key in ('qml','gpu','SIGSEGV','SIGABRT','SIGBUS'):
        cache = Path(os.environ.get('XDG_CACHE_HOME', Path.home()/'.cache'))/'quickshell'
        folder = cache/('qmlcache' if key == 'qml' else 'hics-pipelines')
        if cache.is_absolute() and not cache.is_symlink() and not folder.is_symlink() and folder.is_dir() and folder.stat().st_uid == os.getuid():
            candidate = 'qmlcache' if key == 'qml' else 'pipelines'
    if not candidate:
        return {}
    if action == 'inspect':
        return {'candidate':candidate}
    if action != candidate:
        return {'changed':True}
    if candidate == 'socket':
        if not xwayland_auth.recover_socket():
            return {'changed':True}
        run(sys.executable, str(Path(__file__).with_name('xwayland_auth.py')), 'startup')
    elif candidate == 'xkb':
        if run('hics-xkb-guard','--repair',spec).strip() != 'repaired':
            return {'changed':True}
    elif candidate == 'environment':
        keys = missing_environment()
        if not keys:
            return {'changed':True}
        run('dbus-update-activation-environment','--systemd',*keys)
        if missing_environment():
            raise RuntimeError('Session environment still stale')
    elif candidate == 'dns':
        run('resolvectl','flush-caches')
    elif candidate == 'palette':
        run(sys.executable,str(Path(__file__).with_name('gtk_theme.py')))
    elif candidate == 'cursor':
        result = json.loads(run(sys.executable,str(Path(__file__).with_name('appearance_themes.py')),'restore'))
        if result.get('warnings') or result.get('error'):
            raise RuntimeError('Cursor restore incomplete')
    else:
        backup = Path(tempfile.mkdtemp(prefix='.hics-backup-',dir=cache))/folder.name
        folder.rename(backup)
        return {'done':True,'backup':str(backup)}
    return {'done':True}


def repair(unit, key, action):
    result = session_repair(unit,key,action)
    if result:
        return result
    for dependency in DEPENDENCIES.get(key, ()):
        info = state(dependency)
        if info.get('ActiveState') == 'failed' and info.get('LoadState') == 'loaded':
            verb, _, target = action.partition(':')
            if action != 'inspect' and target != dependency:
                return {'changed':True}
            result = service_repair(dependency, key, verb)
            if result.get('candidate'):
                result['candidate'] += ':'+dependency
            if result.get('candidate') or action != 'inspect':
                return result

    if key in ('folder','missing','shortcut','tryexec','exit','launch','invalid'):
        result = desktop_repair(unit, key, action)
        if result:
            return result
    if unit.endswith('@autostart.service') and key in ('shortcut','tryexec','folder','invalid','skip','desktop','missing','permission'):
        return {}
    if action == 'preview':
        return {}
    return service_repair(unit, key, action)


def service_repair(unit, key, action):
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
            candidate = 'resume' if unit in SERVICES and info.get('UnitFileState') != 'disabled' else 'reset'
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
    if action in ('start','resume'):
        if action == 'resume':
            ctl('reset-failed',unit)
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
    except (OSError,ValueError,KeyError,TypeError,RuntimeError,subprocess.SubprocessError) as error:
        print(json.dumps({'error':str(error)}))
