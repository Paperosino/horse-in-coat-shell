"""Private, bounded launch history. Never persist command lines or raw journal text."""
from issue_repair import SERVICES
import issue_patterns
import xdg_fixes
import fcntl
import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path
from feature_common import STATE, atomic_json, read_json

FILE = STATE / 'launch-issues.json'
FAILED = 'd9b373ed55a64feb8242e02dbe79a49c'
EXIT = '98e322203f7a4ed290d09fe03c09fe15'
CORE = 'fc2e22bc6ee647b6b90729ab34a250b1'
LIMIT = 40
RULES = [
    ('dns', r'temporary failure in name resolution|name or service not known|could not resolve host'),
    ('certificate', r'certificate (?:verify failed|has expired|is not yet valid)|TLS certificate error'),
    ('files', r'too many open files|file descriptor limit'),
    ('interpreter', r'bad interpreter|missing interpreter'),
    ('gpu', r'failed to (?:initialize|create) (?:EGL|OpenGL|Vulkan)|VK_ERROR_INCOMPATIBLE_DRIVER'),
    ('portal', r'(?:org\.freedesktop\.portal|xdg-desktop-portal).*(?:unavailable|failed|not provided|not found|timeout)'),
    ('audio', r'(?:pipewire|pulseaudio).*(?:connection refused|not available|failed to connect)'),
    ('port', r'address already in use|адрес уже используется'),
    ('flatpak', r'(flatpak|app/|runtime/).*(not installed|не установлен|no such ref)'),
    ('library', r'error while loading shared libraries|undefined symbol|cannot open shared object'),
    ('disk', r'no space left|нет места|quota exceeded|enospc'),
    ('readonly', r'read.only file system|только для чтения'),
    ('permission', r'permission denied|access denied|отказано в доступе|operation not permitted'),
    ('display', r'cannot open display|could not connect to display|failed to connect to wayland'),
    ('platform', r'qt platform plugin|no qt platform'),
    ('qml', r'failed to load configuration|failed to load component|module .+ is not installed|is not a type'),
    ('memory', r'out of memory|cannot allocate memory|bad_alloc'),
    ('busy', r'address already in use|already running|уже запущен'),
    ('bus', r'failed to connect to bus|org.freedesktop.dbus.error'),
    ('timeout', r'timed out|timeout|время ожидания'),
    ('folder', r'working directory|рабочий каталог'),
    ('invalid', r'exec format|invalid desktop|not a valid desktop'),
    ('missing', r'no such file|not found|нет такого файла|не найден|failed to execute child process'),
]

def reason(text, fallback='launch'):
    return issue_patterns.classify(text) or xdg_fixes.classify(text) or next((key for key, pattern in RULES if re.search(pattern, text[:16384], re.I)), fallback)

def item(name, key, detail='', stamp=None):
    return dict(name=re.sub(r'[^\w ·.@()+\\:-]', '_', name)[:160], key=key,
                detail=detail[:200], stamp=stamp or time.time_ns()//1000)

def save(rows=(), seen=0):
    FILE.parent.mkdir(parents=True, exist_ok=True)
    with FILE.with_suffix('.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        data = read_json(FILE)
        old = data.get('rows', [])
        old = [r for r in old if isinstance(r,dict) and type(r.get('stamp')) is int
               and all(isinstance(r.get(k),str) for k in ('name','key','detail'))] if isinstance(old,list) else []
        for row in old:
            if row['name'] == 'hics _ XWayland authorization' and row['key'] == 'startup':
                row.update(name='hics · XWayland authorization', key='xwayland')
        if type(data.get('seen')) is not int:
            data['seen']=0
        cutoff = (time.time()-7*86400)*1e6
        unique = {}
        for row in sorted([*rows, *old], key=lambda r:r['stamp'], reverse=True):
            if row['stamp'] < cutoff:
                continue
            group = (row['name'], row['key'])
            if group not in unique:
                unique[group] = row
        current = dict(rows=list(unique.values())[:LIMIT], seen=max(data.get('seen',0),seen))
        if current != data:
            atomic_json(FILE, current, private=True)
        return current

def exit_reason(code, killed):
    if killed:
        try:
            sig = signal.Signals(int(code)).name
        except ValueError:
            sig = 'signal'
        return sig if sig in ('SIGSEGV','SIGABRT','SIGILL','SIGFPE','SIGBUS','SIGKILL','SIGSYS') else 'signal'
    return {'203':'missing','200':'folder','126':'permission','127':'missing','137':'SIGKILL'}.get(str(code),'exit')

def shell_exit(code):
    save([item('hics',exit_reason(abs(code),code<0),f'exit = {code}')])

def journal(matches, count, fields):
    cmd = ['journalctl','--quiet','--no-pager','--since=-7days','-n',str(count),
           '-o','json','--output-fields='+fields,*matches]
    result = subprocess.run(cmd, capture_output=True, timeout=4, check=True)
    return [json.loads(line) for line in result.stdout.splitlines() if len(line)<65536]

def collect():
    uid = str(os.getuid())
    events = journal(['_UID='+uid,'_COMM=systemd','MESSAGE_ID='+FAILED,'MESSAGE_ID='+EXIT,
                      '+','COREDUMP_UID='+uid,'MESSAGE_ID='+CORE], 180,
                     'MESSAGE_ID,USER_UNIT,USER_INVOCATION_ID,UNIT_RESULT,EXIT_CODE,EXIT_STATUS,COREDUMP_EXE,COREDUMP_COMM,COREDUMP_SIGNAL')
    rows, probes = [], {}
    for event in reversed(events):
        stamp = int(event['__REALTIME_TIMESTAMP'])
        if event['MESSAGE_ID']==CORE:
            code = str(event.get('COREDUMP_SIGNAL',0))
            rows.append(item(Path(str(event.get('COREDUMP_EXE') or event.get('COREDUMP_COMM','?'))).name,exit_reason(code,True),'signal = '+code,stamp))
            continue
        unit = event.get('USER_UNIT','')
        if not isinstance(unit,str) or not (unit in SERVICES or unit.startswith(('app-','hic-','hics-','hyprstack-')) or '@autostart.service' in unit):
            continue
        result = event.get('UNIT_RESULT')
        if result in ('exit-code','core-dump','signal'):
            continue  # The matching EXIT record has the actual code.
        if result:
            key = result if result in ('start-limit-hit','oom-kill','timeout','watchdog','resources','protocol') else 'service'
            row = item(unit,key,'result = '+str(result),stamp)
        else:
            code = str(event.get('EXIT_STATUS','?'))
            kind = str(event.get('EXIT_CODE','exited'))
            if (kind,code) in [('exited','0'),('killed','15'),('killed','2'),('killed','1')]:
                continue
            row = item(unit,exit_reason(code,kind!='exited'),kind+' = '+code,stamp)
            if kind == 'exited':
                row['key'] = issue_patterns.status(code) or row['key']
            inv = event.get('USER_INVOCATION_ID','')
            if row['key'] in ('exit','missing','unit-directory') and re.fullmatch('[a-f0-9]{32}',inv) and len(probes)<6:
                probes.setdefault(unit,(inv,row))
        rows.append(row)
    if probes:
        lookup = {inv:row for inv,row in probes.values()}
        logs = journal(['_UID='+uid,*['_SYSTEMD_INVOCATION_ID='+i for i in lookup]],48,
                       '_SYSTEMD_INVOCATION_ID,MESSAGE')
        for log in reversed(logs):
            row = lookup.get(log.get('_SYSTEMD_INVOCATION_ID'))
            if row and row['key'] in ('exit','missing','unit-directory') and isinstance(log.get('MESSAGE'),str):
                precise = reason(log['MESSAGE'],'')
                if precise and (row['key']=='exit' or precise in ('invalid','permission','interpreter') or xdg_fixes.path_for(precise)):
                    row['key']=precise
        # Collapse earlier retries from the same restart burst.
        rows = [r for r in rows if r['key']!='exit' or r['name'] not in probes or
                probes[r['name']][1]['stamp']-r['stamp']>120000000 or r is probes[r['name']][1]]
    return rows

if __name__=='__main__':
    try:
        op = sys.argv[1]
        if op in ('undo','automatic'):
            data=save()
        elif op=='record':
            payload=json.load(sys.stdin)
            message=payload['message']
            key=message if message in ('terminal','workspace','launch','xkb') else reason(message)
            data=save([item(payload['name'],key,'hics' if key==message else 'GIO')])
        elif sys.argv[1]=='seen':
            data=save(seen=int(sys.argv[2]))
        else:
            try:
                data=save(collect())
            except (OSError,ValueError,subprocess.SubprocessError):
                data=save()
                data['unavailable']=True
        if op != 'seen':
            import safe_repairs
            fresh = [row for row in data['rows'] if row['stamp'] > data['seen']]
            try:
                data.update(safe_repairs.update(fresh,
                    automatic=op in ('list','record') and '--automatic' in sys.argv[2:],
                    undo=sys.argv[2] if op=='undo' else '',
                    enabled=sys.argv[2]=='on' if op=='automatic' else None))
            except (OSError,ValueError,TypeError,KeyError,RuntimeError):
                data['repairUnavailable']=True
        print(json.dumps(data))
    except (OSError,ValueError,KeyError,TypeError) as error:
        print(json.dumps({'error':str(error)}))
