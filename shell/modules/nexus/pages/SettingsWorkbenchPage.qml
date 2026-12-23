pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
PageBase {
 id:root;title:Tr.tr("Settings workbench");pageIcon:"tune"
 readonly property alias importCard:importer
 property var rows:[]
 property int limit:40
 readonly property var filteredRows: root.rows.filter(r=>(!root.changedOnly||r.overridden)&&(!root.section||r.path.startsWith(root.section+"."))&&(!root.query.trim()||r.path.toLowerCase().includes(root.query.trim().toLowerCase())))
 property string query:""
 property bool changedOnly:true
 property string section:""
 property bool choosingPreset: false
 readonly property var presets: [
  {name:Tr.tr("Everyday"), icon:"desktop_windows", detail:Tr.tr("Fixed panel, motion and opaque surfaces"), fixed:true, motion:true, glass:false},
  {name:Tr.tr("More space"), icon:"fullscreen", detail:Tr.tr("Auto-hide the panel and enable transparency"), fixed:false, motion:true, glass:true},
  {name:Tr.tr("Less motion"), icon:"visibility", detail:Tr.tr("Fixed panel, reduced motion and opaque surfaces"), fixed:true, motion:false, glass:false}
 ]
 readonly property int activePreset: presets.findIndex(p=>p.fixed===GlobalConfig.bar.persistent
    && p.motion===!GlobalConfig.appearance.reducedMotion && p.glass===GlobalConfig.appearance.transparency.enabled)
 function applyPreset(index:int):void {
  const preset=presets[index];
  if (!preset) return;
  GlobalConfig.flushHistory();
  GlobalConfig.bar.persistent=preset.fixed;
  GlobalConfig.appearance.reducedMotion=!preset.motion;
  GlobalConfig.appearance.transparency.enabled=preset.glass;
  GlobalConfig.flushHistory();
  choosingPreset=false;
  failure="";
 }
 property var resetPreview: null
 property string failure: ""
 function refresh():void { rows=GlobalConfig.settingsRows(); }
 function same(a:var,b:var):bool {
  return !!a && !!b && a.overridden===b.overridden && JSON.stringify(a.value)===JSON.stringify(b.value);
 }
 function changedElsewhere():void {
  failure=Tr.tr("The setting changed elsewhere. Review the current value.");
  refresh();
 }
 function change(before:var, value:var, reset:bool):void {
  if (!same(before,GlobalConfig.settingsRows().find(r=>r.path===before.path))) {
   changedElsewhere();
   return;
  }
  failure="";
  const ok=reset ? GlobalConfig.resetSetting(before.path) : GlobalConfig.editSetting(before.path,value);
  if (!ok) { failure=Tr.tr("Could not apply this setting"); return; }
  GlobalConfig.flushHistory();
  refresh();
 }
 function revert():void {
  if (GlobalConfig.undoSettings()) failure="";
  refresh();
 }
 function previewReset(path:string):void {
  const entries=GlobalConfig.settingsRows().filter(r=>r.overridden && (r.path===path || r.path.startsWith(path+".")));
  resetPreview={path,entries};
 }
 function confirmReset():void {
  const request=resetPreview;
  resetPreview=null;
  if (!request || !request.entries.length) return;
  const current=GlobalConfig.settingsRows().filter(r=>r.overridden && (r.path===request.path || r.path.startsWith(request.path+".")));
  if (current.length!==request.entries.length || current.some((r,i)=>r.path!==request.entries[i].path || !same(r,request.entries[i]))) {
   changedElsewhere();
   return;
  }
  if (current.length===1 && current[0].path===request.path) change(current[0],null,true);
  else {

   failure=GlobalConfig.resetSetting(request.path) ? "" : Tr.tr("Could not apply this setting");
   Qt.callLater(refresh);
  }
 }
 Component.onCompleted:{ GlobalConfig.beginHistory();refresh(); }
 readonly property Connections commits: Connections {
  target: GlobalConfig
  function onSettingsCommitted():void { Qt.callLater(root.refresh); }
 }
 SettingsColumn {
  width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
  FeatureError { error:root.failure }
  HyprImportCard { id:importer }
  SettingsCard {
   title:Tr.tr("Quick profiles")
   icon:"bookmark"
   RowButton {
    text:Tr.tr("Settings presets")
    icon:"tune"
    subtext:root.presets[root.activePreset]?.name ?? Tr.tr("Custom")
    onClicked:root.choosingPreset=true
   }
   RowButton {
    visible:GlobalConfig.undoDepth>0
    text:Tr.tr("Restore previous settings")
    subtext:Tr.tr("Undo steps available: %1").arg(GlobalConfig.undoDepth)
    icon:"undo"
    onClicked:root.revert()
   }
  }
  SettingsSheet {
   title:Tr.tr("Settings presets")
   requested:root.choosingPreset
   onDismissed:root.choosingPreset=false
   Repeater {
    model:root.presets
    RowButton {
     required property var modelData
     required property int index
     text:modelData.name
     subtext:modelData.detail
     icon:index===root.activePreset ? "check" : modelData.icon
     onClicked:root.applyPreset(index)
    }
   }
  }
  SettingsSheet {
   title:Tr.tr("Reset to default")
   requested:!!root.resetPreview
   onDismissed:root.resetPreview=null
   SettingsCard {
    title:root.resetPreview?.path ?? ""
    icon:"restart_alt"
    description:Tr.tr("These overrides will be removed. Other settings will be kept.")
    Repeater {
     model:root.resetPreview?.entries ?? []
     InfoRow {required property var modelData;label:modelData.path;value:JSON.stringify(modelData.default??null)}
    }
   }
   footer: ActionGrid {
    anchors.fill: parent
    RowButton {text:Tr.tr("Confirm");icon:"check";disabled:!root.resetPreview?.entries.length;onClicked:root.confirmReset()}
    RowButton {text:Tr.tr("Cancel");icon:"close";onClicked:root.resetPreview=null}
   }
  }
  SettingsCard {
   title:Tr.tr("Every setting has a way back");description:Tr.tr("Inspect effective values, defaults and explicit overrides. Reset a single setting or its entire section using the same native schema as the shell.");icon:"settings_backup_restore"
   TextFieldRow {label:Tr.tr("Find a setting");value:root.query;onValueEdited:value=>root.query=value}
   ToggleRow {text:Tr.tr("Show changed settings only");checked:root.changedOnly;onToggled:root.changedOnly=checked}
   GenericSettingRow {spec:({label:"Section",type:"choice",choices:["",...new Set(root.rows.map(r=>r.path.split('.')[0]))]});value:root.section;onEdited:value=>root.section=value}
   RowButton {text:Tr.tr("Refresh values");icon:"refresh";onClicked:root.refresh()}
   RowButton {visible:!!root.section;text:Tr.tr("Reset this section");icon:"restart_alt";onClicked:root.previewReset(root.section)}
  }
  SettingsGuide {
   visible: root.filteredRows.length === 0
   icon: "search_off"
   title: Tr.tr("Find a setting")
   description: Tr.tr("Nothing matches this filter.")
  }
  Repeater {
   model: root.filteredRows.slice(0, root.limit)
   SettingsCard {
    id:entry;required property var modelData
    title:modelData.path;icon:modelData.overridden?"edit":"settings";badge:modelData.overridden?Tr.tr("Changed"):""
    InfoRow {label:Tr.tr("Current value");value:JSON.stringify(entry.modelData.value)}
    InfoRow {label:Tr.tr("Default value");value:JSON.stringify(entry.modelData.default??null)}
    GenericSettingRow {visible:["bool","int","double","float","QString","string"].includes(entry.modelData.type);spec:({label:"Value",type:entry.modelData.type==="bool"?"bool":["int","double","float"].includes(entry.modelData.type)?"number":"string",value:entry.modelData.value});onEdited:value=>{const num=["int","double","float"].includes(entry.modelData.type)?Number(value):value;root.change(entry.modelData,num,false);}}
    RowButton {text:Tr.tr("Reset to default");icon:"restart_alt";disabled:!entry.modelData.overridden;onClicked:root.previewReset(entry.modelData.path)}
   }
  }
  RowButton {
   visible: root.filteredRows.length > root.limit
   text: Tr.tr("Show more settings") + "  ·  " + root.limit + " / " + root.filteredRows.length
   icon: "expand_more"
   onClicked: root.limit += 40
  }
 }
}
