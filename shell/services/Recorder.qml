pragma Singleton

import QtQuick
import Hyprstack.Services
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property alias running: props.running
    readonly property alias paused: props.paused
    readonly property alias elapsed: props.elapsed
    readonly property alias state: props.state
    readonly property bool busy: state !== "idle" || startProc.running || controlProc.running
    readonly property bool controlBusy: controlProc.running || cancelRequested
    property int refCount: 0
    property bool cancelRequested: false
    property list<string> startArgs
    property string lastError: ""
    property string commandError: ""
    property var queriedState: ({running: false, paused: false, elapsed: 0, state: "idle"})

    property bool refreshPending: false

    Connections {
        target: SessionManager
        function onResumed(): void { root.refresh(); }
    }

    function refresh(): void {
        refreshPending = checkProc.running;
        if (!refreshPending)
            checkProc.running = true;
    }

    function initialState(args: var): string {
        const region = args.findIndex(arg => arg === "-r" || arg === "-sr" || arg === "--region");
        const value = region < 0 ? "" : args[region + 1];
        return region >= 0 && (!value || value === "slurp" || value.startsWith("--") || value === "-s")
            ? "selecting" : "starting";
    }

    function reconcile(): void {
        const current = root.queriedState;
        props.running = !!current.running;
        props.paused = props.running && !!current.paused;
        props.elapsed = props.running ? current.elapsed : 0;
        if (root.cancelRequested)
            props.state = "stopping";
        else if (props.running)
            props.state = props.paused ? "paused" : "recording";
        else if (current.state === "selecting" || current.state === "starting")
            props.state = current.state;
        else if (startProc.running)
            props.state = root.initialState(root.startArgs);
        else
            props.state = "idle";
    }

    function start(extraArgs = []): void {
        if (root.busy)
            return;
        root.lastError = "";
        root.commandError = "";
        root.startArgs = extraArgs;
        props.state = root.initialState(extraArgs);
        startProc.exec(["hics", "record", "--start", ...extraArgs]);
    }

    function finishStop(): void {
        if (!controlProc.running)
            controlProc.exec(["hics", "record", "--stop"]);
    }

    function stop(): void {
        if (root.controlBusy)
            return;
        root.lastError = root.commandError = "";
        root.cancelRequested = true;
        props.state = "stopping";
        if (startProc.running)
            startProc.signal(15);
        else
            root.finishStop();
    }

    function togglePause(): void {
        if (!props.running || root.controlBusy)
            return;
        root.lastError = root.commandError = "";
        controlProc.exec(["hics", "record", "--pause"]);
    }

    PersistentProperties {
        id: props

        property bool running: false
        property bool paused: false
        property real elapsed: 0
        property string state: "idle"

        reloadableId: "recorder"
    }

    Binding {
        target: Time
        property: "recordingActive"
        value: props.running && !props.paused
    }

    Process {
        id: checkProc

        running: true
        command: ["hics", "record", "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.queriedState = JSON.parse(text); }
                catch (error) { root.queriedState = {running: false, paused: false, elapsed: 0, state: "idle"}; }
            }
        }
        onExited: code => {
            if (root.refreshPending) {
                Qt.callLater(root.refresh);
                return;
            }
            if (code !== 0)
                root.queriedState = {running: false, paused: false, elapsed: 0, state: "idle"};
            root.reconcile();
        }
    }

    Process {
        id: startProc

        stderr: StdioCollector {
            onStreamFinished: root.commandError = text.trim()
        }
        onStarted: {
            if (root.cancelRequested)
                startProc.signal(15);
        }
        onExited: code => {
            if (root.cancelRequested)
                root.finishStop();
            else if (code !== 0) {
                root.lastError = root.commandError;
                if (root.lastError) Notifs.lastError = root.lastError;
            }
            root.refresh();
        }
    }

    Process {
        id: controlProc

        stderr: StdioCollector {
            onStreamFinished: root.commandError = text.trim()
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = root.commandError;
                if (root.lastError) Notifs.lastError = root.lastError;
            }
            root.cancelRequested = false;
            root.refresh();
        }
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/hics/record/status.json`
        printErrors: false
        watchChanges: true
        onFileChanged: { reload(); root.refresh(); }
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/hics/record/start.json`
        printErrors: false
        watchChanges: true
        onFileChanged: { reload(); root.refresh(); }
    }

    Timer {
        interval: root.busy && !root.running ? 500 : 5000
        running: root.refCount > 0 || root.busy
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Connections {
        function onSecondsChanged(): void {
            props.elapsed++;
        }

        enabled: props.running && !props.paused
        target: Time
    }
}
