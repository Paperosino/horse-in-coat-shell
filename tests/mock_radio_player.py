"""A private MPRIS player that resumes once after the radio pauses it."""
import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
props="org.freedesktop.DBus.Properties"
player="org.mpris.MediaPlayer2.Player"
class Player(dbus.service.Object):
    state="Playing"
    count=0

    @dbus.service.method(props,in_signature="s",out_signature="a{sv}")
    def GetAll(self,interface):
        if interface==player:
            return dict(CanControl=True,CanPause=True,CanPlay=True,PlaybackStatus=self.state,
                        Metadata=dbus.Dictionary({"xesam:title":"Fixture"},signature="sv"))
        return {"Identity":"Fixture","DesktopEntry":"fixture"}

    @dbus.service.method(props,in_signature="ss",out_signature="v")
    def Get(self,interface,key):
        if key=="Position":return dbus.Int64(0)
        return self.GetAll(interface)[key]

    @dbus.service.signal(props,signature="sa{sv}as")
    def PropertiesChanged(self,interface,changed,invalidated):
        pass

    def change(self,state):
        self.state=state
        self.PropertiesChanged(player,{"PlaybackStatus":state},[])
        return False

    @dbus.service.method(player)
    def Pause(self):
        self.count+=1
        self.change("Paused")
        if self.count==1:
            GLib.timeout_add(2800,self.change,"Playing")

name=dbus.service.BusName("org.mpris.MediaPlayer2.fixture",bus=dbus.SessionBus())
fixture=Player(name,"/org/mpris/MediaPlayer2")
print("ready",flush=True)
GLib.MainLoop().run()
