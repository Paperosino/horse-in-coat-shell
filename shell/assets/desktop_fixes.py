"""Conservative, byte-preserving fixes for user Desktop Entry files.

https://specifications.freedesktop.org/desktop-entry/latest/basic-format.html
https://specifications.freedesktop.org/desktop-entry/latest/recognized-keys.html
https://specifications.freedesktop.org/autostart/latest/
"""
import os
from pathlib import Path
import re


def propose(name: str, key: str, raw: bytes) -> tuple[str, bytes] | None:
    """Return one unambiguous change. Never execute, expand or rewrite Exec."""
    if (key not in ('invalid', 'launch', 'shortcut', 'folder', 'tryexec')
            or not re.fullmatch(r'[\w+.-]+\.desktop', name)
            or len(raw) > 65536 or b'\x00' in raw):
        return None
    try:
        text = raw.decode('utf-8-sig')
    except UnicodeError:
        return None

    # Retain exact bytes (comments, translations, extensions, action groups).
    # GLib merges groups and silently takes the last duplicate, so check first.
    lines = text.split('\n')
    groups = set()
    group = None
    fields = {}
    duplicates = []
    section = 'Desktop Entry'
    for i, line in enumerate(lines):
        line = line.removesuffix('\r')
        if '\r' in line:
            return None
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        if line.startswith('[') and line.endswith(']'):
            group = line[1:-1]
            if group in groups or (not groups and group != section):
                return None
            groups.add(group)
            continue
        if group is None or '=' not in line:
            return None
        if group != section:
            continue
        field, value = line.split('=', 1)
        if not re.fullmatch(r'[A-Za-z0-9-]+(?:\[[\w.@-]+\])?', field):
            return None
        if field in fields:
            if lines[fields[field]] != lines[i]:
                return None
            duplicates.append(i)
        fields[field] = i

    def get(field):
        if field not in fields:
            return ''
        return lines[fields[field]].removesuffix('\r').split('=', 1)[1]

    # Never reinterpret activation, opt-outs, or conditional startup policy.
    if (get('Type') != 'Application' or not get('Exec').strip()
            or any(k in fields and get(k) != 'false'
                   for k in ('Hidden', 'X-systemd-skip', 'DBusActivatable'))
            or fields.keys() & {'OnlyShowIn', 'NotShowIn', 'AutostartCondition',
                                'X-GNOME-Autostart-Phase', 'X-KDE-autostart-condition'}
            or get('X-GNOME-Autostart-enabled') not in ('', 'true')):
        return None

    if text.encode() != raw:
        return ('desktop_bom', text.encode()) if key == 'invalid' else None
    if duplicates:
        if key != 'invalid':
            return None
        remove = set(duplicates)
        return 'desktop_duplicates', '\n'.join(s for i, s in enumerate(lines) if i not in remove).encode()
    if 'Name' not in fields and key in ('invalid', 'shortcut', 'launch'):
        names = {get(k) for k in fields if k.startswith('Name[')}
        if len(names) != 1 or not next(iter(names)).strip():
            return None
        idx = next(fields[k] for k in fields if k.startswith('Name['))
        lines.insert(idx, 'Name=' + lines[idx].split('=', 1)[1])
        return 'desktop_name', '\n'.join(lines).encode()
    if not get('Name').strip() or key not in ('folder', 'tryexec'):
        return None

    # Path and TryExec are literal strings. Quoting is specific to Exec.
    field = 'Path' if key == 'folder' else 'TryExec'
    value = get(field)
    match = re.fullmatch(r"""(["'])(/[^"'\\$%\x00-\x1f`]+)\1""", value)
    if not match:
        return None
    path = match[2]
    if path != path.rstrip() or '..' in Path(path).parts:
        return None
    if key == 'tryexec':
        executable = f'"{path}"' if ' ' in path else path
        if not re.match(re.escape(executable) + r'(?:[ \t]|$)', get('Exec')):
            return None
    i = fields[field]
    lines[i] = lines[i].replace(value, path, 1)
    return ('desktop_path' if key == 'folder' else 'desktop_tryexec'), '\n'.join(lines).encode()


def validate_target(action: str, updated: bytes) -> bool:
    """Recheck the target before committing a literal path change."""
    if action not in ('desktop_path', 'desktop_tryexec'):
        return True
    from gi.repository import GLib
    entry = GLib.KeyFile.new()
    try:
        entry.load_from_bytes(GLib.Bytes.new(updated), GLib.KeyFileFlags.NONE)
        field = 'Path' if action == 'desktop_path' else 'TryExec'
        path = Path(entry.get_string('Desktop Entry', field))
        return (path.is_absolute() and os.access(path, os.X_OK)
                and (path.is_dir() if field == 'Path' else path.is_file()))
    except (GLib.Error, OSError, ValueError):
        return False
