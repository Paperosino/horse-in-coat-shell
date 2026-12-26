"""Prepare a separate HICS desktop session without replacing another WM setup."""
import json, os, sys, tempfile
from pathlib import Path


def copy_missing(source, target):
    if os.path.lexists(target):return
    if source.stat().st_size>1024*1024:raise ValueError('Session default is too large')
    content=source.read_bytes()
    target.parent.mkdir(parents=True,exist_ok=True)
    descriptor, temporary=tempfile.mkstemp(prefix='.hics-bootstrap-',dir=target.parent)
    try:
        with os.fdopen(descriptor,'wb') as stream:
            stream.write(content);stream.flush();os.fsync(stream.fileno())
        # Publish complete contents without replacing a file another startup
        # or the user created concurrently. A killed copy never leaves a partial target.
        try:os.link(temporary,target,follow_symlinks=False)
        except FileExistsError:pass
    finally:
        Path(temporary).unlink(missing_ok=True)


# Earlier HICS sessions copied these modules into the user's config.
# Match only the original invocations, leaving local shortcuts and rules alone.
RETIRED_WORKSPACE_DEFAULTS = {
    'keybinds.lua': {
        'bind_variable("kbSpecialWs", fn.toggle("specialws"))',
        'bind_variable("kbMusicWs", fn.toggle("music"))',
        'bind_variable("kbSystemMonitorWs", fn.toggle("sysmon"))',
        'bind_variable("kbTodoWs", fn.toggle("todo"))',
        'bind_variable("kbMoveWinToWsSpecial", hl.dsp.window.move({ workspace = "special:special" }))',
        'bind_variable("kbMoveWinFromWsSpecial", hl.dsp.window.move({ workspace = "e+0" }))',
    },
    'rules.lua': {
        'create_tag(system_monitor_tag, { workspace = "special:sysmon" })',
        'create_tag(todo_app_tag, { workspace = "special:todo" })',
    },
}


def retire_workspace_defaults(directory):
    for name, defaults in RETIRED_WORKSPACE_DEFAULTS.items():
        path = directory/'hyprland'/name
        if path.is_symlink() or not path.is_file() or path.stat().st_size > 1024*1024:
            continue
        original = path.read_bytes()
        lines = {line.encode() for line in defaults}
        updated = b''.join(line for line in original.splitlines(True) if line.strip() not in lines)
        if updated == original:
            continue
        copy_missing(path, path.with_suffix('.lua.before-hics-workspaces'))
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
            try:
                tmp.write(updated)
                tmp.flush()
                if path.read_bytes() == original:
                    os.replace(tmp.name, path)
            finally:
                Path(tmp.name).unlink(missing_ok=True)


def prepare(data, config):
    data=Path(data).resolve();config=Path(config)
    if not config.is_absolute():raise ValueError('XDG_CONFIG_HOME must be absolute')
    shipped=data/'shell/assets/hyprland/config'
    if not (shipped/'hyprland.lua').is_file() or not (data/'defaults/hics/hypr-user.lua').is_file():
        raise ValueError('HICS session defaults are missing; reinstall the package')
    legacy=config/'hypr/hyprland.lua'
    # Preserve a pre-existing HICS installation, including local monitor rules.
    try:text=legacy.read_text() if legacy.is_file() and legacy.stat().st_size<=1024*1024 else ''
    except (OSError,UnicodeError):text=''
    managed_legacy=all(marker in text for marker in ('hics_shortcuts','require("hypr-user")','require("hyprland.execs")'))
    directory=config/'hypr' if managed_legacy else config/'hics/hypr'
    if managed_legacy:
        retire_workspace_defaults(directory)
    for source in sorted((data/'defaults/hics').iterdir()):
        if source.is_file():copy_missing(source,config/'hics'/source.name)
    # Keep the watched entrypoint outside pacman's replacement transaction.
    # A removed package-owned root could otherwise trigger a partial reload
    # and leave a persistent config error in a running compositor.
    copy_missing(shipped/'hyprland.lua',directory/'hyprland.lua')
    copy_missing(shipped/'scheme/default.lua',directory/'scheme/current.lua')
    # The integration modules (utils.json, utils.identity, variables) are
    # required through package.path by hyprland.lua, so every shipped module
    # must exist next to it. Copying only the entrypoint left an upgraded
    # install without the modules a newer entrypoint requires.
    modules=(shipped/'utils').glob('*.lua') if (shipped/'utils').is_dir() else ()
    for source in [*sorted(modules), shipped/'variables.lua']:
        if source.is_file():
            copy_missing(source,directory/'utils'/source.name if source.parent.name=='utils' else directory/source.name)
    return {
        'HICS_DATA_DIR':str(data),'HYPRSTACK_DATA_DIR':str(data),
        'HICS_HYPR_CONFIG_DIR':str(directory),
        'XDG_CURRENT_DESKTOP':'HICS:Hyprland','XDG_SESSION_DESKTOP':'hics','XDG_SESSION_TYPE':'wayland',
    }, legacy if managed_legacy else directory/'hyprland.lua'


def cursor_environment(config):
    # XWayland may start before the regular Hyprland config on crash recovery.
    path = config/'hics/appearance.json'
    try:
        if path.stat().st_size > 65536:
            return {}
        saved = json.loads(path.read_text())
        theme, size = saved['cursors'], int(saved['size'])
        if not isinstance(theme, str) or not theme or any(c in theme for c in '\r\n\0') or not 16 <= size <= 96:
            return {}
        return {'XCURSOR_THEME':theme, 'HYPRCURSOR_THEME':theme,
                'XCURSOR_SIZE':str(size), 'HYPRCURSOR_SIZE':str(size)}
    except (OSError, KeyError, TypeError, ValueError, OverflowError):
        return {}


def main():
    if os.geteuid()==0:raise ValueError('Start HICS as your regular desktop user')
    if os.environ.get('HYPRLAND_INSTANCE_SIGNATURE') and sys.argv[1:]!=['--prepare']:raise ValueError('A compositor is already running in this environment')
    if sys.argv[1:] not in ([],['--prepare']):raise ValueError('Usage: hics-start [--prepare]')
    data=os.environ.get('HICS_DATA_DIR',os.environ.get('HYPRSTACK_DATA_DIR','/usr/share/hics'))
    env,configuration=prepare(data,Path(os.environ.get('XDG_CONFIG_HOME',Path.home()/'.config')))
    os.environ.update(env)
    if sys.argv[1:]==['--prepare']:
        print(json.dumps({'environment':env,'configuration':str(configuration)}));return
    from xwayland_auth import prepare as prepare_xwayland
    os.environ.update(cursor_environment(Path(os.environ.get('XDG_CONFIG_HOME',Path.home()/'.config'))))
    os.environ.update(prepare_xwayland(data))
    os.execvp('start-hyprland',['start-hyprland','--','--config',str(configuration)])


if __name__=='__main__':
    try:main()
    except (OSError,ValueError) as error:
        print('hics-start: '+str(error),file=sys.stderr);sys.exit(1)
