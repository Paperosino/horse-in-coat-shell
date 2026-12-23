"""Specific launch errors to check before generic substring heuristics.

Diagnostics are hints. Never authorize a repair from a journal message alone.
"""

import re

# systemd.exec(5), "Process Exit Codes", and systemd-analyze exit-status.
# Match only manager-reported exits, never signals or arbitrary shell returns.
# Exclude CONFIRM (user cancellation), reserved gaps and generic EXCEPTION.
_STATUS = {
    str(number): reason
    for reason, codes in {
        'folder': (200,),
        'unit-scheduling': (201, 211, 212, 214, 215, 242),
        'unit-io': (202, 208, 209, 222),
        'missing': (203,),
        'memory': (204,),
        'limits': (205,),
        'resources': (206, 207, 219, 220, 245, 246),
        'namespace': (210, 225, 226),
        'unit-policy': (213, 218, 227, 228, 229, 230, 231, 232, 236, 244),
        'identity': (216, 217, 235),
        'credentials': (224, 237, 243),
        'unit-directory': (233, 238, 239, 240, 241),
    }.items()
    for number in codes
}


def status(code: str) -> str:
    """Map a systemd EXIT_STATUS when EXIT_CODE is 'exited'."""
    return _STATUS.get(str(code), '')


# Canonical D-Bus error names are stable even when the description is localized.
_DBUS = re.compile(r'\borg\.freedesktop\.DBus\.Error\.([A-Za-z0-9_.]+)')
_BUS_KEY = {
    'AccessDenied': 'permission',
    'AuthFailed': 'permission',
    'InteractiveAuthorizationRequired': 'permission',
    'NoMemory': 'memory',
    'NoReply': 'timeout',
    'Timeout': 'timeout',
    'TimedOut': 'timeout',
    'LimitsExceeded': 'resources',
    'NameHasNoOwner': 'bus-service',
    'ServiceUnknown': 'bus-service',
    'UnknownMethod': 'bus-api',
    'UnknownInterface': 'bus-api',
    'UnknownProperty': 'bus-api',
    'UnknownObject': 'bus-api',
    'Disconnected': 'bus',
    'BadAddress': 'bus',
    'NoServer': 'bus',
    'AddressInUse': 'busy',
    'FileNotFound': 'missing',
    'Spawn.ExecFailed': 'missing',
    'Spawn.PermissionsInvalid': 'permission',
    'Spawn.NoMemory': 'memory',
    'Spawn.FileInvalid': 'bus-service',
    'Spawn.ForkFailed': 'resources',
    'Spawn.ServiceNotFound': 'bus-service',
    'Spawn.ServiceNotValid': 'bus-service',
    'Spawn.ConfigInvalid': 'bus-service',
}
_PORTAL = re.compile(r'\borg\.freedesktop\.(?:impl\.)?portal\.[\w.]+|/org/freedesktop/portal/desktop\b|\bxdg-desktop-portal\b')
_AUDIO = re.compile(r'\b(?:pipewire(?:-\d+)?|wireplumber|pulseaudio|pw-cli|pw_context_connect|pa_context_connect|pa_context_errno)\b', re.I)
_CONNECT = re.compile(
    r'\b(?:connection refused|connection terminated|connection reset by peer|'
    r'(?:could not|cannot|failed to|unable to) connect|connect(?:ion)? failed|'
    r'connect to [^\n]{1,256} failed|host is down|соединение отклонено|не удалось подключиться)\b',
    re.I,
)
_DENIED = re.compile(r'\b(?:permission denied|access denied|operation not permitted|отказано в доступе)\b', re.I)
_PORTAL_FAILURE = re.compile(r'\b(?:no such interface|no implementation found|no such method|was not provided|no skeleton to export)\b', re.I)
_X_AUTH = re.compile(r'\b(?:invalid MIT-MAGIC-COOKIE-1 key|authorization required, but no authorization protocol specified)\b', re.I)
_EXEC_FORMAT = re.compile(r'\bexec format error\b', re.I)
_BAD_INTERPRETER = re.compile(r'\b(?:bad interpreter|missing interpreter|required file not found: interpreter)\b', re.I)


def classify(text: str) -> str:
    """Return one stable issue key without storing names, paths or log text."""
    if not isinstance(text, str):
        return ''
    for line in text[:16384].splitlines():
        if not line:
            continue
        # Keep matches on the same line, even for multiline journal entries.
        bus = _DBUS.search(line)
        key = _BUS_KEY.get(bus[1].rstrip('.'), '') if bus else ''
        portal = _PORTAL.search(line)
        audio = _AUDIO.search(line)
        if key == 'permission' or 'org.freedesktop.portal.Error.NotAllowed' in line:
            return 'permission'
        if (audio or portal or key == 'missing') and _DENIED.search(line):
            return 'permission'
        if portal and (key in ('bus-service', 'bus-api', 'timeout') or
                       _PORTAL_FAILURE.search(line) or _CONNECT.search(line)):
            return 'portal'
        if audio and _CONNECT.search(line):
            return 'audio'
        if _X_AUTH.search(line):
            return 'xwayland'
        if _BAD_INTERPRETER.search(line):
            return 'interpreter'
        if _EXEC_FORMAT.search(line):
            return 'invalid'
        if key:
            return key
    return ''
