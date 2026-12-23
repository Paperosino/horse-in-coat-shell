"""Opt-in session reconciliation. Do not copy the whole process environment."""
import os
from pathlib import Path
import re
import subprocess

import appearance_themes as themes
import binding_recovery
from feature_common import CONFIG, read_json
from issue_repair import ctl, run, missing_environment


def manager():
    return dict(line.split('=',1) for line in ctl('show-environment').splitlines() if '=' in line)


def inspect(rule):
    if rule=='bindings':
        return binding_recovery.missing()[1]
    wl=os.getenv('WAYLAND_DISPLAY','')
    sock=Path(os.getenv('XDG_RUNTIME_DIR','/'))/wl
    if not re.fullmatch(r'wayland-\d+',wl) or not sock.is_socket() or sock.stat().st_uid!=os.getuid():
        return {}
    live=manager()
    if live.get('WAYLAND_DISPLAY')!=wl:
        return {key:os.environ[key] for key in missing_environment()} if rule=='environment' else {}
    desired=themes.session_environment()
    if rule=='environment':
        values={key:os.environ[key] for key in missing_environment()}
        for name in ('QT_QPA_PLATFORMTHEME','QT_QUICK_CONTROLS_CONF','GTK2_RC_FILES'):
            if os.getenv(name)==desired[name] and (name=='QT_QPA_PLATFORMTHEME' or Path(desired[name]).is_file()):
                values[name]=desired[name]
        for name in ('QT_SCALE_FACTOR','QT_SCREEN_SCALE_FACTORS'):
            val=os.getenv(name,'')
            if len(val)<512 and re.fullmatch(r'(?:[\w.-]+=)?[0-9](?:\.\d+)?(?:;(?:[\w.-]+=)?[0-9](?:\.\d+)?)*',val):
                if all(0.25<=float(x.split('=')[-1])<=8 for x in val.split(';')):
                    values[name]=val
        return {k:v for k,v in values.items() if live.get(k)!=v}
    theme=desired['XCURSOR_THEME']
    size=desired['XCURSOR_SIZE']
    if not re.fullmatch(r'[\w.+ -]{1,128}',theme) or read_json(CONFIG/'appearance.json').get('cursors')!=theme:
        return {}
    values={k:v for k,v in desired.items() if k.startswith(('XCURSOR_','HYPRCURSOR_'))}
    mismatch=any(live.get(k)!=v for k,v in values.items())
    if os.getenv('DISPLAY'):
        resources=dict(re.findall(r'^Xcursor\.(theme|size):[ \t]*(.+)$',run('xrdb','-query'),re.M))
        mismatch |= resources.get('theme')!=theme or resources.get('size')!=size
    for version in ('3.0','4.0'):
        gtk=themes.ini(CONFIG.parent/f'gtk-{version}/settings.ini')
        mismatch |= gtk.get('Settings','gtk-cursor-theme-name',fallback='')!=theme or gtk.get('Settings','gtk-cursor-theme-size',fallback='')!=size
    return values if mismatch else {}


def apply(rule):
    values=inspect(rule)
    if not values:
        return
    if rule=='bindings':
        if not binding_recovery.restore():
            raise ValueError('Shortcut unavailable')
        return
    if rule=='cursor':
        theme=values['XCURSOR_THEME']
        size=values['XCURSOR_SIZE']
        if theme not in {t['id'] for t in themes.catalogue()['cursors']}:
            raise ValueError('Unknown cursor')
        run('hyprctl','setcursor',theme,size)
        if os.getenv('DISPLAY'):
            subprocess.run(['xrdb','-nocpp','-merge'],input=f'Xcursor.theme: {theme}\nXcursor.size: {size}\n',
                           text=True,check=True,timeout=6,capture_output=True)
        themes.set_gtk(CONFIG.parent,'cursors',theme,int(size))
    run('dbus-update-activation-environment','--systemd',*[k+'='+v for k,v in values.items()])
    if inspect(rule):
        raise RuntimeError('Session changed')
