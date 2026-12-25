"""One launch without disk caches. Never move shared Quickshell files."""
import os
import time
from feature_common import STATE, atomic_json, read_json
import healing_policy

REQUEST=STATE/'cache-trial-request.json'
RESULT=STATE/'cache-trial-result.json'


def request(enable):
    if enable:
        atomic_json(REQUEST,{'once':True},private=True)
    else:
        REQUEST.unlink(missing_ok=True)


def complete(token,state):
    if not token:
        return
    row=read_json(RESULT)
    if row.get('id')==token and row.get('state')=='trial':
        row['state']=state
        atomic_json(RESULT,row,private=True)


def prepare(safe,record):
    if os.getenv('HYPRSTACK_NESTED'):
        return {}
    previous=read_json(RESULT)
    if previous.get('state')=='trial':
        complete(previous.get('id'),'interrupted')
    if safe:
        return {}
    once=read_json(REQUEST).get('once') is True
    if not once:
        # Only the first new abnormal exit qualifies. Never repeat the trial
        # on a subsequent clean restart within the crash-loop window.
        if not record.get('retry') or not healing_policy.enabled('startup'):
            return {}
        if time.time()-previous.get('stamp',0)<86400:
            return {}
    overrides={}
    if not any(k in os.environ for k in ('QML_DISABLE_DISK_CACHE','QML_DISK_CACHE_PATH','QML_FORCE_DISK_CACHE','QML_DISK_CACHE')):
        overrides['QML_DISABLE_DISK_CACHE']='1'
    if not any(k in os.environ for k in ('QSG_RHI_PIPELINE_CACHE_LOAD','QSG_RHI_PIPELINE_CACHE_SAVE',
                                         'QSG_RHI_DISABLE_DISK_CACHE','QSG_RHI_DISABLE_SHADER_DISK_CACHE','QT_DISABLE_SHADER_DISK_CACHE')):
        overrides['QSG_RHI_DISABLE_DISK_CACHE']='1'
    if once:
        request(False)
    token=os.urandom(16).hex()
    atomic_json(RESULT,dict(id=token,stamp=int(time.time()),rule='startup',state='trial' if overrides else 'explicit',files=[],
                            caches=list(overrides)),private=True)
    if not overrides:
        return {}
    return dict(overrides,HICS_CACHE_TRIAL=token,HICS_TRIAL_KEYS=','.join(overrides))


def receipt():
    row=read_json(RESULT)
    if (row.get('rule')=='startup' and row.get('state') in ('trial','ready','unhealthy','interrupted','explicit')
            and isinstance(row.get('stamp'),int) and 0<=time.time()-row['stamp']<7*86400
            and isinstance(row.get('id'),str) and len(row['id'])==32):
        return dict(id=row['id'],rule='startup',state=row['state'],stamp=row['stamp'],files=[])
    return None
