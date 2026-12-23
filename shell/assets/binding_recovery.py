"""Re-register a missing shell callback only when its original chord is free."""
import json
import os
from pathlib import Path
import re
from issue_repair import run


def missing():
    signature = os.getenv('HYPRLAND_INSTANCE_SIGNATURE','')
    if not re.fullmatch(r'[\w.-]+',signature):
        return '', []
    file = Path(os.environ['XDG_RUNTIME_DIR'])/('hics-shortcuts-'+signature+'.json')
    if file.is_symlink() or not file.is_file() or file.stat().st_size>1048576:
        return '', []
    data = json.loads(file.read_bytes())
    token = data.get('generation','')
    if not re.fullmatch('[a-zA-Z0-9]+',token):
        return '', []
    binds = json.loads(run('hyprctl','-j','binds'))
    slots = set()
    descriptions = set()
    for b in binds:
        if b.get('submap'):
            continue
        slots.add((b.get('modmask'),b.get('key','').upper()))
        descriptions.add(b.get('description'))
    result=[]
    for entry in data.get('recovery',[]):
        keys = [k.strip().upper() for k in entry['keys'].split('+')]
        masks = {'CTRL':4,'CONTROL':4,'SUPER':64,'SHIFT':1,'ALT':8}
        if not all(k in masks for k in keys[:-1]) or not re.fullmatch('[A-Z0-9_]+',keys[-1]):
            continue
        chord = (sum(masks[k] for k in keys[:-1]), keys[-1])
        if chord not in slots and entry['description'] not in descriptions and type(entry['index']) is int:
            result.append(entry['index'])
    return token, result


def restore():
    token, indices = missing()
    if not token or not indices:
        return False
    for index in indices[:16]:
        script = f'return hics_shortcuts.recover("{token}",{index})'
        if run('hyprctl','repl',script).strip()!='true':
            raise RuntimeError('Shortcut changed during recovery')
    current, remaining = missing()
    return current==token and not remaining
