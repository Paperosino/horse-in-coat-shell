"""Diagnose XDG errors without trusting paths from another process's journal.

Only a missing leaf in an existing user-owned directory can be created.
The caller rechecks before mkdir(0700) and can undo with a guarded rmdir.
"""
import os
from pathlib import Path
import re
import stat


_BASES = {
    'xdg-cache': ('XDG_CACHE_HOME', '.cache'),
    'xdg-config': ('XDG_CONFIG_HOME', '.config'),
    'xdg-data': ('XDG_DATA_HOME', '.local/share'),
    'xdg-state': ('XDG_STATE_HOME', '.local/state'),
}
_CACHES = {
    'font-cache': 'fontconfig',
    'gtk-cache': 'gtk-4.0/compose',
    'qml-dir': 'quickshell/qmlcache',
}
_RUNTIME = re.compile(
    r'QStandardPaths: (?:wrong permissions on runtime directory |error (?:creating|obtaining permissions of) runtime directory |'
    r"runtime directory '[^'\n]+' is not (?:a directory|owned by UID)|XDG_RUNTIME_DIR not set, defaulting to )"
    r'|XDG_RUNTIME_DIR \([^\n]+\) is not owned by us \(uid \d+\)'
    r'|no runtime dir found\. Set one of PIPEWIRE_RUNTIME_DIR, XDG_RUNTIME_DIR'
    r'|could not find a suitable runtime directory in\s*\$PULSE_RUNTIME_PATH and \$XDG_RUNTIME_DIR'
    r'|XDG_RUNTIME_DIR is invalid or not set in the environment',
    re.I,
)
_MISSING = re.compile(
    r'(?:Error creating directory |Failed to create (?:secure )?directory |'
    r'Failed to mkdir |mkdir\(\) |Cannot create directory |'
    r'Failed to open directory |Error opening directory |Ошибка создания каталога |'
    r'Ошибка при открытии каталога |Не удалось создать каталог |Не удалось открыть каталог )'
    r'''[('«“‘"]?(/[^\n]+?)['"’”»)]?(?: failed)?: (?:No such file or directory|Нет такого файла или каталога)\s*$''',
    re.I,
)


def path_for(key: str) -> Path | None:
    """Derive a single fixed destination from the local session, never the log."""
    if key == 'pulse-dir':
        if os.getenv('PULSE_RUNTIME_PATH') or os.getenv('PULSE_SERVER'):
            return None
        runtime = Path(os.getenv('XDG_RUNTIME_DIR', ''))
        return runtime/'pulse' if runtime.is_absolute() and '..' not in runtime.parts else None
    if key in _CACHES:
        cache = path_for('xdg-cache')
        return cache/_CACHES[key] if cache else None
    if key not in _BASES:
        return None
    var, default = _BASES[key]
    base = Path(os.getenv(var) or Path.home()/default)
    if base.is_absolute() and '..' not in base.parts and base != Path.home() and base.is_relative_to(Path.home()):
        return base
    return None


def classify(text: str) -> str:
    sample = text[:16384]
    if _RUNTIME.search(sample):
        return 'xdg-runtime'
    # Do not infer ENOENT from a permission error, or infer a directory error
    # from a missing file inside an existing directory.
    for line in sample.splitlines():
        match = _MISSING.search(line)
        if match:
            name = match[1].rstrip('/')
            for key in (*_BASES, *_CACHES, 'pulse-dir'):
                path = path_for(key)
                if path and str(path) == name:
                    return key
    return ''


def propose(unit: str, key: str) -> tuple[str, Path] | None:
    path = path_for(key)
    if path is None:
        return None
    if key == 'pulse-dir' and unit not in ('pulseaudio.service', 'pipewire-pulse.service'):
        return None
    if key == 'qml-dir' and (unit not in ('hics', 'hics-qs', 'quickshell', 'hic-session.service')
                             or os.getenv('QML_DISK_CACHE_PATH') or os.getenv('QML_DISABLE_DISK_CACHE')):
        return None
    if key == 'font-cache' and (os.getenv('FONTCONFIG_FILE') or os.getenv('FONTCONFIG_PATH')):
        return None
    # Reject redirected parents, missing ancestors, foreign/shared directories,
    # and any existing leaf (including a dangling symlink).
    parent = path.parent
    try:
        if parent.resolve(strict=True) != parent:
            return None
        owner = parent.lstat()
        if not stat.S_ISDIR(owner.st_mode) or owner.st_uid != os.getuid() or owner.st_mode & 0o022:
            return None
        if key == 'pulse-dir' and stat.S_IMODE(owner.st_mode) != 0o700:
            return None
        if not os.access(parent, os.W_OK | os.X_OK):
            return None
        try:
            path.lstat()
        except FileNotFoundError:
            return 'mkdir', path
    except (OSError, RuntimeError):
        return None
    return None
