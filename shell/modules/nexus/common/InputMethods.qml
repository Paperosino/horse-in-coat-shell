pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
SettingsForm {
 id:root
 objectName:"desktopInputMethods"
 title:Tr.tr("Input methods");icon:"language";expanded:false
 property var snapshot:({})
 property string group:""
 property string filter:""
 property DesktopBackend backend:DesktopBackend{}
 function refresh():void {backend.call("input.status",group?{group}: {},value=>{if(!value.error){root.snapshot=value;root.group=value.group??"";}});}
 function act(op,args):void {backend.call(op,args,()=>root.refresh());}
 onExpandedChanged:if(expanded)refresh()
 RowButton {visible:!root.snapshot.running;text:Tr.tr("Enable input method service");icon:"play_arrow";onClicked:root.act("input.enable",{})}
 ToggleRow {text:Tr.tr("Start input methods after login");checked:root.snapshot.startAtLogin??false;onToggled:root.act("input.preferences",{startAtLogin:checked})}
 InfoRow {label:Tr.tr("Active input group");value:root.snapshot.currentGroup??Tr.tr("Not running")}
 Repeater {model:root.snapshot.groups??[];RowButton {required property string modelData;text:modelData;icon:root.group===modelData?"check_circle":"language";onClicked:{root.group=modelData;root.refresh();}}}
 TextFieldRow {id:newGroup;label:Tr.tr("New language group");onValueEdited:value=>newGroup.value=value}
 RowButton {text:Tr.tr("Create language group");icon:"add";disabled:!newGroup.value||root.backend.busy;onClicked:root.act("input.group-create",{group:newGroup.value})}
 RowButton {visible:!!root.group;text:Tr.tr("Use this group");icon:"check";onClicked:root.act("input.group-activate",{group:root.group})}
 RowButton {visible:!!root.group;text:Tr.tr("Remove this group");icon:"delete";disabled:(root.snapshot.groups??[]).length<2;onClicked:root.act("input.group-remove",{group:root.group})}
 TextFieldRow {label:Tr.tr("Default keyboard layout");value:root.snapshot.layout??"";onEditingFinished:value=>root.act("input.group-save",{group:root.group,layout:value,entries:root.snapshot.entries})}
 Repeater {
  model:root.snapshot.entries??[]
  ColumnLayout {
   spacing: Tokens.spacing.small
   id: inputRow; required property var modelData
   required property int index
   Layout.fillWidth:true
   RowLayout { spacing: Tokens.spacing.small;Layout.fillWidth:true
    RowButton {Layout.fillWidth:true;text:inputRow.modelData.id;icon:"keyboard";onClicked:root.act("input.method-select",{id:inputRow.modelData.id})}
    IconButton {icon:"arrow_upward";enabled:inputRow.index>0;onClicked:{const entries=root.snapshot.entries.slice();[entries[inputRow.index-1],entries[inputRow.index]]=[entries[inputRow.index],entries[inputRow.index-1]];root.act("input.group-save",{group:root.group,layout:root.snapshot.layout,entries});}}
    IconButton {icon:"arrow_downward";enabled:inputRow.index<root.snapshot.entries.length-1;onClicked:{const entries=root.snapshot.entries.slice();[entries[inputRow.index+1],entries[inputRow.index]]=[entries[inputRow.index],entries[inputRow.index+1]];root.act("input.group-save",{group:root.group,layout:root.snapshot.layout,entries});}}
   }
   TextFieldRow {label:Tr.tr("Layout override");value:inputRow.modelData.layout;onEditingFinished:value=>{const entries=root.snapshot.entries.slice();entries[inputRow.index]=Object.assign({},inputRow.modelData,{layout:value});root.act("input.group-save",{group:root.group,layout:root.snapshot.layout,entries});}}
  }
 }
 TextFieldRow {label:Tr.tr("Find an installed input method");value:root.filter;onValueEdited:value=>root.filter=value}
 Repeater {
  model:(root.snapshot.methods??[]).filter(method=>!root.filter||`${method.name} ${method.nativeName} ${method.language}`.toLowerCase().includes(root.filter.toLowerCase())).slice(0,60)
  ToggleRow {required property var modelData;text:modelData.nativeName||modelData.name;subtext:modelData.language;checked:(root.snapshot.entries??[]).some(entry=>entry.id===modelData.id);onToggled:{let entries=(root.snapshot.entries??[]).filter(entry=>entry.id!==modelData.id);if(checked)entries.push({id:modelData.id,layout:""});root.act("input.group-save",{group:root.group,layout:root.snapshot.layout,entries});}}
 }
 RowButton {text:Tr.tr("Advanced input method configuration");icon:"tune";onClicked:root.backend.call("input.configure",{})}
 RowButton {text:Tr.tr("Show on-screen keyboard");icon:"keyboard";onClicked:root.backend.call("input.osk",{visible:true})}
 RowButton {text:Tr.tr("Hide on-screen keyboard");icon:"keyboard_hide";onClicked:root.backend.call("input.osk",{visible:false})}
 FeatureError {error:root.backend.error}
}
