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
    signal freshFailures(var failures)
    property var rows: []
    property var selected: null
    property var repairs: []
    property bool automatic: true
    property bool repairUnavailable: false
    property double notified: 0
    readonly property var explanations: ({
        "desktop_bom": Tr.tr("Removed the invalid UTF-8 marker from the shortcut."),
        "desktop_duplicates": Tr.tr("Removed identical duplicate shortcut fields."),
        "desktop_name": Tr.tr("Restored the missing name from the shortcut translation."),
        "desktop_path": Tr.tr("Removed stray quotes from the existing working directory path."),
        "desktop_tryexec": Tr.tr("Removed stray quotes from the executable check."),
        "tryexec": Tr.tr("Fixed the stale executable check using the installed program."),
        "mkdir": Tr.tr("Created the missing directory with private access."),
    })
    function explanation(record: var): string {
        const action = explanations[record.action] ?? "";
        return record.action === "mkdir" ? labels[record.key] + " " + action : action;
    }
    function receipt(issue: var): var {
        return repairs.find(r => r.stamp === issue?.stamp && r.name === issue.name && r.key === issue.key);
    }
    function setAutomatic(value: bool): void {
        backend.call(["automatic", value ? "on" : "off"], null, result => show(result));
    }
    function undo(record: var): void {
        if (!record?.id || locked) return;
        backend.call(["undo", record.id], null, result => {
            show(result);
            if (locked) return;
            Toaster.toast(result.undone ? Tr.tr("Repair undone") : Tr.tr("Could not undo repair"),
                result.undone ? Tr.tr("The previous state was restored.") : Tr.tr("Check for later changes or files in the new directory. No files will be overwritten."),
                "undo", result.undone ? Toast.Success : Toast.Warning, 7000);
        });
    }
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
        "dns": Tr.tr("Host name lookup failed."),
        "certificate": Tr.tr("TLS certificate validation failed."),
        "files": Tr.tr("Too many open files."),
        "interpreter": Tr.tr("Script interpreter unavailable."),
        "gpu": Tr.tr("Graphics initialization failed."),
        "portal": Tr.tr("Desktop portal unavailable."),
        "audio": Tr.tr("Audio server unavailable."),
        "port": Tr.tr("The network address is already in use."),
        "limits": Tr.tr("The service could not set resource limits."),
        "identity": Tr.tr("The service user or group is unavailable."),
        "namespace": Tr.tr("Could not set up service isolation."),
        "credentials": Tr.tr("Service credentials unavailable."),
        "unit-io": Tr.tr("The service could not open an input or output stream."),
        "unit-directory": Tr.tr("The service manager could not prepare a directory."),
        "unit-policy": Tr.tr("Service security policy setup failed."),
        "unit-scheduling": Tr.tr("Service scheduling setup failed."),
        "bus-service": Tr.tr("The requested D-Bus service is unavailable."),
        "bus-api": Tr.tr("A D-Bus interface or method is unavailable."),
        "xdg-runtime": Tr.tr("The session runtime directory is missing or unsafe."),
        "xdg-cache": Tr.tr("The user cache directory was missing."),
        "xdg-data": Tr.tr("The user data directory was missing."),
        "xdg-state": Tr.tr("The user state directory was missing."),
        "xdg-config": Tr.tr("The user configuration directory was missing."),
        "font-cache": Tr.tr("The Fontconfig cache directory was missing."),
        "gtk-cache": Tr.tr("The GTK Compose cache directory was missing."),
        "qml-dir": Tr.tr("The shell QML cache directory was missing."),
        "pulse-dir": Tr.tr("The audio server directory was missing."),
        "xwayland": Tr.tr("Could not connect to XWayland to authorize local administrative applications."),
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
    function guidance(key: string): var {
        switch (key) {
        case "unit-io":
            return { page: "services", text: Tr.tr("Check StandardInput, StandardOutput, StandardError and their file paths.") };
        case "unit-directory":
            return { page: "services", text: Tr.tr("Check RuntimeDirectory, StateDirectory, CacheDirectory, LogsDirectory and ConfigurationDirectory in the unit.") };
        case "unit-policy":
            return { page: "services", text: Tr.tr("Check the unit sandbox and installed security profiles. Keep access restrictions enabled.") };
        case "unit-scheduling":
            return { page: "services", text: Tr.tr("Check Nice, CPUAffinity and NUMA settings against available CPUs.") };
        case "bus-service":
            return { page: "services", text: Tr.tr("Check that the application providing the service is installed and can start in this session.") };
        case "bus-api":
            return { page: "services", text: Tr.tr("Update the client and service together and restart both.") };
        case "xdg-runtime":
            return { page: "services", text: Tr.tr("Save work and sign in again. Check XDG_RUNTIME_DIR, its owner and mode 0700.") };
        case "xdg-cache":
        case "xdg-data":
        case "xdg-state":
        case "xdg-config":
        case "font-cache":
        case "gtk-cache":
        case "qml-dir":
        case "pulse-dir":
            return { page: "services", text: Tr.tr("Check free space and ownership of the parent directory. Retry after restoring it.") };
        case "xwayland":
            return { page: "desktop-health", text: Tr.tr("Try opening an X11 application. If it works, the connection is available now. Otherwise save your work and sign in again to recreate the display and session authorization.") };
        case "xkb":
            return { page: "keyboard", text: Tr.tr("Check the layouts and their order. If another input method manages X11, choose one layout manager and sign in again.") };
        case "dns":
            return { page: "network", text: Tr.tr("Check a second site. If only names fail, check DNS on the active network and VPN.") };
        case "certificate":
            return { page: "datetime", text: Tr.tr("Check the date, time and time zone. If correct, contact the site owner. Keep verification enabled.") };
        case "files":
        case "limits":
        case "resources":
            return { page: "services", text: Tr.tr("Close unused processes. If the failure returns, check LimitNOFILE and TasksMax for this unit.") };
        case "interpreter":
        case "missing":
        case "tryexec":
        case "invalid":
        case "shortcut":
            return { page: "autostart", text: Tr.tr("Start the app from the menu. If it works, replace its old startup entry using the application list. Otherwise check the package and Exec path.") };
        case "gpu":
        case "platform":
            return { page: "display", text: Tr.tr("Try the Wayland version. After a graphics or Qt update, save your work and restart the session.") };
        case "portal":
            return { page: "services", text: Tr.tr("Check xdg-desktop-portal and its Hyprland backend. Restart the affected app after both services start.") };
        case "audio":
            return { page: "audio", text: Tr.tr("Check the output device and the PipeWire and WirePlumber user services.") };
        case "port":
        case "busy":
            return { page: "autostart", text: Tr.tr("Check the tray and duplicate startup entries. If two programs need one port, change the port in one of them.") };
        case "identity":
        case "credentials":
            return { page: "services", text: Tr.tr("Check the unit User, Group and LoadCredential settings. Restore missing credentials with the application settings.") };
        case "namespace":
        case "SIGSYS":
        case "permission":
            return { page: "apps", text: Tr.tr("Check access to the requested file or device and the application sandbox. Grant only the required permission.") };
        case "startup":
        case "qml":
            return { page: "configuration-history", text: Tr.tr("Undo the last configuration change and temporarily disable recently added extensions.") };
        case "workspace":
        case "launch":
            return { page: "apps", text: Tr.tr("Try launching from the application menu on the current workspace. If that works, check window rules.") };
        case "terminal":
            return { page: "default-apps", text: Tr.tr("Select an installed terminal and try opening it directly before retrying.") };
        case "skip":
        case "desktop":
        case "folder":
            return { page: "autostart", text: Tr.tr("Check Path, OnlyShowIn, NotShowIn and X-systemd-skip. Replace obsolete entries using the application list.") };
        case "flatpak":
            return { page: "autostart", text: Tr.tr("Check flatpak list. If you switched to a system package, remove the old startup entry and select the installed application.") };
        case "disk":
        case "readonly":
        case "SIGBUS":
            return { page: "storage", text: Tr.tr("Check available space and drive health. Back up files before attempting filesystem repairs.") };
        case "memory":
        case "SIGKILL":
        case "oom-kill":
            return { page: "performance", text: Tr.tr("Close memory-intensive apps and retry once. Check service memory limits if this keeps happening.") };
        case "display":
        case "bus":
            return { page: "services", text: Tr.tr("Save your work and sign in again. Check that the service starts inside the graphical session.") };
        case "library":
        case "SIGILL":
            return { page: "apps", text: Tr.tr("Check package architecture and update the app together with the system. Rebuild local packages after library upgrades.") };
        case "SIGSEGV":
        case "SIGABRT":
        case "SIGFPE":
        case "signal":
            return { page: "desktop-health", text: Tr.tr("Disable recent add-ons and retry once. If it crashes again, use coredumpctl info to check the latest crash.") };
        case "service":
        case "exit":
        case "protocol":
        case "watchdog":
        case "start-limit-hit":
        case "timeout":
        default:
            return { page: "services", text: Tr.tr("Find this service and check the first error before the retries in journalctl --user -b. Check its dependencies before starting again.") };
        }
    }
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
        repairUnavailable = !!result.repairUnavailable;
        if (result.automatic !== undefined) automatic = result.automatic;
        if (result.repairs && JSON.stringify(repairs) !== JSON.stringify(result.repairs)) repairs = result.repairs;
        const latest = rows[0];
        if (!watching || !latest || latest.stamp <= Math.max(result.seen, notified) || locked) return;
        const cutoff = Math.max(result.seen, notified);
        notified = latest.stamp;
        freshFailures(rows.filter(row => row.stamp > cutoff && Date.now()*1000-row.stamp < 120000000 && (row.key === "dns" || row.name.endsWith(".service"))));
        if (!receipt(latest))
            Toaster.toast(title(latest.name), labels[latest.key] ?? labels.service, "error", Toast.Warning, 9000, latest);
        for (const record of repairs) {
            if (record.stamp <= cutoff) continue;
            const issue = rows.find(row => row.stamp === record.stamp && row.name === record.name && row.key === record.key);
            if (issue) Toaster.toast(Tr.tr("Repaired · %1").arg(title(issue.name)), explanation(record),
                "build", Toast.Success, 15000, Object.assign({}, issue, { repairId: record.id }));
        }
        backend.call(["seen",String(latest.stamp)], null, null);
    }
    function refresh(): void {
        if (backend.busy) { reload.restart(); return; }
        backend.call(watching && !locked ? ["list","--automatic"] : ["list"], null, result => {
            unavailable = !!result.unavailable;
            show(result);
        });
    }
    function failed(name: string, message: string): void {
        if (backend.queue.length < 8)
            backend.call(watching && !locked ? ["record","--automatic"] : ["record"], {name:name,message:message.slice(0,16384)}, result => show(result));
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
