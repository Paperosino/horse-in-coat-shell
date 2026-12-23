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
    readonly property var correction: LaunchIssues.receipt(issue)
    property string candidate
    readonly property string verb: candidate.split(":")[0]
    readonly property string target: candidate.split(":")[1] ?? ""
    property string feedback
    property string failure
    property bool copied: false
    property bool confirming: false
    readonly property var app: issue ? LaunchIssues.application(issue) : null
    readonly property var guide: LaunchIssues.guidance(issue?.key ?? "service")
    readonly property var actions: ({
        "desktop_bom": [Tr.tr("Remove the UTF-8 marker"), Tr.tr("Back up the shortcut and keep the original launch command."), Tr.tr("Removed the invalid UTF-8 marker from the shortcut.")],
        "desktop_duplicates": [Tr.tr("Remove identical duplicate fields"), Tr.tr("Back up the shortcut and keep the original launch command."), Tr.tr("Removed identical duplicate shortcut fields.")],
        "desktop_name": [Tr.tr("Restore the application name"), Tr.tr("Back up the shortcut and keep the original launch command."), Tr.tr("Restored the missing name from the shortcut translation.")],
        "desktop_path": [Tr.tr("Fix working directory quotes"), Tr.tr("Back up the shortcut and keep the original launch command."), Tr.tr("Removed stray quotes from the existing working directory path.")],
        "desktop_tryexec": [Tr.tr("Fix TryExec quotes"), Tr.tr("Back up the shortcut and keep the original launch command."), Tr.tr("Removed stray quotes from the executable check.")],
        "socket": [Tr.tr("Restore XWayland connection"),
            Tr.tr("Reconnect the missing socket to the current compositor and check authorization."),
            Tr.tr("XWayland connection verified.")],
        "xkb": [Tr.tr("Restore X11 layouts"),
            Tr.tr("Rebuild the missing keyboard groups from Hyprland and check the active layout."),
            Tr.tr("X11 layouts restored.")],
        "environment": [Tr.tr("Update session environment"),
            Tr.tr("Send the current display settings to D-Bus and user services for future launches."),
            Tr.tr("Display settings updated. Retry the application.")],
        "dns": [Tr.tr("Flush DNS cache"),
            Tr.tr("Remove cached DNS replies from systemd-resolved. This can help after a network or VPN change."),
            Tr.tr("DNS cache flushed. Check the connection again.")],
        "palette": [Tr.tr("Restore application colours"),
            Tr.tr("Reapply the saved shell palette to GTK and Qt applications."),
            Tr.tr("Palette applied. Reopen affected applications.")],
        "cursor": [Tr.tr("Reapply cursor settings"),
            Tr.tr("Restore the saved cursor theme and size in Hyprland and X11."),
            Tr.tr("Cursor settings applied.")],
        "qmlcache": [Tr.tr("Rebuild the QML cache on restart"),
            Tr.tr("Move the Quickshell QML cache to a backup. This can help after Qt updates."),
            Tr.tr("Restart the shell to regenerate the cache.")],
        "pipelines": [Tr.tr("Rebuild the graphics cache on restart"),
            Tr.tr("Back up the hics graphics pipeline cache. Try this if crashes started after a driver update."),
            Tr.tr("Restart the shell to regenerate the cache.")],
        "resume": [Tr.tr("Unblock and start the service"),
            Tr.tr("Clear the start limit for this system component and check that it starts."),
            Tr.tr("The service is active.")],
        "tryexec": [Tr.tr("Fix the executable check"),
            Tr.tr("Back up the shortcut and point TryExec to the installed program used by Exec."),
            Tr.tr("Executable check updated.")],
        "executable": [Tr.tr("Update program path"),
            Tr.tr("Back up the shortcut and use the matching packaged executable with the original arguments."),
            Tr.tr("Program path updated.")],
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
                ? Tr.tr("Could not check the current state. You can still copy the details.")
                : Tr.tr("Repair could not be verified. Follow the steps below before retrying.")) : "";
            root.candidate = result.candidate ?? "";
            if (result.changed || (action !== "inspect" && !result.done && !result.error))
                root.feedback = Tr.tr("The original problem has changed. Reopen details to check again.");
            if (result.done) {
                root.feedback = root.actions[action.split(":")[0]][2] + (result.backup ? "\n" + Tr.tr("Backup saved to %1").arg(result.backup) : "");
                if (original.name.endsWith("@autostart.service")) SystemControls.reloadAutostart();
                if (["reload","start","resume","reset","socket","environment","executable","tryexec","relink","folder"].includes(action.split(":")[0]))
                    root.request("inspect");
            }
        });
    }
    onIssueChanged: {
        candidate = feedback = failure = "";
        confirming = copied = false;
        if (issue && (issue.name.endsWith(".service") || issue.name.startsWith("hics") || issue.name === "quickshell"
                      || ["invalid","missing","shortcut","tryexec","folder","launch","display","platform","portal","bus","audio","dns"].includes(issue.key))) request("inspect");
    }
    RowButton {
        visible: !!root.correction
        icon: "undo"
        text: Tr.tr("Undo repair")
        subtext: LaunchIssues.explanations[root.correction?.action] ?? ""
        disabled: LaunchIssues.busy
        onClicked: LaunchIssues.undo(root.correction)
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
        text: root.confirming ? Tr.tr("Confirm repair") : (root.actions[root.verb]?.[0] ?? "")
        subtext: (root.target ? root.target + "\n" : "") + (root.actions[root.verb]?.[1] ?? "")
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
