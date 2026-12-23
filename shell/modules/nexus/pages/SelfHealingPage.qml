pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "build"
    title: Tr.tr("Self-healing")
    Component.onCompleted: {
        SelfHealing.request(["status"]);
        LaunchIssues.refresh();
    }
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError { error: SelfHealing.error }
        SettingsCard {
            title: Tr.tr("Automatic repairs and undo history")
            icon: "build"
            description: Tr.tr("File repairs can be undone for seven days unless you edit the files. Session changes have no undo.")
            ToggleRow {
                text: Tr.tr("Automatic repairs")
                enabled: !LaunchIssues.busy
                checked: LaunchIssues.automatic
                onToggled: LaunchIssues.setAutomatic(checked)
            }
            RowButton {
                text: SelfHealing.busy ? Tr.tr("Checking…") : Tr.tr("Check files and session")
                icon: "search"
                disabled: SelfHealing.busy
                onClicked: SelfHealing.request(["check"])
            }
            Repeater {
                model: Object.keys(SelfHealing.status).filter(k => ["found","failed","conflict","reverted"].includes(SelfHealing.status[k]))
                delegate: RowButton {
                    required property string modelData
                    text: Tr.tr("Repair") + " · " + SelfHealing.labels[modelData]
                    subtext: SelfHealing.states[SelfHealing.status[modelData]]
                    icon: "build"
                    disabled: SelfHealing.busy || SelfHealing.status[modelData] === "conflict"
                    onClicked: SelfHealing.request(["fix",modelData])
                }
            }
        }
        Repeater {
            model: [
                {name:Tr.tr("Application launch"), icon:"apps", keys:["autostart","shortcuts","directories"]},
                {name:Tr.tr("Themes and caches"), icon:"palette", keys:["gtk","qt","icons","fonts","mime"]},
                {name:Tr.tr("Session and devices"), icon:"desktop_windows", keys:["environment","cursor","bindings","widgets","monitors","json"]}
            ]
            delegate: SettingsForm {
                id: group
                required property var modelData
                title: modelData.name
                icon: modelData.icon
                Repeater {
                    model: group.modelData.keys
                    delegate: ToggleRow {
                        required property string modelData
                        text: SelfHealing.labels[modelData]
                        subtext: SelfHealing.states[SelfHealing.status[modelData]] ?? ""
                        checked: SelfHealing.rules[modelData] === true
                        enabled: !SelfHealing.busy && LaunchIssues.automatic
                        onToggled: SelfHealing.request(["set",modelData,checked ? "on" : "off"])
                    }
                }
            }
        }
        SettingsForm {
            title: Tr.tr("Repair history") + " · " + SelfHealing.history.length
            icon: "history"
            Repeater {
                model: SelfHealing.history
                delegate: RowButton {
                    required property var modelData
                    text: (modelData.undoable ? Tr.tr("Undo repair") + " · " : "") + SelfHealing.labels[modelData.rule]
                    subtext: Qt.formatDateTime(new Date(modelData.stamp*1000),"dd.MM hh:mm") + " · " + (modelData.state === "fixed" ? SelfHealing.details[modelData.rule] : SelfHealing.states[modelData.state]) + " " + modelData.reason
                    icon: modelData.undoable ? "undo" : "history"
                    disabled: SelfHealing.busy || !modelData.undoable
                    onClicked: SelfHealing.undo(modelData.id)
                }
            }
        }
        LaunchHistory { showMaster: false }
    }
}
