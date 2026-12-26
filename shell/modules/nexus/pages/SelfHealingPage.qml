pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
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
        DesktopConfiguration.refresh();
    }
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError { error: SelfHealing.error }
        FeatureError { error: Object.values(SelfHealing.status).includes("unavailable") ? SelfHealing.states.unavailable : "" }
        SettingsCard {
            title: Tr.tr("Automatic repairs and undo history")
            icon: "build"
            description: Tr.tr("File repairs can be undone for seven days unless you edit the files. Session changes have no undo.")
            ToggleRow {
                objectName: "automaticRepairs"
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
                model: Object.keys(SelfHealing.status).filter(k => ["found","failed","conflict","reverted","resume","blocked","cooldown","changed","partial"].includes(SelfHealing.status[k]))
                delegate: RowButton {
                    required property string modelData
                    readonly property string outcome: SelfHealing.status[modelData] ?? ""
                    readonly property bool link: ["network","bluetooth"].includes(modelData)
                    readonly property string actionText: link ? Tr.tr("Settings") : outcome === "blocked" ? Tr.tr("User services and timers")
                        : outcome === "resume" ? Tr.tr("Reset limit and start") : Tr.tr("Repair")
                    text: actionText + " · " + SelfHealing.label(modelData)
                    subtext: SelfHealing.states[SelfHealing.status[modelData]]
                    icon: "build"
                    disabled: SelfHealing.busy || SelfHealing.status[modelData] === "conflict"
                    onClicked: {
                        if (link) root.nState.openPage(modelData);
                        else if (outcome === "blocked") root.nState.openPage("services");
                        else SelfHealing.request([outcome === "resume" ? "resume" : "fix",modelData]);
                    }
                }
            }
        }
        StartupRestoreRow {}
        SettingsForm {
            title: SelfHealing.labels.startup
            icon: "restart_alt"
            description: SelfHealing.trialPending ? Tr.tr("Scheduled for the next desktop session") + " · " + SelfHealing.scopes[SelfHealing.trialScope]
                : (SelfHealing.states[SelfHealing.status.startup] ?? Tr.tr("Diagnose a crash without deleting cached files"))
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Tr.tr("For one session hics skips QML and graphics caches unless you set their behavior explicitly. Sign out and back in when convenient. Safe mode takes priority.")
            }
            ToggleRow {
                text: Tr.tr("Try automatically after a crash")
                subtext: Tr.tr("At most once per day")
                checked: SelfHealing.rules.startup === true
                enabled: !SelfHealing.busy && LaunchIssues.automatic
                onToggled: SelfHealing.request(["set","startup",checked ? "on" : "off"])
            }
            Repeater {
                model: SelfHealing.trialPending ? [] : ["qml", "graphics", "both"]
                delegate: RowButton {
                    required property string modelData
                    text: SelfHealing.scopes[modelData]
                    subtext: Tr.tr("Schedule one trial launch")
                    icon: "restart_alt"
                    disabled: SelfHealing.busy
                    onClicked: SelfHealing.request(["trial","on",modelData])
                }
            }
            RowButton {
                visible: SelfHealing.trialPending
                text: Tr.tr("Cancel scheduled trial")
                subtext: SelfHealing.scopes[SelfHealing.trialScope]
                icon: "close"
                disabled: SelfHealing.busy
                onClicked: SelfHealing.request(["trial","off"])
            }
        }
        SettingsForm {
            title: Tr.tr("Shell crash history") + " · " + SelfHealing.crashes.length
            description: SelfHealing.crashes.length ? Tr.tr("Last seven days. Select a record to copy its details.") : Tr.tr("No shell crashes recorded in the last seven days.")
            icon: "monitor_heart"
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Tr.tr("Matches share a phase and exit code. This does not establish a common cause.")
            }
            Repeater {
                model: SelfHealing.crashes
                delegate: RowButton {
                    required property var modelData
                    readonly property bool unfinished: modelData.phase === "unfinished"
                    text: unfinished ? Tr.tr("Session runner exit was not recorded") + " × " + modelData.repeats
                        : SelfHealing.phases[modelData.phase] + " · " + modelData.cause + " × " + modelData.repeats
                    readonly property string recordedAt: Qt.formatDateTime(new Date(modelData.stamp*1000),"dd.MM hh:mm:ss")
                    subtext: unfinished ? Tr.tr("Detected at %1. The exit code and cause are unknown.").arg(recordedAt)
                        : recordedAt + " · "
                        + Tr.tr("%1 seconds").arg(modelData.seconds) + " · " + SelfHealing.scopes[modelData.mode]
                    icon: "content_copy"
                    onClicked: Quickshell.clipboardText = "hics · " + text + "\n" + subtext + (unfinished ? "" : "\nexit = " + modelData.code)
                }
            }
        }
        Repeater {
            model: [
                {name:Tr.tr("Application launch"), icon:"apps", keys:["autostart","shortcuts","directories","associations"]},
                {name:Tr.tr("Themes and caches"), icon:"palette", keys:["gtk","qt","icons","fonts","mime"]},
                {name:Tr.tr("Network and Bluetooth"), icon:"wifi", keys:["network","dns","bluetooth"]},
                {name:Tr.tr("Audio services"), icon:"volume_up", keys:SelfHealing.audioUnits},
                {name:Tr.tr("Desktop portals"), icon:"screen_share", keys:SelfHealing.portalUnits},
                {name:Tr.tr("hics background services"), icon:"settings", keys:SelfHealing.desktopUnits},
                {name:Tr.tr("Session and devices"), icon:"desktop_windows", keys:["environment","cursor","bindings","widgets","monitors","json"]}
            ]
            delegate: SettingsForm {
                id: group
                required property var modelData
                title: modelData.name
                icon: modelData.icon
                description: modelData.keys[0].endsWith(".service")
                    ? modelData.keys.filter(key => SelfHealing.rules[key]).length + " / " + modelData.keys.length : ""
                StyledText {
                    visible: group.modelData.keys[0].endsWith(".service")
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Tr.tr("Start failed services only. Running and stopped services are left alone.")
                }
                StyledText {
                    visible: group.modelData.keys[0] === "network"
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Tr.tr("Only previously active connections are eligible. VPN profiles, disabled radios and DNS servers are left unchanged.")
                }
                Repeater {
                    model: group.modelData.keys
                    delegate: ToggleRow {
                        required property string modelData
                        text: SelfHealing.label(modelData)
                        subtext: SelfHealing.states[SelfHealing.status[modelData]] ?? ""
                        checked: SelfHealing.rules[modelData] === true
                        enabled: !SelfHealing.busy && LaunchIssues.automatic
                        onToggled: SelfHealing.request(["set",modelData,checked ? "on" : "off"])
                    }
                }
                RowButton {
                    visible: group.modelData.keys[0] === "network"
                    text: Tr.tr("Clear DNS cache now")
                    subtext: SelfHealing.states[SelfHealing.status.dns] ?? ""
                    icon: "refresh"
                    disabled: SelfHealing.busy
                    onClicked: SelfHealing.request(["fix","dns"])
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
                    text: (modelData.undoable ? Tr.tr("Undo repair") + " · " : "") + SelfHealing.label(modelData.rule)
                    subtext: Qt.formatDateTime(new Date(modelData.stamp*1000),"dd.MM hh:mm") + " · " + SelfHealing.explain(modelData)
                    icon: modelData.undoable ? "undo" : "history"
                    disabled: SelfHealing.busy || !modelData.undoable
                    onClicked: SelfHealing.undo(modelData.id)
                }
            }
        }
        LaunchHistory { showMaster: false }
    }
}
