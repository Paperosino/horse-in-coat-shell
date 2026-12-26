"""One-shot recovery worker. The journal never contains file contents."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import signal
import shell_recovery
import sys
import tempfile
import time

from feature_common import STATE, atomic_json, read_json, output
import healing_policy as policy
import healing_files as files
import issue_repair
import healing_units as units
import healing_startup as startup_trial

LOG = STATE/'self-healing.json'
BACK = STATE/'healing-backups'
FILE_RULES = ('associations','autostart','gtk','qt','icons','mime','fonts')
LINKS = ('network','bluetooth','dns')
SESSION = ('environment','cursor','bindings')


def digest(data):
    return None if data is None else hashlib.sha256(data).hexdigest()


def replace(rule,path,expected,data,mode):
    if data is None:
        if digest(files.original(rule,path)) != expected:
            raise ValueError('Changed')
        path.unlink()
    else:
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            src=Path(tmp)/'new'
            src.write_bytes(data)
            src.chmod(mode)
            if digest(files.original(rule,path)) != expected:
                raise ValueError('Changed')
            if expected is None:
                os.link(src,path)
                src.unlink()
            else:
                os.replace(src,path)
    if files.original(rule,path)!=data:
        raise ValueError('Verification failed')


def backup(row,i):
    if not re.fullmatch('[a-f0-9]{32}',row['id']):
        raise ValueError('Invalid receipt')
    return BACK/(row['id']+'-'+str(i))


def rollback(row):
    rule=row['rule']
    changes=[]
    for i,entry in enumerate(row['files']):
        path=Path(entry['path'])
        current=digest(files.original(rule,path))
        if current==entry['old']:
            continue
        if current!=entry['new'] or path.stat().st_mode & 0o777 != entry['mode']:
            raise ValueError('Later edit')
        data=backup(row,i).read_bytes() if entry['old'] else None
        if digest(data)!=entry['old']:
            raise ValueError('Bad backup')
        changes.append((rule,path,current,data,entry['mode']))
    for change in changes:
        replace(*change)
    if rule=='autostart':
        issue_repair.ctl('daemon-reload')


def commit(row,changes,save):
    BACK.mkdir(mode=0o700,parents=True,exist_ok=True)
    if BACK.is_symlink() or BACK.stat().st_mode & 0o077:
        raise ValueError('Unsafe backup folder')
    for i,(path,old,new) in enumerate(changes):
        mode=path.stat().st_mode & 0o777 if old is not None else 0o600
        if old is not None:
            with backup(row,i).open('xb') as f:
                f.write(old)
        row['files'].append(dict(path=str(path),old=digest(old),new=digest(new),mode=mode))
    row['state']='pending'
    save()
    for entry,(path,old,new) in zip(row['files'],changes):
        replace(row['rule'],path,entry['old'],new,entry['mode'])
    if row['rule']=='autostart':
        from system_controls import autostart_list
        issue_repair.ctl('daemon-reload')
        valid={r['path'] for r in autostart_list() if r['enabled'] and not r.get('issue')}
        if any(str(p) not in valid for p,_,_ in changes):
            raise ValueError('Still invalid')


def process(op,key='',value='',context=None):
    now=int(time.time())
    journal=read_json(LOG)
    history=journal.setdefault('history',[])
    status=journal.setdefault('status',{})
    attempts=journal.setdefault('attempts',{})
    # A no-op probe may change the displayed status without making an attempt.
    successful=journal.setdefault('linkSuccess',{})
    for link in LINKS[:2]:
        if link in attempts and status.get(link)=='fixed':
            successful.setdefault(link,attempts[link])
    events=[]

    def save():
        atomic_json(LOG,journal,private=True)

    def report(row,state):
        if row['rule'] in LINKS[:2] and state=='fixed':
            successful[row['rule']]=row['stamp']
        row['state']=state
        status[row['rule']]=state
        events.append(row)
        save()

    if op=='trial':
        if key not in ('on','off'):
            raise ValueError()
        startup_trial.request(key=='on',value or 'both')
    if op=='set':
        if value not in ('on','off'):
            raise ValueError()
        policy.set_rule(key,value=='on')
    if op=='resume' and key not in units.UNITS:
        raise ValueError()
    if op=='fix' and key not in SESSION+FILE_RULES+units.UNITS+LINKS:
        raise ValueError()
    for row in history:
        if now-row['stamp']>=7*86400 and row['state'] not in ('pending','undoing'):
            continue
        undo=op=='undo' and row['id']==key and row['state'] in ('fixed','conflict') and row['files']
        if undo:
            row['state']='undoing'
            save()
        if undo or (row['state'] in ('pending','undoing') and op in ('auto','wake')):
            undo=row['state']=='undoing'
            try:
                rollback(row)
            except Exception:
                attempts[row['rule']]=now+6*86400
                report(row,'conflict')
            else:
                attempts[row['rule']]=now+6*86400
                report(row,'undone' if undo else 'reverted')
    if op=='undo' and not events:
        raise ValueError('Expired')
    startup=units.UNITS+SESSION+FILE_RULES
    rules={'check':startup,'auto':startup,'wake':units.UNITS+SESSION,
           'links':LINKS[:2],'lookup':('dns',),'failures':units.UNITS+('autostart','associations'),'fix':(key,),'resume':(key,)}.get(op,())
    auto=op in ('auto','wake','failures','links','lookup')
    failed=None
    for rule in rules:
        if auto and not policy.enabled(rule):
            continue
        if rule in units.UNITS and (auto or op=='check'):
            if failed is None:
                try:
                    failed=units.failed()
                except (OSError,subprocess.SubprocessError):
                    failed=False
            if failed is False:
                status[rule]='unavailable'
                continue
            if rule not in failed:
                status[rule]='ok'
                continue
        cooldown=90 if rule in LINKS[:2] and successful.get(rule)==attempts.get(rule) else 86400
        if auto and now-attempts.get(rule,0)<cooldown:
            if rule in units.UNITS:
                status[rule]='cooldown'
            continue
        if auto and rule in ('fonts','icons','mime'):
            checks=journal.setdefault('cacheChecks',{})
            if now-checks.get(rule,0)<21600:
                continue
            checks[rule]=now
        if auto and any(r['state']=='conflict' and r['rule']==rule for r in history):
            continue
        row=dict(id=os.urandom(16).hex(),stamp=now,rule=rule,files=[],state='checking')
        try:
            changes=[]
            if rule in LINKS:
                import healing_links
                target=healing_links.plan(rule,context or {})
                if not target:
                    status[rule]=('noResolver' if target is None else 'empty') if rule=='dns' else 'ok'
                    continue
            elif rule in units.UNITS:
                action=units.plan(rule)
                if action in ('ok','blocked') or (action=='resume' and op!='resume') or (op=='resume' and action!='resume'):
                    status[rule]='found' if action=='start' else action
                    continue
            elif rule in SESSION:
                import healing_session
                if not healing_session.inspect(rule):
                    status[rule]='ok'
                    continue
            else:
                size=0
                for path,old,new in files.generate(rule):
                    size+=len(old or b'')+len(new)
                    if len(changes)>=16 or size>16*1024*1024:
                        raise ValueError('Batch too large')
                    changes.append((path,old,new))
                if not changes:
                    status[rule]='ok'
                    continue
            if op=='check':
                status[rule]='found'
                continue
            if auto and not policy.enabled(rule):
                continue
            previous_attempt=attempts.get(rule)
            successful.pop(rule,None)
            attempts[rule]=now
            history.insert(0,row)
            if rule in LINKS:
                save()
                outcome=healing_links.apply(rule,context or {},target)
                if rule=='dns' and outcome in ('noResolver','empty'):
                    # A manual no-op must neither consume nor reset the daily budget.
                    if previous_attempt is None:attempts.pop(rule,None)
                    else:attempts[rule]=previous_attempt
                    history.remove(row)
                    status[rule]=outcome
                    save()
                    continue
                if outcome in ('ok','changed') and rule in LINKS[:2]:
                    # The target changed before activation. No command was sent.
                    attempts.pop(rule,None)
                    if outcome=='ok':
                        history.remove(row)
                        status[rule]='ok'
                        save()
                        continue
                report(row,outcome)
                continue
            if rule in units.UNITS:
                save()
                report(row,units.apply(rule,action))
                continue
            if rule in SESSION:
                save()
                healing_session.apply(rule)
            else:
                commit(row,changes,save)
            report(row,'fixed')
        except Exception as error:
            row['reason']=type(error).__name__
            if row not in history:
                history.insert(0,row)
            if auto:
                successful.pop(rule,None)
                attempts[rule]=now
            state='failed'
            if row['state']=='pending':
                try:
                    rollback(row)
                    state='reverted'
                except Exception:
                    state='conflict'
            report(row,state)

    trials=startup_trial.receipts()
    if trials:
        trial=trials[0]
        status['startup']=trial['state']
        indexed={r['id']:r for r in history}
        for entry in trials:
            current=indexed.get(entry['id'])
            if current is None:
                indexed[entry['id']]=entry
                history.append(entry)
            elif current['rule']=='startup':
                current.update(entry)
        order={r['id']:i for i,r in enumerate(trials)}
        history.sort(key=lambda r:(-r['stamp'],order.get(r['id'],len(order))))
        if (op in ('auto','trial-status') and trial['state']!='trial'
                and journal.get('notifiedTrial')!=[trial['id'],trial['state']]):
            events.append(trial)
            journal['notifiedTrial']=[trial['id'],trial['state']]
    else:
        status.pop('startup',None)
    # A status read or failed probe must not discard an interrupted transaction.
    pending=[r for r in history if r['state'] in ('pending','undoing')]
    completed=[r for r in history if r not in pending and now-r['stamp']<7*86400]
    history[:]=pending+completed[:max(0,40-len(pending))]
    save()
    keep={backup(r,i) for r in history for i in range(len(r['files']))}
    if BACK.is_dir() and not BACK.is_symlink():
        for path in BACK.iterdir():
            if path not in keep and re.fullmatch('[a-f0-9]{32}-[0-9]+',path.name) and path.is_file():
                path.unlink()

    def public(r):
        return dict(id=r['id'],scope=r.get('scope',''),stamp=r['stamp'],rule=r['rule'],state='checking' if r['state']=='undoing' else r['state'],reason=r.get('reason',''),
                    undoable=bool(r['files']) and r['state'] in ('fixed','conflict'))
    try:
        crashes=shell_recovery.crash_history(shell_recovery.read(shell_recovery.RECORD))
    except (OSError,ValueError):
        crashes=[]
    for crash in crashes:
        code=crash['code']
        try:
            crash['cause']='' if code is None else signal.Signals(-code).name if code<0 else 'exit '+str(code)
        except ValueError:
            crash['cause']=str(code)
        crash['repeats']=sum(1 for c in crashes if c['phase']==crash['phase'] and c['code']==code)
    pending_trial=startup_trial.pending()
    return dict(crashes=crashes[::-1],trialScope=pending_trial.get('scope','both'),trialPending=pending_trial.get('once') is True, active=read_json(STATE/'automatic-repairs.json').get('enabled',True) is True, rules=policy.policy(),status=status,history=list(map(public,history)),events=list(map(public,events)))


if __name__=='__main__':
    os.umask(0o077)
    STATE.mkdir(parents=True,exist_ok=True)
    with (STATE/'self-healing.lock').open('a') as lock:
        try:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            context=json.loads(sys.stdin.buffer.read(8193)) if sys.argv[1]=='links' else {}
            output(process(*sys.argv[1:],context=context))
        except Exception as exc:
            output({'error':'hics · '+type(exc).__name__})
