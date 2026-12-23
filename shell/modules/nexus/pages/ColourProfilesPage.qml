pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.utils
import qs.modules.nexus.common
PageBase {
 id:root
 title:Tr.tr("Display colour profiles");pageIcon:"palette"
 property var snapshot:({})
 property string output:""
 property string profile:""
 property DesktopBackend backend:DesktopBackend {}
 property FileDialog picker:FileDialog {title:Tr.tr("Import a display ICC profile");nameFilters:["ICC (*.icc *.icm)"];onAccepted:root.backend.call("colour.import",{path:Paths.toLocalFile(selectedFile)},value=>{if(!value.error){root.profile=value.path;root.refresh();}})}
 function refresh():void {backend.call("colour.status",{},value=>{if(!value.error){root.snapshot=value;if(!root.output){root.output=value.monitors?.[0]?.name??"";root.profile=value.assignments?.[root.output]??"";}}});}
 function assign():void {backend.call("colour.assign",{output:root.output,path:root.profile},value=>{if(!value.error)root.refresh();});}
 Component.onCompleted:refresh()
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  SettingsHero {
   objectName: "profileMonitor"
   visible: !root.compactHeader && !!root.output
   heading: root.output
   hint: root.profile ? String(root.profile).split("/").pop() : Tr.tr("Choose a colour profile")
   illustration: Item {
    Rectangle {
     anchors.centerIn: parent
     width: Math.min(parent.width, 136 * Tokens.scale)
     height: parent.height * 0.9
     color: Colours.palette.m3surface
     radius: Tokens.rounding.medium
     Row {
      anchors.centerIn: parent
      Repeater {
       model: ["#ececec","#dacf49","#4dc6d4","#4fb974","#b964b7","#d25260","#526ac7"]
       Rectangle {
        required property string modelData
        width: 16 * Tokens.scale
        height: 54 * Tokens.scale
        color: modelData
       }
      }
     }
    }
   }
  }
  SettingsCard {
   title:Tr.tr("Colour accuracy for your display");icon:"palette"
   description:Tr.tr("Use a display-specific RGB ICC profile from your manufacturer or calibration tool. Hyprland applies it to the selected output; an ICC profile overrides its colour preset and is incompatible with HDR gaming.")
   RowButton {text:Tr.tr("Refresh monitors and profiles");icon:"refresh";disabled:root.backend.busy;onClicked:root.refresh()}
   GenericSettingRow {spec:({label:"Monitor",type:"choice",choices:(root.snapshot.monitors??[]).map(m=>({value:m.name,label:m.description||m.name})),value:root.output});onEdited:value=>{root.output=value;root.profile=root.snapshot.assignments?.[value]??"";}}
   GenericSettingRow {spec:({label:"ICC profile",type:"choice",choices:[{value:"",label:"No ICC override"},...(root.snapshot.profiles??[]).map(p=>({value:p.path,label:p.name}))],value:root.profile});onEdited:value=>{root.profile=value;}}
   InfoRow {label:Tr.tr("Current hics assignment");value:root.snapshot.assignments?.[root.output]||Tr.tr("No ICC override")}
   RowButton {text:Tr.tr("Import a display ICC profile");icon:"file_open";disabled:root.backend.busy;onClicked:root.picker.open()}
   ConfirmRow {text:Tr.tr("Apply to this monitor");confirmText:Tr.tr("Confirm colour profile change");detail:[root.output,root.profile].filter(Boolean).join(" · ");icon:"check";disabled:root.backend.busy||!root.output;onConfirmed:root.assign()}
   ConfirmRow {text:Tr.tr("Remove the ICC override");confirmText:Tr.tr("Confirm colour profile change");detail:root.output;icon:"restart_alt";disabled:root.backend.busy||!root.output;onConfirmed:{root.profile="";root.assign();}}
  }
  SettingsCard {
   title:"colord";icon:"colorize";collapsible:true;expanded:false
   description:Tr.tr("Installed display profiles are read from colord. Imported files are copied to your user ICC directory; printer and scanner profiles are excluded.")
   InfoRow {label:Tr.tr("System colour service");value:root.snapshot.colord?Tr.tr("Available"):Tr.tr("Unavailable; user profiles still work")}
  }
  FeatureError {error:root.backend.error}
 }
}
