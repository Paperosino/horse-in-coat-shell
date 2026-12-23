"""Reconcile failed user services without restarting live or intentionally stopped units."""
from issue_repair import SERVICES, ctl, state, service_repair

# Dependency order matters if the audio server and its clients both failed.
UNITS = ('pipewire.service','wireplumber.service','pipewire-pulse.service',
         'xdg-desktop-portal-hyprland.service','xdg-desktop-portal-gtk.service',
         'xdg-desktop-portal.service','hics-desktop.service','hics-displays.service',
         'hics-configuration.service','hics-palette-bridge.service','hics-equalizer.service')


def failed():
    rows=ctl('list-units','--failed','--type=service','--plain','--no-legend','--no-pager',*UNITS)
    return {row.split()[0] for row in rows.splitlines() if row.strip()} & SERVICES


def plan(unit):
    if unit not in UNITS or unit not in SERVICES:
        raise ValueError('Unknown unit')
    info=state(unit)
    if info.get('ActiveState')!='failed':
        return 'ok'
    if (info.get('LoadState')!='loaded' or info.get('NeedDaemonReload')!='no'
            or info.get('UnitFileState') not in ('enabled','enabled-runtime','static','indirect','alias')):
        return 'blocked'
    if info.get('Result')=='start-limit-hit':
        return 'resume'
    if info.get('Result') not in ('exit-code','signal','core-dump','timeout','watchdog','protocol'):
        return 'blocked'
    return 'start'


def apply(unit, expected):
    # Re-evaluate the exact operation, never escalate start to reset-failed.
    if expected not in ('start','resume') or plan(unit)!=expected:
        return 'changed'
    result=service_repair(unit,'service',expected)
    if not result.get('done'):
        return 'changed'
    return 'fixed'
