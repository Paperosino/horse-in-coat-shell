"""Simulate NM and BlueZ properties without changing any live connections."""
from pathlib import Path
import sys
import time
import unittest
from unittest.mock import Mock,patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'shell/assets'))
import healing_links as links
from healing_links import NM


class LinkRecovery(unittest.TestCase):
    def setUp(self):
        self.uuid='12345678-1234-1234-1234-123456789abc'
        self.context=dict(resumed=time.time()*1000,network=dict(uuid=self.uuid,iface='wlan0'),bluetooth=['00:11:22:33:44:55'])
        self.profile=Mock()
        self.profile.get_connection_type.return_value='802-11-wireless'
        self.profile.get_uuid.return_value=self.uuid
        self.setting=self.profile.get_setting_connection.return_value
        self.setting.get_num_secondaries.return_value=0
        self.client=Mock()
        self.client.get_active_connections.return_value=[]
        self.device=self.client.get_device_by_iface.return_value
        self.device.get_state.return_value=NM.DeviceState.DISCONNECTED
        self.device.get_state_reason.return_value=NM.DeviceStateReason.SLEEPING
        self.device.get_available_connections.return_value=[self.profile]
        nm=patch.object(NM.Client,'new',return_value=self.client)
        nm.start()
        self.addCleanup(nm.stop)

    def test_exact_saved_profile(self):
        self.assertEqual(links.network(self.context),(self.uuid,'wlan0'))
        self.context['network']['uuid']='0'*36
        self.assertIsNone(links.network(self.context))

    def test_respect_radio_disconnect_and_vpn(self):
        for method,value in ((self.device.get_state_reason,NM.DeviceStateReason.USER_REQUESTED),
                             (self.client.wireless_get_enabled,False),
                             (self.setting.get_autoconnect,False),
                             (self.setting.get_num_secondaries,1),
                             (self.profile.get_connection_type,'vpn'),
                             (self.client.get_active_connections,[Mock()])):
            old=method.return_value
            method.return_value=value
            self.assertIsNone(links.network(self.context))
            method.return_value=old

    def test_network_manager_wins_activation_race(self):
        target=links.network(self.context)
        active=self.device.get_active_connection.return_value
        active.get_uuid.return_value=self.uuid
        def finish(*args,**kwargs):
            self.device.get_state.return_value=NM.DeviceState.ACTIVATED
            raise links.subprocess.TimeoutExpired('nmcli',15)
        with patch.object(links.subprocess,'run',side_effect=finish) as command:
            self.assertEqual(links.apply('network',self.context,target),'ok')
            self.assertEqual(links.apply('network',self.context,target),'ok')
            active.get_uuid.return_value='other'
            self.assertEqual(links.apply('network',self.context,target),'changed')
            command.assert_called_once()

    def test_stale_wake_and_recheck(self):
        target=links.network(self.context)
        self.context['resumed']=0
        with patch.object(links.subprocess,'run') as command:
            self.assertEqual(links.apply('network',self.context,target),'changed')
            command.assert_not_called()

    @patch.object(links.dbus,'SystemBus')
    @patch.object(links,'bluez_objects')
    def test_trust_and_power(self,objects,bus):
        device=dict(Adapter='/radio',Address=self.context['bluetooth'][0],Paired=True,Trusted=True)
        adapter=dict(Powered=True)
        objects.return_value={'/radio':{links.ADAPTER:adapter},'/device':{links.DEVICE:device}}
        self.assertEqual(len(links.bluetooth(self.context)),1)
        other=dict(device,Adapter='/usb')
        with patch.dict(objects.return_value,{'/usb':{links.ADAPTER:adapter},'/other':{links.DEVICE:other}}):
            self.assertFalse(links.bluetooth(self.context))
            other['Connected']=True
            self.assertFalse(links.bluetooth(self.context))
        for group,key,value in ((device,'Trusted',False),(device,'Blocked',True),(device,'Connected',True),
                                (device,'Paired',False),(adapter,'Powered',False),(adapter,'Discovering',True)):
            with patch.dict(group,{key:value}):
                self.assertFalse(links.bluetooth(self.context))

    @patch.object(links,'resolver')
    @patch.object(links.dbus,'Interface')
    def test_resolved_flush_only_with_cache(self,interface,resolver):
        proxy=interface.return_value
        proxy.Get.return_value=(0,5,7)
        self.assertFalse(links.dns())
        self.assertEqual(links.apply('dns',{},True),'empty')
        with patch.object(links,'resolver',return_value=None):
            self.assertIsNone(links.dns())
            self.assertEqual(links.apply('dns',{},True),'noResolver')
        proxy.FlushCaches.assert_not_called()
        proxy.Get.return_value=(3,5,7)
        self.assertEqual(links.apply('dns',{},True),'fixed')
        proxy.FlushCaches.assert_called_once_with(timeout=4)

    def test_verify_activation_and_reject_wrong_profile(self):
        self.device.get_state_reason.return_value=NM.DeviceStateReason.SUPPLICANT_DISCONNECT
        target=links.network(self.context)
        self.assertEqual(target,(self.uuid,'wlan0'))
        def activate(*args,**kwargs):
            self.device.get_state.return_value=NM.DeviceState.ACTIVATED
        with patch.object(links.subprocess,'run',side_effect=activate) as command:
            with self.assertRaises(RuntimeError):
                links.apply('network',self.context,target)
            self.assertEqual(command.call_args.args[0][-3:],[self.uuid,'ifname','wlan0'])
            self.device.get_state.return_value=NM.DeviceState.DISCONNECTED
            self.device.get_active_connection.return_value.get_uuid.return_value=self.uuid
            self.assertEqual(links.apply('network',self.context,target),'fixed')

    @patch.object(links.dbus,'Interface')
    @patch.object(links.dbus,'SystemBus')
    @patch.object(links,'bluez_objects')
    def test_bluetooth_connect_rechecked(self,objects,bus,interface):
        device=dict(Adapter='/radio',Address=self.context['bluetooth'][0],Paired=True,Trusted=True)
        objects.return_value={'/radio':{links.ADAPTER:dict(Powered=True)},'/dev':{links.DEVICE:device}}
        target=links.bluetooth(self.context)
        with self.assertRaises(RuntimeError):
            links.apply('bluetooth',self.context,target)
        interface.return_value.Connect.side_effect=lambda **kwargs:device.update(Connected=True)
        self.assertEqual(links.apply('bluetooth',self.context,target),'fixed')

    @patch.object(links.dbus,'Interface')
    @patch.object(links.dbus,'SystemBus')
    @patch.object(links,'bluez_objects')
    def test_bluez_won_race(self,objects,bus,interface):
        address=self.context['bluetooth'][0]
        objects.return_value={'/dev':{links.DEVICE:dict(Address=address,Connected=True)}}
        self.assertEqual(links.apply('bluetooth',self.context,[('/dev',address)]),'ok')
        objects.return_value={}
        self.assertEqual(links.apply('bluetooth',self.context,[('/dev',address)]),'changed')
        interface.assert_not_called()
