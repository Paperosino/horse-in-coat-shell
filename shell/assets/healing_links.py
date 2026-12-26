"""One-shot recovery. Connection identifiers never leave memory or enter history."""
from collections import Counter
import re
import subprocess
import time
import dbus
import gi

gi.require_version('NM','1.0')
from gi.repository import NM

RESOLVED='org.freedesktop.resolve1'
BLUEZ='org.bluez'
DEVICE=BLUEZ+'.Device1'
ADAPTER=BLUEZ+'.Adapter1'


def fresh(context):
    return 0 <= time.time()-context.get('resumed',0)/1000 <= 90


def network(context):
    target=context.get('network') or {}
    uuid=target.get('uuid','')
    iface=target.get('iface','')
    if not fresh(context) or not re.fullmatch('[a-fA-F0-9-]{36}',uuid) or not re.fullmatch(r'[\w.-]{1,15}',iface):
        return None
    client=NM.Client.new(None)
    if not client.networking_get_enabled():
        return None
    if any(c.get_connection_type() not in ('loopback','bridge') or c.get_default() or c.get_default6()
           for c in client.get_active_connections()):
        return None
    device=client.get_device_by_iface(iface)
    if not device or not device.get_managed() or not device.get_autoconnect():
        return None
    if device.get_state()!=NM.DeviceState.DISCONNECTED or device.get_state_reason() not in (
            NM.DeviceStateReason.NONE,NM.DeviceStateReason.SLEEPING,NM.DeviceStateReason.IP_CONFIG_EXPIRED,
            NM.DeviceStateReason.SUPPLICANT_DISCONNECT,NM.DeviceStateReason.SUPPLICANT_TIMEOUT,
            NM.DeviceStateReason.IP_CONFIG_UNAVAILABLE):
        return None
    profile=next((c for c in device.get_available_connections() if c.get_uuid()==uuid),None)
    if not profile:
        return None
    setting=profile.get_setting_connection()
    if not setting.get_autoconnect() or setting.get_num_secondaries():
        return None
    if profile.get_connection_type()=='802-11-wireless':
        if not client.wireless_get_enabled() or not client.wireless_hardware_get_enabled():
            return None
    elif profile.get_connection_type()!='802-3-ethernet' or not device.get_carrier():
        return None
    return uuid,iface


def bluez_objects(bus):
    root=bus.get_object(BLUEZ,'/',introspect=False)
    return dbus.Interface(root,'org.freedesktop.DBus.ObjectManager').GetManagedObjects(timeout=4)


def bluetooth(context):
    addresses=context.get('bluetooth') or []
    if not fresh(context) or not addresses:
        return []
    objects=bluez_objects(dbus.SystemBus())
    # The sleep snapshot contains addresses only. Never guess which adapter
    # owned a device that BlueZ exposes through more than one controller.
    occurrences=Counter(i[DEVICE].get('Address') for i in objects.values() if DEVICE in i)
    ready=[]
    for path,interfaces in objects.items():
        dev=interfaces.get(DEVICE,{})
        adapter=objects.get(dev.get('Adapter'),{}).get(ADAPTER,{})
        if (dev.get('Address') in addresses and occurrences[dev['Address']]==1
                and dev.get('Paired') and dev.get('Trusted')
                and dev.get('Bonded',True) and not dev.get('Blocked') and not dev.get('Connected')
                and adapter.get('Powered') and not adapter.get('Discovering')):
            ready.append((str(path),str(dev['Address'])))
    return ready[:4]


def resolver():
    bus=dbus.SystemBus()
    if not bus.name_has_owner(RESOLVED):
        return None
    return bus.get_object(RESOLVED,'/org/freedesktop/resolve1',introspect=False)


def has_cache(manager):
    stats=dbus.Interface(manager,'org.freedesktop.DBus.Properties').Get(RESOLVED+'.Manager','CacheStatistics',timeout=3)
    return int(stats[0])>0


def dns():
    manager=resolver()
    return None if manager is None else has_cache(manager)


def plan(rule,context):
    if rule=='network':
        return network(context)
    if rule=='bluetooth':
        return bluetooth(context)
    return dns()


def profile_active(uuid,iface):
    client=NM.Client.new(None)
    device=client.get_device_by_iface(iface)
    active=device and device.get_active_connection()
    return bool(active and active.get_uuid()==uuid and device.get_state()==NM.DeviceState.ACTIVATED)


def apply(rule,context,expected):
    if rule=='network':
        uuid,iface=expected
        if network(context)!=expected:
            return 'ok' if fresh(context) and profile_active(uuid,iface) else 'changed'
        try:
            subprocess.run(['nmcli','--wait','12','connection','up','uuid',uuid,'ifname',iface],
                           timeout=15,check=True,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        except (subprocess.CalledProcessError,subprocess.TimeoutExpired):
            # NetworkManager can complete its own activation while nmcli waits.
            if profile_active(uuid,iface):
                return 'ok'
            raise
        if not profile_active(uuid,iface):
            raise RuntimeError('Network activation not confirmed')
    elif rule=='bluetooth':
        bus=dbus.SystemBus()
        count=0
        attempted=False
        for path,address in expected:
            if (path,address) not in bluetooth(context):
                # BlueZ may finish connecting while we are checking other devices.
                current=bluez_objects(bus).get(path,{}).get(DEVICE,{})
                if current.get('Address')==address and current.get('Connected'):
                    count+=1
                continue
            attempted=True
            try:
                proxy=bus.get_object(BLUEZ,path,introspect=False)
                dbus.Interface(proxy,DEVICE).Connect(timeout=8)
            except dbus.DBusException:
                # A concurrent BlueZ reconnect may have won the race.
                pass
            current=bluez_objects(bus).get(path,{}).get(DEVICE,{})
            if current.get('Address')==address and current.get('Connected'):
                count+=1
        if not attempted:
            return 'ok' if count==len(expected) else 'changed'
        if not count:
            raise RuntimeError('Bluetooth reconnection not confirmed')
        if count<len(expected):
            return 'partial'
    else:
        manager=resolver()
        if manager is None:
            return 'noResolver'
        if not has_cache(manager):
            return 'empty'
        # Applications can immediately repopulate the cache. Only claim the
        # acknowledged flush, never a successful lookup for an unknown host.
        dbus.Interface(manager,RESOLVED+'.Manager').FlushCaches(timeout=4)
    return 'fixed'
