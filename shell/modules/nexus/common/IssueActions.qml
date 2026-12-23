pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.nexus

SettingsColumn {
    id: root
    required property var issue
    property string candidate
    property string feedback
    property string failure
    property bool copied: false
    property bool confirming: false
    readonly property var app: issue ? LaunchIssues.application(issue) : null
    readonly property var guide: LaunchIssues.guidance(issue?.key ?? "service")
    readonly property var actions: ({
        "start": [Tr.tr("Start the failed service"),
            Tr.tr("Start only this failed user service and verify its state."),
            Tr.tr("The service is active.")],
        "reload": [Tr.tr("Reload service definitions"),
            Tr.tr("Refresh changed user units without restarting running applications."),
            Tr.tr("Service definitions reloaded.")],
        "folder": [Tr.tr("Remove unavailable working directory"),
            Tr.tr("Back up the shortcut and remove its missing Path entry."),
            Tr.tr("Working directory reset.")],
        "relink": [Tr.tr("Update startup shortcut"),
            Tr.tr("Back up the entry and link it to the installed application with the same ID."),
            Tr.tr("Startup shortcut updated.")],
        "shortcut": [Tr.tr("Use the system shortcut"),
            Tr.tr("Move the broken local override to a backup. Local customizations will no longer apply."),
            Tr.tr("Local shortcut backed up.")],
        "restore": [Tr.tr("Restore packaged service"),
            Tr.tr("Back up the obsolete Flatpak service and use the installed system package."),
            Tr.tr("Packaged service restored.")],
        "reset": [Tr.tr("Clear start limit"),
            Tr.tr("Allow another start attempt. The original error may still need attention."),
            Tr.tr("Start limit cleared. You can try again.")],
    })
    function request(action: string): void {
        const original = issue;
        if (action !== "inspect") feedback = "";
        LaunchIssues.repair.call([issue.name, issue.key, action], null, result => {
            if (!root || root.issue !== original) return;
            root.confirming = false;
            root.failure = result.error ? (action === "inspect"
                ? Tr.tr("Could not check the user service. You can still copy the details.")
                : Tr.tr("Repair failed. Check the user service before retrying.")) : "";
            root.candidate = result.candidate ?? "";
            if (result.changed || (action !== "inspect" && !result.done && !result.error))
                root.feedback = Tr.tr("The original problem has changed. Reopen details to check again.");
            if (result.done) {
                root.feedback = root.actions[action][2] + (result.backup ? "\n" + Tr.tr("Backup saved to %1").arg(result.backup) : "");
                root.request("inspect");
            }
        });
    }
    onIssueChanged: {
        candidate = feedback = failure = "";
        confirming = copied = false;
        if (issue && (issue.name.endsWith(".service") || ["missing","shortcut","tryexec","folder","launch"].includes(issue.key))) request("inspect");
    }
    InfoRow {
        label: Tr.tr("Technical details")
        value: root.issue ? Qt.formatDateTime(new Date(root.issue.stamp / 1000), "dd.MM.yyyy hh:mm:ss")
               + "\n" + root.issue.name + "\n" + root.issue.key + " · " + root.issue.detail : ""
    }
    RowButton {
        objectName: "copyIssue"
        icon: root.copied ? "check" : "content_copy"
        text: root.copied ? Tr.tr("Copied") : Tr.tr("Copy details")
        onClicked: {
            Quickshell.clipboardText = LaunchIssues.details(root.issue);
            root.copied = true;
            reset.restart();
        }
        Timer { id: reset; interval: 1800; onTriggered: root.copied = false }
    }
    RowButton {
        objectName: "repairIssue"
        visible: !!root.candidate
        disabled: LaunchIssues.repair.busy
        icon: "build"
        text: root.confirming ? Tr.tr("Confirm repair") : (root.actions[root.candidate]?.[0] ?? "")
        subtext: root.actions[root.candidate]?.[1] ?? ""
        onClicked: {
            if (!root.confirming) root.confirming = true;
            else root.request(root.candidate);
        }
    }
    RowButton {
        visible: root.confirming
        disabled: LaunchIssues.repair.busy
        text: Tr.tr("Cancel")
        icon: "close"
        onClicked: root.confirming = false
    }
    RowButton {
        objectName: "retryIssue"
        visible: !!root.app
        disabled: cooldown.running || LaunchIssues.repair.busy
        icon: "refresh"
        text: Tr.tr("Retry")
        subtext: root.app?.name ?? ""
        onClicked: {
            const entry = LaunchIssues.application(root.issue);
            if (!entry) {
                root.failure = Tr.tr("Application shortcut is missing or its executable is unavailable");
                return;
            }
            root.feedback = Tr.tr("Launch requested. Check the application or its tray icon.");
            cooldown.restart();
            entry.execute();
        }
        Timer { id: cooldown; interval: 2000 }
    }
    FeatureError { error: root.failure }
    StyledText {
        Layout.fillWidth: true
        text: root.feedback
        textFormat: Text.PlainText
        visible: !!text
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
    }
    RowButton {
        text: Tr.tr("What to do next · Open settings")
        subtext: root.guide.text
        icon: "settings"
        onClicked: WindowFactory.openPage(root.guide.page)
    }
}
