pragma Singleton
pragma ComponentBehavior: Bound

import Hyprstack
import Hyprstack.Services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "BrightnessProtocol.js" as Protocol
import Hyprstack.Config
import qs.components.misc

Singleton {
    id: root
    readonly property var commandEnvironment: ({LC_ALL:"C"})

    property var buses: ({})
    property bool detecting: false
    readonly property bool ddcAvailable: PlatformResources.hasExecutable("ddcutil")
    function internal(name: string): bool {
        return /^(eDP|LVDS|DSI)-/.test(name);
    }
    readonly property list<Monitor> monitors: variants.instances
    property bool appleDisplayPresent: false

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.modelData === screen);
    }

    function getMonitor(query: string): var {
        if (query === "active") {
            return monitors.find(m => m.modelData.name === Hypr.focusedMonitor?.name);
        }

        if (query.startsWith("model:")) {
            const model = query.slice(6);
            return monitors.find(m => m.modelData.model === model);
        }

        if (query.startsWith("serial:")) {
            const serial = query.slice(7);
            return monitors.find(m => m.modelData.serialNumber === serial);
        }

        if (query.startsWith("id:")) {
            const id = parseInt(query.slice(3), 10);
            return monitors.find(m => Hypr.monitorFor(m.modelData)?.id === id);
        }

        return monitors.find(m => m.modelData.name === query);
    }

    function increaseBrightness(): void {
        const monitor = getMonitor("active");
        if (monitor)
            monitor.setBrightness(monitor.brightness + GlobalConfig.services.brightnessIncrement);
    }

    function decreaseBrightness(): void {
        const monitor = getMonitor("active");
        if (monitor)
            monitor.setBrightness(monitor.brightness - GlobalConfig.services.brightnessIncrement);
    }

    property string displaySignature: ""
    function refreshDisplayBuses(): void {
        const signature = JSON.stringify(Quickshell.screens.map(s => [s.name,s.model,s.serialNumber]));
        if (signature === displaySignature) return;
        displaySignature = signature;
        const external = Quickshell.screens.filter(s => !internal(s.name));
        const map = {};
        if (external.length && ddcAvailable) {
            for (const row of PlatformResources.displayBuses())
                map[row.connector] = row.busNum;
        }
        detecting = ddcAvailable && external.some(s => !map[s.name]);
        buses = map;
        if (detecting && !probe.running) probe.start();
        const studio = external.some(s => (s.model ?? "").replace(/ /g,"").startsWith("StudioDisplay"));
        if (studio && PlatformResources.hasExecutable("asdbctl") && !appleProbe.running) appleProbe.running = true;
        else if (!studio) appleDisplayPresent = false;
    }
    onMonitorsChanged: Qt.callLater(refreshDisplayBuses)
    Component.onCompleted: refreshDisplayBuses()
    Variants { id: variants; model: Quickshell.screens; Monitor {} }
    Process {
        id: probe
        property string signature
        command: ["timeout","-k","1","6","ddcutil","detect","--brief"]
        environment: root.commandEnvironment
        stdout: StdioCollector { id: detected }
        function start(): void {
            signature = root.displaySignature;
            running = true;
        }
        onExited: (code,status) => {
            if (signature !== root.displaySignature) {
                if (root.detecting) Qt.callLater(start);
                return;
            }
            const map = Object.assign({}, root.buses);
            if (code === 0 && status === 0)
                for (const row of Protocol.detected(detected.text))
                    if (!map[row.connector]) map[row.connector] = row.busNum;
            root.buses = map;
            root.detecting = false;
        }
    }
    Process {
        id: appleProbe
        command: ["timeout","-k","1","4","asdbctl","get"]
        stdout: StdioCollector { id: appleResult }
        onExited: (code,status) => root.appleDisplayPresent = code === 0 && !!Protocol.level(appleResult.text,true)
    }

    CustomShortcut {

        name: "brightnessUp"
        description: "Increase brightness"
        onPressed: root.increaseBrightness()
    }

    CustomShortcut {

        name: "brightnessDown"
        description: "Decrease brightness"
        onPressed: root.decreaseBrightness()
    }

    IpcHandler {
        function get(): real {
            return getFor("active");
        }

        // Allows searching by active/model/serial/id/name
        function getFor(query: string): real {
            return root.getMonitor(query)?.brightness ?? -1;
        }

        function set(value: string): string {
            return setFor("active", value);
        }

        // Handles brightness value like brightnessctl: 0.1, +0.1, 0.1-, 10%, +10%, 10%-
        function setFor(query: string, value: string): string {
            const monitor = root.getMonitor(query);
            if (!monitor)
                return "Invalid monitor: " + query;

            let targetBrightness;
            if (value.endsWith("%-")) {
                const percent = parseFloat(value.slice(0, -2));
                targetBrightness = monitor.brightness - (percent / 100);
            } else if (value.startsWith("+") && value.endsWith("%")) {
                const percent = parseFloat(value.slice(1, -1));
                targetBrightness = monitor.brightness + (percent / 100);
            } else if (value.endsWith("%")) {
                const percent = parseFloat(value.slice(0, -1));
                targetBrightness = percent / 100;
            } else if (value.startsWith("+")) {
                const increment = parseFloat(value.slice(1));
                targetBrightness = monitor.brightness + increment;
            } else if (value.endsWith("-")) {
                const decrement = parseFloat(value.slice(0, -1));
                targetBrightness = monitor.brightness - decrement;
            } else if (value.includes("%") || value.includes("-") || value.includes("+")) {
                return `Invalid brightness format: ${value}\nExpected: 0.1, +0.1, 0.1-, 10%, +10%, 10%-`;
            } else {
                targetBrightness = parseFloat(value);
            }

            if (isNaN(targetBrightness))
                return `Failed to parse value: ${value}\nExpected: 0.1, +0.1, 0.1-, 10%, +10%, 10%-`;

            monitor.setBrightness(targetBrightness);

            return `Set monitor ${monitor.modelData.name} brightness to ${+monitor.brightness.toFixed(2)}`;
        }

        target: "brightness"
    }

    Connections {
        target: SessionManager
        function onResumed(): void {
            for (const monitor of root.monitors) {
                if (monitor.ready && !monitor.software) {
                    monitor.retries = 2;
                    monitor.refresh.restart();
                }
            }
        }
    }

    component Monitor: QtObject {
        id: monitor

        required property ShellScreen modelData
        readonly property string connector: modelData?.name ?? ""
        readonly property string bus: root.buses[connector] ?? ""
        readonly property bool apple: root.appleDisplayPresent && String(modelData?.model ?? "").replace(/ /g,"").startsWith("StudioDisplay")
        readonly property string backend: !connector ? "wait" : apple ? "apple" : root.internal(connector)
            ? "panel" : bus ? "ddc:" + bus : root.detecting ? "wait" : "software"
        property real brightness: 1
        property bool software: false
        property bool ready: false
        property bool pending: false
        property int maximum: 100
        property string device: ""
        signal adjusted()

        readonly property LazyLoader dimmer: LazyLoader {
            active: monitor.software && monitor.brightness < 1 && !!monitor.modelData
            PanelWindow {
                screen: monitor.modelData
                WlrLayershell.namespace: "hics-dimmer"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                anchors { top: true; bottom: true; left: true; right: true }
                mask: Region {}
                // Keep the controls readable even at the lowest setting.
                color: Qt.rgba(0, 0, 0, 0.85 * (1 - monitor.brightness))
            }
        }

        function fallback(): void {
            pending = false;
            ready = true;
            software = true;
        }
        // DDC can be temporarily unavailable while the display wakes up.
        property int retries: 0
        readonly property Timer refresh: Timer {
            interval: monitor.retries === 2 ? 750 : 2500
            onTriggered: {
                if (!monitor.ready || monitor.software || monitor.pending) return;
                if (monitor.io.running) monitor.readFailed();
                else monitor.initialize();
            }
        }
        function readFailed(): void {
            if (!ready) fallback();
            else if (retries > 0) {
                retries--;
                refresh.restart();
            }
            Qt.callLater(flush);
        }
        function initialize(): void {
            if (io.running || backend === "wait") return;
            if (backend === "software") {
                fallback();
            } else if (backend === "panel") {
                // Never drive a laptop's internal backlight for an external output.
                const info = PlatformResources.backlight();
                if (!info.device || !Number.isFinite(info.value) || !PlatformResources.hasExecutable("brightnessctl")) {
                    readFailed();
                    return;
                }
                device = info.device;
                if (!pending) brightness = info.value;
                ready = true;
                flush();
            } else {
                io.run(true, apple ? ["asdbctl", "get"] : ["ddcutil", "-b", bus, "getvcp", "10", "--brief"]);
            }
        }
        onBackendChanged: {
            refresh.stop();
            retries = 0;
            ready = false;
            software = false;
            Qt.callLater(initialize);
        }
        Component.onCompleted: Qt.callLater(initialize)

        readonly property var io: Process {
            property bool reading
            property string owner
            environment: root.commandEnvironment
            stdout: StdioCollector { id: reply }
            function run(read: bool, args: var): void {
                owner = monitor.backend;
                reading = read;
                command = ["timeout", "-k", "1", "4", ...args];
                running = true;
            }
            onExited: (code,status) => {
                if (owner !== monitor.backend) {
                    Qt.callLater(monitor.initialize);
                    return;
                }
                if (status !== 0 || code !== 0) {
                    if (reading) monitor.readFailed();
                    else monitor.fallback();
                    return;
                }
                if (reading) {
                    const level = Protocol.level(reply.text, monitor.apple);
                    if (!level) {
                        monitor.readFailed();
                        return;
                    }
                    monitor.maximum = level.maximum;
                    if (!monitor.pending) monitor.brightness = level.value;
                    monitor.ready = true;
                }
                Qt.callLater(monitor.flush);
            }
        }
        readonly property Timer throttle: Timer {
            interval: monitor.bus ? 500 : 70
            onTriggered: monitor.flush()
        }
        function flush(): void {
            if (!ready || !pending || software || io.running || throttle.running) return;
            pending = false;
            const rounded = Math.round(brightness * maximum);
            if (apple) io.run(false, ["asdbctl", "set", String(rounded)]);
            else if (bus) io.run(false, ["ddcutil", "-b", bus, "setvcp", "10", String(rounded)]);
            else io.run(false, ["brightnessctl", "-d", device, "s", rounded + "%"]);
            throttle.restart();
        }
        function setBrightness(value: real): void {
            if (!Number.isFinite(value)) return;
            brightness = Math.max(0, Math.min(1, value));
            adjusted();
            if (software) return;
            pending = true;
            flush();
        }
    }
}
