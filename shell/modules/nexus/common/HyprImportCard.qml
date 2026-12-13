pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Hyprstack.I18n
import qs.components
import qs.utils

SettingsCard {
    id: root
    objectName: "hyprImport"
    title: Tr.tr("Import Hyprland settings")
    icon: "file_download"
    description: Tr.tr("Preview a .conf file. Commands and included files are skipped.")
    property var plan: null
    property var selected: []
    property var args: []
    property string message: ""
    property int generation: 0
    readonly property FeatureBackend backend: FeatureBackend { helper:"hypr_import.py" }
    readonly property FileDialog picker: FileDialog {
        title: root.title
        nameFilters: ["Hyprland (*.conf)", "All files (*)"]
        onAccepted: root.preview([Paths.toLocalFile(selectedFile)])
    }
    function preview(options, finalStep=false) {
        const request=++generation;
        message="";
        backend.call(options,null,result=>{
            if (request!==generation || result.error) return;
            args=options;
            selected=Object.keys(result.settings ?? {});
            plan=Object.assign({},result,{review:finalStep || result.action==="undo"});
        });
    }
    function review() {
        const options=[args[0]];
        for (const key of selected) {
            options.push("--only",key);
            if (key in plan.local) options.push("--prefer-import",key);
        }
        preview(options,true);
    }
    function apply() {
        if (!plan?.review || !plan.token || backend.busy) return;
        backend.call([...args,"--apply",plan.token],null,result=>{
            if (result.error) return;
            plan=null;
            message=Tr.tr("Saved. Sign out and back in to load the changes.");
        });
    }
    RowButton {
        text:Tr.tr("Choose a Hyprland configuration")
        icon:"folder_open"
        disabled:root.backend.busy
        onClicked:root.picker.open()
    }
    RowButton {
        text:Tr.tr("Undo last Hyprland import")
        icon:"undo"
        disabled:root.backend.busy
        onClicked:root.preview(["--undo"])
    }
    FeatureError {error:root.backend.error}
    InfoRow {visible:!!root.message;label:Tr.tr("Status");value:root.message}
    SettingsSheet {
        requested:!!root.plan
        title:root.plan?.action==="undo" ? Tr.tr("Undo last Hyprland import") : root.title
        onDismissed:{++root.generation;root.plan=null;}
        FeatureError {error:root.backend.error}
        SettingsCard {
            title:root.plan?.review ? Tr.tr("Review changes") : Tr.tr("Select settings")
            description:root.plan?.action==="undo" ? Tr.tr("Restore local.lua from the last backup?") :
                root.plan?.review ? Tr.tr("A backup of local.lua will replace the previous import backup.") :
                Tr.tr("Conflicting values are off by default. Enable one to override the local value.")
            Repeater {
                model:Object.keys(root.plan?.settings ?? {})
                ToggleRow {
                    required property string modelData
                    text:modelData+" = "+String(root.plan.settings[modelData])
                    checked:root.selected.includes(modelData)
                    enabled:!root.plan.review && !root.backend.busy
                    subtext:root.plan.overrides?.includes(modelData) ? Tr.tr("Overrides a local setting") : ""
                    onToggled:root.selected=checked ? root.selected.concat([modelData]) : root.selected.filter(k=>k!==modelData)
                }
            }
            Repeater {
                model:root.plan?.review ? [] : Object.keys(root.plan?.local ?? {})
                ToggleRow {
                    required property string modelData
                    text:modelData+" = "+String(root.plan.local[modelData])
                    subtext:Tr.tr("Overrides a local setting")
                    enabled:!root.backend.busy
                    checked:root.selected.includes(modelData)
                    onToggled:root.selected=checked ? root.selected.concat([modelData]) : root.selected.filter(k=>k!==modelData)
                }
            }
            InfoRow {visible:!!root.plan?.ambiguous?.length;label:Tr.tr("Conflicting declarations skipped");value:(root.plan?.ambiguous ?? []).join(", ")}
            InfoRow {visible:!!root.plan?.skippedLines?.length;label:Tr.tr("Unsupported lines");value:String(root.plan?.skippedLines?.length ?? 0)}
            InfoRow {label:Tr.tr("Backup");value:root.plan?.backup ?? ""}
        }
        RowButton {
            text:root.plan?.review ? Tr.tr("Confirm") : Tr.tr("Review changes")
            icon:"check"
            disabled:root.backend.busy || (root.plan?.review ? !root.plan.token : !root.selected.length)
            onClicked:root.plan?.review ? root.apply() : root.review()
        }
        RowButton {text:Tr.tr("Cancel");icon:"close";onClicked:{++root.generation;root.plan=null;}}
    }
}
