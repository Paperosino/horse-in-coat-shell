pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.I18n
import qs.components
import qs.services

SettingsColumn {
    id: root
    required property var issue
    property string candidate
    property string feedback
    property string failure
    property bool copied: false
    property bool confirming: false
    readonly property var app: issue ? LaunchIssues.application(issue) : null
    function request(action: string): void {
        const original = issue;
        LaunchIssues.repair.call([issue.name, issue.key, action], null, result => {
            if (!root || root.issue !== original) return;
            root.confirming = false;
            root.failure = result.error ? (action === "inspect"
                ? Tr.tr("Could not check the user service. You can still copy the details.")
                : Tr.tr("Repair failed. Check the user service before retrying.")) : "";
            root.candidate = result.candidate ?? "";
            if (result.changed) root.feedback = Tr.tr("The service has changed. Reopen the details to check it again.");
            if (result.done) root.feedback = result.backup
                ? Tr.tr("Packaged service restored. Backup saved to %1").arg(result.backup)
                : Tr.tr("Start limit cleared. You can try again.");
        });
    }
    onIssueChanged: {
        candidate = feedback = failure = "";
        confirming = copied = false;
        if (issue && ["flatpak","start-limit-hit"].includes(issue.key)) request("inspect");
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
        text: root.candidate === "restore"
              ? (root.confirming ? Tr.tr("Confirm service restoration") : Tr.tr("Restore packaged service"))
              : Tr.tr("Clear start limit")
        subtext: root.candidate === "restore"
              ? Tr.tr("Back up the obsolete Flatpak service and use the installed system package.")
              : Tr.tr("Allow another start attempt. The original error may still need attention.")
        onClicked: {
            if (root.candidate === "restore" && !root.confirming) root.confirming = true;
            else root.request(root.candidate);
        }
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
}
