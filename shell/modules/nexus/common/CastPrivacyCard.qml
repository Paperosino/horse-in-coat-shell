pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls

SettingsCard {
    id:root
    objectName:"castPrivacy"
    title:Tr.tr("Screen sharing privacy")
    icon:"visibility_off"
    description:Tr.tr("Hyprland masks selected windows in captures. Check a test recording before sharing. Direct application capture may bypass these rules.")
    property bool editing:false
    property var policy:null
    property string query:""
    readonly property FeatureBackend backend:FeatureBackend {helper:"cast_privacy.py"}
    function run(args) {
        if (backend.busy) return;
        backend.call(args,null,result=>{
            if (!result.error) policy=result;
        });
    }
    Component.onCompleted:run(["status"])
    ToggleRow {
        text:Tr.tr("Mask selected applications")
        checked:root.policy?.enabled ?? false
        enabled:!!root.policy && !root.backend.busy
        onToggled:root.run([checked ? "on" : "off"])
    }
    RowButton {
        text:Tr.tr("Choose applications")
        subtext:root.policy?.shown ? Tr.tr("Temporarily visible: %1").arg(root.policy.shown) : ""
        icon:"apps"
        onClicked:{root.editing=true;root.run(["status"]);}
    }
    FeatureError {error:root.backend.error}
    SettingsSheet {
        title:root.title
        requested:root.editing
        onDismissed:root.editing=false
        SettingsCard {
            title:Tr.tr("Application classes")
            icon:"apps"
            description:Tr.tr("All windows with this class are affected. Temporary visibility ends on a second click, a rule change or a compositor reload.")
            TextFieldRow {
                label:Tr.tr("Filter or enter an exact class")
                maximumLength:160
                value:root.query
                onValueEdited:v=>root.query=v
            }
            RowButton {
                visible:!!root.query.trim()
                text:Tr.tr("Add to mask list")
                icon:"add"
                disabled:root.backend.busy
                onClicked:root.run(["app","add","--",root.query.trim()])
            }
            RowButton {text:Tr.tr("Refresh");icon:"refresh";disabled:root.backend.busy;onClicked:root.run(["status"])}
            FeatureError {error:root.backend.error}
            Repeater {
                model:root.policy?.apps ?? []
                RowLayout {
                    spacing: Tokens.spacing.small
                    id:row
                    required property var modelData
                    visible:modelData.id.toLowerCase().includes(root.query.trim().toLowerCase())
                    enabled:!root.backend.busy
                    Layout.fillWidth:true
                    ToggleRow {
                        Layout.minimumWidth:0
                        text:row.modelData.id
                        checked:row.modelData.hidden
                        subtext:root.policy.shown===row.modelData.id ? Tr.tr("Temporarily visible") :
                            row.modelData.running ? Tr.tr("Running") : Tr.tr("Saved")
                        onToggled:root.run(["app",checked ? "add" : "remove","--",row.modelData.id])
                    }
                    IconButton {
                        visible:row.modelData.hidden && root.policy.enabled
                        icon:root.policy.shown===row.modelData.id ? "visibility_off" : "visibility"
                        Accessible.name:Tr.tr("Toggle temporary visibility")
                        onClicked:root.run(["show","--",row.modelData.id])
                    }
                    IconButton {
                        visible:row.modelData.saved && !row.modelData.hidden
                        icon:"delete"
                        Accessible.name:Tr.tr("Forget application")
                        onClicked:root.run(["app","forget","--",row.modelData.id])
                    }
                }
            }
        }
    }
}
