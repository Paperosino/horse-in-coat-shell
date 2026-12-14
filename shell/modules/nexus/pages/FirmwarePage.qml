pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.nexus.common
PageBase {
 id:root
 title:Tr.tr("Device firmware");pageIcon:"system_update"
 property var snapshot:({})
 property var history:[]
 property DesktopBackend backend:DesktopBackend {}
 function refresh():void {backend.call("firmware.status",{},value=>{if(!value.error)root.snapshot=value;});}
 function releases(id):var {return (snapshot.updates?.Devices??[]).find(d=>d.DeviceId===id)?.Releases??[];}
 Component.onCompleted:refresh()
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  SettingsCard {
   title:Tr.tr("Firmware from your device vendor");icon:"verified_user"
   description:Tr.tr("fwupd verifies firmware and enforces device and power requirements. Connect AC power, keep the device connected, and save your work before updating.")
   ActionGrid {
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Check installed devices");icon:"refresh";disabled:root.backend.busy;onClicked:root.refresh()}
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Refresh firmware metadata");icon:"sync";subtext:Tr.tr("Downloads the latest metadata from configured fwupd remotes.");disabled:root.snapshot.available===false||root.backend.busy;onClicked:root.backend.call("firmware.refresh",{},value=>{if(!value.error)root.refresh();})}
   }
   InfoRow {visible:root.snapshot.available===false;label:"fwupd";value:Tr.tr("Install fwupd to manage supported device firmware.")}
  }
  Repeater {
   model: (root.snapshot.Devices ?? []).slice().sort((a,b) =>
        Number(root.releases(b.DeviceId).length > 0) - Number(root.releases(a.DeviceId).length > 0))
   SettingsCard {id:device;required property var modelData;title:modelData.Name??modelData.DeviceId;icon:"memory";badge:root.releases(modelData.DeviceId).length?Tr.tr("Update available"):""
    collapsible: true
    expanded: root.releases(modelData.DeviceId).length > 0 || !!modelData.UpdateError
        || (modelData.Flags ?? []).some(flag => flag === "needs-reboot" || flag === "needs-shutdown")
    description: Tr.tr("Installed version") + "  ·  " + (modelData.Version || "—")
    InfoRow {visible:(device.modelData.Flags??[]).some(flag=>flag==="needs-reboot"||flag==="needs-shutdown");label:Tr.tr("Complete the update");value:Tr.tr("Save your work and restart or shut down as requested by fwupd.")}
    InfoRow {visible:!!device.modelData.UpdateError;label:Tr.tr("Requirements");value:device.modelData.UpdateError??""}
    Repeater {model:root.releases(device.modelData.DeviceId)
     InfoRow {required property var modelData;label:Tr.tr("Available version");value:modelData.Version??""}
    }
    ConfirmRow {visible:root.releases(device.modelData.DeviceId).length>0;confirmText:Tr.tr("Confirm and open firmware updater");text:Tr.tr("Update this device");icon:"system_update";subtext:Tr.tr("The upstream updater opens in a terminal for power checks and any unplug/replug instructions. It asks before rebooting.");disabled:root.backend.busy;onConfirmed:{root.backend.call("firmware.update",{id:device.modelData.DeviceId,confirmed:true});}}
   }
  }
  SettingsCard {
   title:Tr.tr("Firmware update history");icon:"history";collapsible:true;expanded:false
   RowButton {text:Tr.tr("Read update history");icon:"refresh";disabled:root.backend.busy;onClicked:root.backend.call("firmware.history",{},value=>{if(!value.error)root.history=value.Devices??[];})}
   Repeater {model:root.history
    InfoRow {required property var modelData;label:modelData.Name??modelData.DeviceId;value:String(modelData.Version??"")+" · "+String(modelData.UpdateState??"")+(modelData.UpdateError?" · "+modelData.UpdateError:"")}
   }
  }
  FeatureError {error:root.snapshot.updateError??""}
  FeatureError {error:root.backend.error}
 }
}
