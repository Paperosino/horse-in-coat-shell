"""One launch without disk caches. Never move shared Quickshell files."""
import os
import re
import shell_recovery
import time
from feature_common import STATE, atomic_json
import healing_policy

REQUEST=STATE/'cache-trial-request.json'
RESULT=STATE/'cache-trial-result.json'


def read_state(path):
    try:
        return shell_recovery.strict_object(shell_recovery.read_text(path,64*1024))
    except (OSError,ValueError):
        return {}


def pending():
    data=read_state(REQUEST)
    if data.get('once') is True and data.get('scope','both') in ('qml','graphics','both'):
        return data
    return {}


def mode(keys):
    qml='QML_DISABLE_DISK_CACHE' in keys
    graphics='QSG_RHI_DISABLE_DISK_CACHE' in keys
    return ('both' if graphics else 'qml') if qml else ('graphics' if graphics else 'normal')


def request(enable,scope='both'):
    if scope not in ('both','qml','graphics'):
        raise ValueError('Unknown cache scope')
    if enable:
        atomic_json(REQUEST,{'once':True,'scope':scope},private=True)
    else:
        REQUEST.unlink(missing_ok=True)


def complete(token,state):
    if not token:
        return
    row=read_state(RESULT)
    allowed={'trial':('ready','unhealthy','interrupted','crashed'),
             'ready':('stable','unhealthy','crashed','incomplete')}
    if state=='interrupted' and row.get('state')=='ready':
        state='incomplete'
    if receipt(row) and row.get('id')==token and state in allowed.get(row.get('state'),()):
        row['state']=state
        atomic_json(RESULT,row,private=True)


def prepare(safe,record):
    if os.getenv('HYPRSTACK_NESTED'):
        return {}
    previous=read_state(RESULT)
    if previous.get('state') in ('trial','ready'):
        complete(previous.get('id'),'interrupted')
    if safe:
        return {}
    request_data=pending()
    once=request_data.get('once') is True
    scope=request_data.get('scope','both') if once else 'both'
    if not once:
        # Only the first new abnormal exit qualifies. Never repeat the trial
        # on a subsequent clean restart within the crash-loop window.
        if not record.get('retry') or not healing_policy.enabled('startup'):
            return {}
        if previous and (not receipt(previous) or time.time()-previous['stamp']<86400):
            return {}
    overrides={}
    if scope!='graphics' and not any(k in os.environ for k in ('QML_DISABLE_DISK_CACHE','QML_DISK_CACHE_PATH','QML_FORCE_DISK_CACHE','QML_DISK_CACHE')):
        overrides['QML_DISABLE_DISK_CACHE']='1'
    if scope!='qml' and not any(k in os.environ for k in ('QSG_RHI_PIPELINE_CACHE_LOAD','QSG_RHI_PIPELINE_CACHE_SAVE',
                                         'QSG_RHI_DISABLE_DISK_CACHE','QSG_RHI_DISABLE_SHADER_DISK_CACHE','QT_DISABLE_SHADER_DISK_CACHE')):
        overrides['QSG_RHI_DISABLE_DISK_CACHE']='1'
    prior=receipts()[:11]
    token=os.urandom(16).hex()
    atomic_json(RESULT,dict(id=token,stamp=int(time.time()),rule='startup',state='trial' if overrides else 'explicit',files=[],
                            caches=list(overrides),prior=prior),private=True)
    if once:
        request(False)
    if not overrides:
        return {}
    return dict(overrides,HICS_CACHE_TRIAL=token,HICS_TRIAL_KEYS=','.join(overrides))


def receipt(row=None):
    if row is None:
        row=read_state(RESULT)
    if not isinstance(row,dict):
        return None
    if (row.get('rule')=='startup' and row.get('state') in ('trial','ready','unhealthy','interrupted','explicit','stable','crashed','incomplete')
            and type(row.get('stamp')) is int and 0<=time.time()-row['stamp']<7*86400
            and isinstance(row.get('id'),str) and re.fullmatch('[a-f0-9]{32}',row['id'])):
        caches=row.get('caches')
        scope=mode(caches) if isinstance(caches,list) else row.get('scope')
        if scope not in ('normal','both','graphics','qml'):
            return None
        return dict(id=row['id'],rule='startup',state=row['state'],stamp=row['stamp'],files=[],scope=scope)
    return None


def receipts():
    # Keep terminal results even if the UI did not run between launches.
    row=read_state(RESULT)
    prior=row.get('prior')
    rows=[row]+(prior[:11] if isinstance(prior,list) else [])
    return [entry for item in rows if (entry:=receipt(item))]
