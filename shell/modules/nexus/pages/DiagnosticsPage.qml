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
 id:root;title:Tr.tr("Desktop health");pageIcon:"monitor_heart"
 property var report:({checks:[]})
 property string scenario:"all"
 property DesktopBackend backend:DesktopBackend{}
 property FeatureBackend legacy:FeatureBackend {helper:"desktop_diagnostics.py"}
 property var units:[]
 property FeatureBackend plain:FeatureBackend {executable:"hics"}
 property string plainResult:""
 readonly property FileDialog exporter:FileDialog {fileMode:FileDialog.SaveFile;defaultSuffix:"json";nameFilters:["hics report (*.json)"];onAccepted:root.backend.call("diagnostics.export",{path:Paths.toLocalFile(selectedFile)})}
 function check():void {backend.call("diagnostics.check",{},value=>{if(!value.error)root.report=value;});}
 function repair(id:string):void {backend.call("diagnostics.repair",{id},()=>root.check());}
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  LaunchHistory {}
  SettingsCard {
   title:Tr.tr("What is not working?");icon:"healing"
   description:Tr.tr("Choose a problem, run checks and follow concrete steps. The report includes only named checks and numeric states; passwords, tokens, connection names and raw logs are excluded.")
   ActionGrid {
       Repeater {model:[{id:"sound",label:"No sound or microphone"},{id:"network",label:"No internet"},{id:"sharing",label:"Screen sharing does not work"},{id:"all",label:"Check everything"}];RowButton {required property var modelData;Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr(modelData.label);disabled:root.backend.busy;icon:root.scenario===modelData.id?"check_circle":"troubleshoot";onClicked:{root.scenario=modelData.id;root.check();}}}
   }
   ActionGrid {
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Run checks");icon:"refresh";disabled:root.backend.busy;onClicked:root.check()}
       RowButton {Layout.fillHeight:true;Layout.preferredWidth:1;text:Tr.tr("Save diagnostic report");icon:"file_save";disabled:root.backend.busy||!(root.report.checks??[]).length;onClicked:root.exporter.open()}
   }
   FeatureError {error:root.backend.error}
  }
  Repeater {
   model:(root.report.checks??[]).filter(check=>root.scenario==="all"||root.scenario==="sound"&&["output","microphone"].includes(check.id)||root.scenario==="network"&&["network","internet"].includes(check.id)||root.scenario==="sharing"&&check.id.startsWith("portal")).sort((a,b)=>Number(a.ok)-Number(b.ok))
   SettingsCard {id: checkCard; required property var modelData;collapsible:true;expanded:!modelData.ok;title:Tr.tr(modelData.name);icon:modelData.ok?"task_alt":"error";badge:modelData.ok?Tr.tr("Ready"):Tr.tr("Needs attention");InfoRow {label:Tr.tr("Next step");value:Tr.tr(checkCard.modelData.action)}}
  }
  SettingsCard {
   title:Tr.tr("Try a repair");icon:"build"
   RowButton {visible:root.scenario==="all"||root.scenario==="sound";text:Tr.tr("Unmute audio output");icon:"volume_up";disabled:root.backend.busy;onClicked:root.repair("audio-output")}
   ConfirmRow {visible:root.scenario==="all"||root.scenario==="sound";confirmText:Tr.tr("Confirm audio service restart");text:Tr.tr("Restart audio services");subtext:Tr.tr("Active audio and microphone streams will be interrupted");icon:"restart_alt";disabled:root.backend.busy;onConfirmed:{root.repair("audio-service");}}
   RowButton {visible:root.scenario==="all"||root.scenario==="network";text:Tr.tr("Recheck internet connectivity");icon:"wifi_find";disabled:root.backend.busy;onClicked:root.repair("internet-check")}
   ConfirmRow {visible:root.scenario==="all"||root.scenario==="sharing";confirmText:Tr.tr("Confirm sharing portal restart");text:Tr.tr("Restart sharing portals");subtext:Tr.tr("Active screen sharing will stop");icon:"restart_alt";disabled:root.backend.busy;onConfirmed:{root.repair("screen-sharing");}}
   RowButton {text:Tr.tr("Open relevant settings");icon:"settings";onClicked:root.nState.openPage(root.scenario==="network"?"network":root.scenario==="sharing"?"sharing":"audio")}
  }
  SettingsForm {
   title:Tr.tr("Advanced service recovery");icon:"settings_suggest";expanded:false
   RowButton {text:Tr.tr("Inspect desktop services");icon:"refresh";onClicked:root.legacy.call(["status"],null,value=>root.units=value.units??[])}
   Repeater {model:root.units;RowButton {required property var modelData;text:modelData.id;subtext:(modelData.ActiveState??"unknown")+" · "+(modelData.SubState??"");icon:"restart_alt";disabled:root.legacy.busy;onClicked:root.legacy.call(["restart"],{unit:modelData.id,logs:false},value=>root.units=value.units??[])}}
   FeatureError {error:root.legacy.error}
  }
  SettingsCard {
      collapsible: true
      expanded: false
   title:Tr.tr("Fallback shortcuts")
   icon:"keyboard"
   description:Tr.tr("Super+Ctrl+Alt+P switches to plain Hyprland shortcuts and back. Super+Enter opens a terminal. Super+Space starts Fuzzel.")
   RowButton {
    icon:"swap_horiz"
    text:Tr.tr("Switch shortcut mode")
    subtext:root.plainResult
    disabled:root.plain.busy
    onClicked:root.plain.call(["plain","toggle"],null,result=>{
     root.plainResult=result.error ? "" : result.enabled ? Tr.tr("Fallback shortcuts are active") : Tr.tr("Normal shortcuts are active");
    })
   }
   FeatureError {error:root.plain.error}
  }
 }
}
