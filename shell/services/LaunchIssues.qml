pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack
import Hyprstack.I18n
import Hyprstack.Services
import qs.components

Singleton {
    id: root
    property var rows: []
    property var selected: null
    readonly property FeatureBackend repair: FeatureBackend { helper: "issue_repair.py" }
    function open(issue: var): void {
        // Detach the snapshot before the toast and its QVariantMap are destroyed.
        if (!locked && issue?.stamp) selected = Object.assign({}, issue);
    }
    function details(issue: var): string {
        return [title(issue.name), labels[issue.key] ?? labels.service,
                Qt.formatDateTime(new Date(issue.stamp / 1000), "dd.MM.yyyy hh:mm:ss"),
                issue.name, issue.key + " · " + issue.detail].join("\n");
    }
    function application(issue: var): DesktopApplication {
        const name = issue.name;
        if (name === "hics" || name.startsWith("hics · ") || name.endsWith(".service") && !name.startsWith("app-")) return null;
        const id = name.startsWith("app-") && name.endsWith(".service")
            ? name.slice(4,-8).replace(/@autostart$/, "") : name;
        const entry = ApplicationCatalogue.byId(id) as DesktopApplication;
        if (entry && !entry.noDisplay) return entry;
        if (!issue.detail.startsWith("signal = ")) return null;
        const matches = ApplicationCatalogue.applications.values.filter(a => a && !a.noDisplay
            && a.command?.[0]?.split("/").pop() === name);
        return matches.length === 1 ? matches[0] : null;
    }
    property bool unavailable: false
    property bool watching: false
    property bool locked: false
    readonly property string error: backend.error
    readonly property bool busy: backend.busy
    readonly property var labels: ({
        "xkb": Tr.tr("Could not restore the XWayland keyboard layouts."),
        "startup": Tr.tr("A shell component failed during startup. Check the session log."),
        "workspace": Tr.tr("The compositor could not start the application on the selected workspace."),
        "terminal": Tr.tr("The configured terminal could not start. Check the default terminal."),
        "shortcut": Tr.tr("The application shortcut was removed. Select the installed application again."),
        "tryexec": Tr.tr("The program required by TryExec was not found or is not executable."),
        "skip": Tr.tr("This shortcut disables systemd autostart. Check X-systemd-skip."),
        "desktop": Tr.tr("The shortcut excludes this desktop. Check OnlyShowIn and NotShowIn."),
        "flatpak": Tr.tr("Flatpak application or runtime missing. Check the user service and reinstall or replace the old shortcut."),
        "library": Tr.tr("A library is missing or incompatible. Update the application and its dependencies together."),
        "disk": Tr.tr("Disk space or quota exhausted. Free space in your home directory."),
        "readonly": Tr.tr("The filesystem is read-only. Check the drive before retrying."),
        "permission": Tr.tr("Access denied. Check file permissions and sandbox restrictions."),
        "display": Tr.tr("No connection to the display. Check the graphical session and its environment."),
        "platform": Tr.tr("The Qt platform plugin could not load. Check Wayland and X11 support."),
        "qml": Tr.tr("The interface failed to load. Check QML modules and recent changes."),
        "memory": Tr.tr("Memory allocation failed. Close unused applications and try again."),
        "busy": Tr.tr("Another instance or a busy port may be blocking startup."),
        "bus": Tr.tr("The session bus is unavailable. Check D-Bus and user services."),
        "timeout": Tr.tr("The operation timed out. Check the service and its dependencies."),
        "folder": Tr.tr("Working directory unavailable. Check the shortcut path and permissions."),
        "invalid": Tr.tr("Invalid shortcut or executable format. Check the installed package."),
        "missing": Tr.tr("A file could not be opened or executed. Check the shortcut and installation."),
        "launch": Tr.tr("The launcher could not start the application. Check the shortcut and application log."),
        "exit": Tr.tr("The process reported a failure. Check its log for the exit code below."),
        "SIGSEGV": Tr.tr("Invalid memory access. Update the application and check its extensions."),
        "SIGABRT": Tr.tr("The process aborted. Check the application log for an internal error."),
        "SIGILL": Tr.tr("Illegal CPU instruction. Check the build and CPU compatibility."),
        "SIGFPE": Tr.tr("An arithmetic exception stopped the process."),
        "SIGBUS": Tr.tr("Memory access error. Check mapped files and storage."),
        "SIGKILL": Tr.tr("The process was forcibly stopped. Check memory pressure and service limits."),
        "SIGSYS": Tr.tr("System call rejected. Check sandbox restrictions."),
        "signal": Tr.tr("A signal stopped the process. See the signal number below."),
        "start-limit-hit": Tr.tr("Too many failed starts. Fix the preceding error before retrying."),
        "oom-kill": Tr.tr("The system stopped the service due to low memory."),
        "watchdog": Tr.tr("The service stopped responding to health checks."),
        "resources": Tr.tr("The service manager could not allocate resources."),
        "protocol": Tr.tr("The service did not complete its startup protocol."),
        "service": Tr.tr("The service failed. Check its user journal.")
    })
    function title(name: string): string {
        const id = name.startsWith("app-") && name.endsWith(".service")
            ? name.slice(4,-8).replace(/@autostart$/, "") : name;
        return (ApplicationCatalogue.byId(id) as DesktopApplication)?.name || id;
    }
    function show(result: var): void {
        if (result.error) {
            if (watching && !locked) Toaster.toast(Tr.tr("Launch history unavailable"), result.error, "error", Toast.Warning);
            return;
        }
        if (result.unavailable !== undefined) unavailable = result.unavailable;
        if (JSON.stringify(rows) !== JSON.stringify(result.rows)) rows = result.rows ?? [];
        const latest = rows[0];
        if (!watching || !latest || latest.stamp <= result.seen || locked) return;
        Toaster.toast(title(latest.name), labels[latest.key] ?? labels.service, "error", Toast.Warning, 9000, latest);
        backend.call(["seen",String(latest.stamp)], null, null);
    }
    function refresh(): void {
        if (backend.busy) { reload.restart(); return; }
        backend.call(["list"], null, result => {
            unavailable = !!result.unavailable;
            show(result);
        });
    }
    function failed(name: string, message: string): void {
        if (backend.queue.length < 8)
            backend.call(["record"], {name:name,message:message.slice(0,16384)}, result => show(result));
    }
    onWatchingChanged: if (watching) reload.restart()
    onLockedChanged: {
        if (locked) selected = null;
        else if (watching) reload.restart();
    }
    FeatureBackend { id: backend; helper: "launch_issues.py" }
    Timer { id: reload; interval: 1500; onTriggered: root.refresh() }
    Connections {
        target: ApplicationCatalogue
        function onLaunchFailed(appId: string, message: string): void { root.failed(appId, message); }
    }
    // Only the event type crosses this pipe. Read bounded details after a burst.
    Process {
        running: root.watching
        command: ["journalctl","--user","--quiet","--follow","-n","0","-o","json","--output-fields=MESSAGE_ID",
                  "MESSAGE_ID=d9b373ed55a64feb8242e02dbe79a49c","MESSAGE_ID=fc2e22bc6ee647b6b90729ab34a250b1"]
        stdout: SplitParser { onRead: data => reload.restart() }
    }
}
