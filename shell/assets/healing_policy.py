"""Shared per-user policy for the session, display and configuration workers."""
from healing_units import UNITS
from feature_common import CONFIG, STATE, read_json, atomic_json

PREFS = CONFIG/'self-healing.json'
RULES = ('startup','network','bluetooth','dns','associations','autostart','shortcuts','directories','gtk','qt','fonts','icons','mime','cursor',
         'environment','json','monitors','widgets','bindings') + UNITS
# Session-wide environment changes and login commands require explicit opt-in.
OPT_IN = {'startup','network','bluetooth','dns','associations','environment','cursor','autostart','bindings'} | set(UNITS)


def policy():
    values = read_json(PREFS)
    return {key: values.get(key, key not in OPT_IN) is True for key in RULES}


def enabled(key):
    return read_json(STATE/'automatic-repairs.json').get('enabled', True) is True and policy()[key]


def set_rule(key, value):
    if key not in RULES or type(value) is not bool:
        raise ValueError('Unknown self-healing rule')
    values = policy()
    values[key] = value
    atomic_json(PREFS, values, private=True)
