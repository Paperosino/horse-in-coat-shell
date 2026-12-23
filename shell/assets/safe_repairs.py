"""Reversible repairs. Only fixed per-user paths, never commands from logs."""
import fcntl
import hashlib
import os
from pathlib import Path
import re
import stat
import tempfile
import time

from feature_common import DATA, STATE, atomic_json, read_json

LOG = STATE/'automatic-repairs.json'
DAY = 86400_000000
MAX = 40
DESKTOP_KEYS = {'missing','launch','tryexec','invalid','shortcut','folder'}
SAFE = {'desktop_bom','desktop_duplicates','desktop_name','desktop_path','desktop_tryexec','tryexec'}


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def desktop_path(unit):
    if unit.endswith('.service') or not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.+-]{0,155}',unit):
        return None
    return DATA.parent/'applications'/(unit.removesuffix('.desktop')+'.desktop')


def snapshot(path):
    if not path or not path.is_absolute() or path.parent.is_symlink() or not path.is_file() or path.is_symlink():
        return None
    info = path.lstat()
    if (info.st_uid != os.getuid() or info.st_nlink != 1 or info.st_size > 65536
            or info.st_mode & 0o7022 or not stat.S_ISREG(info.st_mode)):
        return None
    return path.read_bytes(), stat.S_IMODE(info.st_mode)


def replace_checked(path, before, mode, new):
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        target = Path(tmp)/path.name
        target.write_bytes(new)
        target.chmod(mode)
        if snapshot(path) != (before, mode):
            return False
        target.replace(path)
    return True


def plan(row):
    unit, key = row['name'], row['key']
    if key not in DESKTOP_KEYS:
        from xdg_fixes import propose
        change = propose(unit,key)
        if change and change[0] == 'mkdir':
            return change[1], None, 'mkdir', None
        return None
    path = desktop_path(unit)
    old = snapshot(path)
    if not old or path.parent.resolve()!=path.parent:
        return None
    from issue_repair import desktop_repair
    from gi.repository import GioUnix
    proposal = desktop_repair(unit,key,'preview')
    action = proposal.get('candidate')
    new = proposal.get('updated')
    if proposal.get('original') != old[0] or action not in SAFE or not new or new == old[0] or len(new)>65536:
        return None
    # A repaired shortcut must parse and resolve. Never invoke it here.
    with tempfile.TemporaryDirectory() as tmp:
        probe = Path(tmp)/path.name
        probe.write_bytes(new)
        app = GioUnix.DesktopAppInfo.new_from_filename(str(probe))
        if not app or app.get_is_hidden() or app.get_boolean('DBusActivatable'):
            return None
    return path, old, action, new


def restore(record):
    backup = LOG.parent/'repair-backups'/record['id']
    if record['action'] == 'mkdir':
        from xdg_fixes import path_for
        folder = path_for(record['key'])
        if not folder or folder.parent.resolve()!=folder.parent or str(folder) != record['path'] or folder.is_symlink() or not folder.is_dir():
            return False
        info = folder.stat()
        if (info.st_dev,info.st_ino,info.st_uid) != (record['dev'],record['ino'],os.getuid()):
            return False
        try:
            folder.rmdir()
            return True
        except OSError:
            return False
    path = desktop_path(record['name'])
    if not path or path.parent.resolve()!=path.parent:
        return False
    current = snapshot(path)
    if not current or str(path)!=record['path'] or digest(current[0]) != record['after'] or current[1] != record['mode']:
        return False
    if backup.is_symlink() or not backup.is_file() or backup.stat().st_size>65536:
        return False
    raw = backup.read_bytes()
    if digest(raw) != record['before']:
        return False
    return replace_checked(path,*current,raw)


def update(rows, automatic=False, undo='', enabled=None):
    """Serialize repair, preference changes and undo across shell processes."""
    LOG.parent.mkdir(parents=True,exist_ok=True)
    with LOG.with_suffix('.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        data = read_json(LOG)
        now = time.time_ns()//1000
        backups = LOG.parent/'repair-backups'
        records = [r for r in data.get('records',[]) if isinstance(r,dict)
                   and re.fullmatch('[a-f0-9]{32}',str(r.get('id','')))]
        active = data.get('enabled',True) if enabled is None else enabled
        result = {'automatic':active}
        def persist():
            atomic_json(LOG,dict(enabled=active,records=records),private=True)

        for record in records[:]:
            if record['time'] < now-7*DAY:
                (backups/record['id']).unlink(missing_ok=True)
                records.remove(record)
        if enabled is not None or len(records)!=len(data.get('records',[])):
            persist()
        if undo:
            record = next((r for r in records if r['id']==undo and not r.get('undone')),None)
            result['undone'] = bool(record and restore(record))
            if result['undone']:
                record['undone'] = True
                persist()
                (backups/undo).unlink(missing_ok=True)
        if automatic and active and len(records)<MAX:
            # Never replay old journal entries or keep applying an undone fix.
            for row in rows[:MAX]:
                if not 0 <= now-row['stamp'] < 120_000000 or any(r['name']==row['name'] and (r['action']!='mkdir' or r['key']==row['key']) for r in records):
                    continue
                try:
                    candidate = plan(row)
                except (OSError,ValueError,TypeError):
                    continue
                if not candidate:
                    continue
                path, old, action, new = candidate
                from healing_policy import policy
                if not policy()["directories" if action == "mkdir" else "shortcuts"]:
                    continue
                token = os.urandom(16).hex()
                if action == 'mkdir':
                    try:
                        path.mkdir(mode=0o700)
                    except OSError:
                        continue
                    info = path.lstat()
                    record = dict(id=token,name=row['name'],key=row['key'],stamp=row['stamp'],
                                  time=now,action=action,path=str(path),dev=info.st_dev,ino=info.st_ino)
                    records.append(record)
                    try:
                        persist()
                    except OSError:
                        restore(record)
                        raise
                    if len(records)>=MAX:
                        break
                    continue
                original,mode = old
                backups.mkdir(mode=0o700,exist_ok=True)
                backup = backups/token
                with backup.open('xb') as f:
                    os.fchmod(f.fileno(),0o600)
                    f.write(original)
                    f.flush()
                    os.fsync(f.fileno())
                record = dict(id=token, name=row['name'], key=row['key'], stamp=row['stamp'],
                              time=now, action=action, path=str(path), before=digest(original),after=digest(new),mode=mode)
                records.append(record)
                try:
                    persist()
                    applied = replace_checked(path,original,mode,new)
                except OSError:
                    applied = False
                if not applied:
                    records.remove(record)
                    persist()
                    backup.unlink()
                if len(records)>=MAX:
                    break
        result['repairs'] = [{k:r[k] for k in ('name','key','stamp','action','id')}
                             for r in reversed(records) if not r.get('undone')]
        return result
