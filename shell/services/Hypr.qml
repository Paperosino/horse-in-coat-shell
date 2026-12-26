pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Hyprstack
import Hyprstack.I18n
import Hyprstack.Config
import Hyprstack.Services
import qs.components.misc
import qs.utils
import "KeyboardLayouts.js" as KeyboardLayouts
import "KeyboardStateBindings.js" as KeyboardStateBindings

Singleton {
    id: root
    property var wallpaperCovered: ({})
    signal titlebarMenuRequested(var request)

    readonly property var toplevels: Hyprland.toplevels
    readonly property var workspaces: Hyprland.workspaces
    readonly property var monitors: Hyprland.monitors
    function refreshMonitors(): void { Hyprland.refreshMonitors(); }
    readonly property bool usingLua: Hyprland.usingLua

    // A client that retained focus across a restart emits no activewindowv2.
    // Seed once from IPC, retiring the snapshot on the first real focus event.
    property string initialFocus: ""
    property bool focusObserved: false
    property bool focusReady: false
    function seedFocus(): void {
        // Ignore events from mapping the shell itself. Only events newer
        // than this snapshot invalidate the response.
        focusObserved=false;
        extras.request("j/activewindow",(ok,text)=>{
            root.focusReady=true;
            if (!ok || root.focusObserved) return;
            try { root.initialFocus=JSON.parse(text).address ?? ""; }
            catch (e) { root.initialFocus=""; }
        });
    }
    readonly property HyprlandToplevel activeToplevel: {
        if (initialFocus && !focusObserved) {
            const client=toplevels.values.find(w=>w.lastIpcObject?.address===initialFocus);
            if (client && !isMinimized(client)) return client;
        }
        const t = Hyprland.activeToplevel;
        // Quickshell may retain the last focused client after Hyprland clears
        // focus on minimize. It is still an Alt+Tab candidate, never the active one.
        if (!t || isMinimized(t) || t.workspace?.name.startsWith("special:hyprstack-minimized-")) return null;
        return t?.workspace?.name.startsWith("special:") || Hyprland.focusedWorkspace?.toplevels.values.length > 0 ? t : null;
    }
    readonly property HyprlandWorkspace focusedWorkspace: Hyprland.focusedWorkspace
    readonly property HyprlandMonitor focusedMonitor: Hyprland.focusedMonitor
    readonly property int activeWsId: focusedWorkspace?.id ?? 1

    readonly property HyprKeyboard keyboard: extras.devices.keyboards.find(kb => kb.main) ?? extras.devices.keyboards[0] ?? null
    readonly property bool capsLock: keyboard?.capsLock ?? false
    readonly property bool numLock: keyboard?.numLock ?? false
    readonly property string defaultKbLayout: keyboard?.layout.split(",")[0].trim() || "??"
    readonly property string kbLayoutFull: keyboard?.activeKeymap ?? Tr.trCtx("Unknown", "keyboard layout")
    readonly property string kbLayout: KeyboardLayouts.code(keyboard, kbMap)
    readonly property int keyboardIndex: keyboard?.lastIpcObject?.active_layout_index ?? -1
    readonly property int keyboardCount: keyboard?.layout ? Math.min(4, keyboard.layout.split(",").length) : 0
    property int pendingLayout: -1
    property int layoutRequest: 0

    function selectLayout(index: int): void {
        if (index < 0 || index >= keyboardCount) return;
        const request = ++layoutRequest;
        pendingLayout = index;
        // An absolute index keeps USB receivers and the primary keyboard in sync.
        extras.request("switchxkblayout all " + index, (ok, reply) => {
            if (request !== layoutRequest) return;
            pendingLayout = -1;
            extras.refreshDevices();
            if (!ok || reply.trim() !== "ok")
                Toaster.toast(Tr.tr("Keyboard layouts"), Tr.tr("Could not switch keyboard layout"), "keyboard", Toast.Warning);
        });
    }
    function nextLayout(): void {
        if (keyboardCount > 1)
            selectLayout(((pendingLayout >= 0 ? pendingLayout : keyboardIndex) + 1) % keyboardCount);
    }
    readonly property string xkbRulesPath: Quickshell.env("HYPRSTACK_XKB_RULES_PATH") || "/usr/share/X11/xkb/rules/base.lst"
    readonly property string xkbRulesDir: xkbRulesPath.slice(0, xkbRulesPath.lastIndexOf("/"))
    property var kbMap: new Map()

    readonly property alias extras: extras
    readonly property alias options: extras.options
    readonly property alias devices: extras.devices

    property string lastSpecialWorkspace: ""
    property string layoutMode: "scrolling"
    property bool switcherCurrentWorkspace: false
    readonly property bool stacking: layoutMode === "stacking"
    property real stackingProgress: stacking ? 1 : 0
    property var desktopOrders: ({})
    property var desktopSlots: ({})
    property var windowStates: ({})
    property bool perMonitorWorkspaces: false
    property int workspaceCount: 10
    property var workspaceBases: ({})

    signal configReloaded

    Behavior on stackingProgress {
        NumberAnimation { duration: GlobalConfig.appearance.reducedMotion ? 0 : 420; easing.type: Easing.OutCubic }
    }

    function windowState(toplevel: HyprlandToplevel): var {
        const ipc = toplevel?.lastIpcObject;
        const record = windowStates[ipc?.address];
        if (!record) return {};
        // Old snapshots can lack an ID. Compare hex strings without losing
        // precision on recent compositors, matching utils/identity.lua.
        if (record.id !== undefined && ipc?.stableId !== undefined && record.id !== ipc.stableId) {
            if (stableHex(record.id) !== stableHex(ipc.stableId)) return {};
        }
        return record;
    }

    function stableHex(value: var): string {
        if (typeof value === "number")
            return Number.isSafeInteger(value) && value >= 0 ? value.toString(16) : "";
        return String(value).toLowerCase().replace(/^0x/, "").replace(/^0+(?=.)/, "");
    }

    function stateObject(source: string): var {
        try {
            const state = JSON.parse(source);
            if (state && typeof state === "object" && !Array.isArray(state)) return state;
        } catch (error) {
            // Keep the last complete snapshot until the writer finishes.
        }
        return null;
    }

    function isMinimized(toplevel: HyprlandToplevel): bool {
        return !!windowState(toplevel).minimized;
    }

    function isMaximized(toplevel: HyprlandToplevel): bool {
        return !!windowState(toplevel).maximized || toplevel?.lastIpcObject?.fullscreen === 1;
    }

    // Lua long strings carry JSON directly, including backslashes and Unicode.
    // Choose a delimiter absent from the payload rather than treating JSON
    // escaping as Lua escaping (the two grammars are not interchangeable).
    function luaJsonText(text: string): string {
        let equals = "=";
        while (text.includes("]" + equals + "]")) equals += "=";
        return "[" + equals + "[" + text + "]" + equals + "]";
    }

    function setTaskTargets(monitor: string, targets: var, source: string): void {
        if (!usingLua) return;
        const payload = typeof targets === "string" ? targets : JSON.stringify(targets);
        extras.message(`eval hyprstack_layouts.set_task_targets(${luaJsonText(monitor)}, require("utils.json").decode(${luaJsonText(payload)}), ${luaJsonText(source || "bar")})`);
    }

    // Public special workspaces are launch and focus targets like any other.
    // Only our private backing surfaces require a live minimization record.
    function taskCandidate(t: HyprlandToplevel): bool {
        const ipc = t?.lastIpcObject;
        if (!ipc?.mapped) return false;
        const workspace = ipc.workspace?.name || t.workspace?.name || "";
        return !workspace.startsWith("special:hyprstack-minimized-") || isMinimized(t);
    }

    function taskWindows(screen: ShellScreen): list<HyprlandToplevel> {
        const monitor = monitorFor(screen);
        return toplevels.values.filter(t => {
            const ipc = t?.lastIpcObject;
            if (!taskCandidate(t) || !ipc.class)
                return false;
            const hidden = windowState(t).minimized;
            if (hidden)
                return hidden.monitor === screen.name;
            return ipc.monitor === monitor?.id;
        });
    }

    function windowAction(action: string, toplevel: HyprlandToplevel): void {
        const ipc = toplevel?.lastIpcObject;
        if (usingLua && ipc?.address && ipc?.stableId) {
            // Quickshell hosts settings and shell dialogs in this process.
            // Closing such a window must never kill its hosting process.
            const safeAction = action === "force-quit" && Number(ipc.pid) === Quickshell.processId ? "close" : action;
            const request=`eval hyprstack_layouts.action(${JSON.stringify(safeAction)}, ${JSON.stringify(ipc.address)}, ${JSON.stringify(ipc.stableId)})`;
            if(action==="force-quit") extras.request(request,()=>root.refreshToplevels());
            else extras.message(request);
        }
    }

    function dispatch(request: string): void {
        Hyprland.dispatch(request);
    }

    function workspaceId(ws: var): int {
        if (!ws) return 1;
        if (!ws.name?.startsWith("hics-fullscreen-") && !ws.name?.startsWith("special:")) return ws.id;
        // layouts.workspace_id hashes UTF-8 bytes, not JS UTF-16 code units.
        const name = ws.name;
        const bytes = /[^\x00-\x7f]/.test(name)
            ? encodeURIComponent(name).replace(/%([0-9A-F]{2})/g, (_,hex) => String.fromCharCode(parseInt(hex,16)))
            : name;
        let value = 0;
        for (let i = 0; i < bytes.length; ++i)
            value = (value * 31 + bytes.charCodeAt(i)) % 2147483647;
        return -1 - value;
    }

    function workspaceBase(monitor: HyprlandMonitor): int {
        if (!perMonitorWorkspaces || !monitor)
            return 0;
        return workspaceBases[monitor.name] ?? Math.floor(((monitor.activeWorkspace?.id ?? 1) - 1) / workspaceCount) * workspaceCount;
    }

    function workspaceNumber(id: int, monitor: HyprlandMonitor): int {
        const slots = desktopSlots[monitor?.name] ?? {};
        for (const number in slots)
            if (slots[number] === id) return Number(number);
        return id >= 1000000 ? workspaceCount + 1 + (id - 1000000) : id - workspaceBase(monitor);
    }

    function workspaceTarget(number: int, monitor: HyprlandMonitor): int {
        return desktopSlots[monitor?.name]?.[number] ?? workspaceBase(monitor) + number;
    }

    function focusWorkspace(ws: var, monitor: HyprlandMonitor): void {
        const output = monitor ?? focusedMonitor;
        if (!output) return;
        if (usingLua && Number(ws) < 0) {
            extras.message(`eval hyprstack_layouts.focus_id(${Number(ws)}, hl.get_monitor(${JSON.stringify(output.name)}))`);
        } else if (usingLua && perMonitorWorkspaces && Number(ws) > 0) {
            extras.message(`eval hyprstack_layouts.focus_physical(${Number(ws)}, ${JSON.stringify(output.name)})`);
        } else {
            dispatch(usingLua ? `hl.dsp.focus({ workspace = ${luaJsonText(String(ws))} })` : `workspace ${ws}`);
        }
    }

    function stepWorkspace(direction: int, monitor: HyprlandMonitor): void {
        if (!monitor || !direction) return;
        if (usingLua) {
            extras.message(`eval hyprstack_layouts.step(${direction}, ${JSON.stringify(monitor.name)})`);
        } else if (direction > 0 || monitor.activeWorkspace?.id > 1) {
            focusWorkspace(`r${direction > 0 ? "+" : "-"}1`, monitor);
        }
    }

    function toggleSpecial(name: string): void {
        dispatch(usingLua ? `hl.dsp.workspace.toggle_special(${luaJsonText(name)})` : `togglespecialworkspace ${name}`);
    }

    function publicSpecials(): var {
        return workspaces.values.filter(w => w.name.startsWith("special:") && !w.name.startsWith("special:hyprstack-minimized-") && w.lastIpcObject?.windows > 0);
    }

    function cycleSpecialWorkspace(direction: string): void {
        if (!focusedMonitor) return;
        const openSpecials = publicSpecials();

        if (openSpecials.length === 0)
            return;

        const activeSpecial = focusedMonitor?.lastIpcObject?.specialWorkspace?.name ?? "";

        if (!activeSpecial) {
            if (lastSpecialWorkspace) {
                const workspace = openSpecials.find(w => w.name === lastSpecialWorkspace);
                if (workspace) {
                    focusWorkspace(lastSpecialWorkspace);
                    return;
                }
            }
            focusWorkspace(openSpecials[direction === "next" ? 0 : openSpecials.length - 1].name);
            return;
        }

        const currentIndex = openSpecials.findIndex(w => w.name === activeSpecial);
        let nextIndex = 0;

        if (currentIndex !== -1) {
            if (direction === "next")
                nextIndex = (currentIndex + 1) % openSpecials.length;
            else
                nextIndex = (currentIndex - 1 + openSpecials.length) % openSpecials.length;
        }

        focusWorkspace(openSpecials[nextIndex].name);
    }

    function monitorNames(): list<string> {
        return monitors.values.map(e => e.name);
    }

    function monitorFor(screen: ShellScreen): HyprlandMonitor {
        // Reading the model keeps callers reactive when a screen arrives before
        // its compositor monitor object during hotplug.
        return screen ? monitors.values.find(m => m.name === screen.name) ?? null : null;
    }

    function activeToplevelFor(screen: ShellScreen): HyprlandToplevel {
        const monitor = monitorFor(screen);
        const window = activeToplevel;
        return monitor && window?.lastIpcObject?.monitor === monitor.id && !isMinimized(window) ? window : null;
    }

    function trimWsName(name: string): string {
        return name.startsWith("special:") ? name.slice("special:".length) : name;
    }

    function homeId(t: HyprlandToplevel): int {
        const home = windowState(t).minimized?.workspace;
        if (typeof home === "string" && home.startsWith("name:special:"))
            return workspaceId({name: home.slice(5)});
        return Number(home) || workspaceId(t.workspace);
    }

    function toplevelsForWs(ws: int, ignoredTags = []): list<HyprlandToplevel> {
        return toplevels.values.filter(t => t.workspace && homeId(t) === ws && !isToplevelIgnored(t, ignoredTags));
    }

    function isToplevelIgnored(toplevel: HyprlandToplevel, ignoredTags = []): bool {
        const ipc = toplevel?.lastIpcObject;
        if (!ipc?.class || !ipc.mapped)
            return true;

        return ipc.tags?.some(tag => ignoredTags.includes(tag.replace(/\*$/, ""))) ?? false;
    }

    property var deviceBindingController
    function reloadDynamicConfs(): void {
        if (!extras) return;
        if (!deviceBindingController) deviceBindingController = KeyboardStateBindings.create();
        deviceBindingController.update(extras, usingLua);
    }

    function refreshToplevels(): void {
        Hyprland.refreshToplevels();
        // Quickshell drops refresh requests while its previous query is in flight.
        // Read once more after the event burst so an older reply cannot leave the
        // bar visible over a window that has just entered native fullscreen.
        trailingToplevelRefresh.restart();
    }

    Timer {
        id: trailingToplevelRefresh
        interval: 60
        onTriggered: Hyprland.refreshToplevels()
    }

    onUsingLuaChanged: reloadDynamicConfs()
    Component.onCompleted: reloadDynamicConfs()

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            const n = event.name;
            if (n==="activewindowv2" || n==="activewindow") {
                root.focusObserved=true;
                root.initialFocus="";
            }
            if (n === "hics_wallpaper") {
                const data = event.data;
                const state = Object.assign({}, root.wallpaperCovered);
                state[data.slice(2)] = data.startsWith("1,");
                root.wallpaperCovered = state;
                return;
            }
            if (n === "hics_titlebar_menu") {
                try { root.titlebarMenuRequested(JSON.parse(event.data)); } catch (error) { console.warn("Invalid titlebar menu event"); }
                return;
            }
            if (n.endsWith("v2"))
                return;

            if (n === "configreloaded") {
                root.configReloaded();
                root.reloadDynamicConfs();
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
                root.refreshToplevels();
            } else if (["workspace", "moveworkspace", "activespecial", "focusedmon"].includes(n)) {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
            } else if (["openwindow", "closewindow", "movewindow"].includes(n)) {
                root.refreshToplevels();
                Hyprland.refreshWorkspaces();
            } else if (n === "hics_workarea" || n.includes("mon")) {
                Hyprland.refreshMonitors();
            } else if (n.includes("workspace")) {
                Hyprland.refreshWorkspaces();
            } else if (n.includes("window") || n.includes("group") || ["pin", "fullscreen", "changefloatingmode", "minimize"].includes(n)) {
                root.refreshToplevels();
            }
        }

        target: Hyprland
    }

    Connections {
        function onLastIpcObjectChanged(): void {
            const specialName = root.focusedMonitor?.lastIpcObject?.specialWorkspace?.name;

            if (specialName?.startsWith("special:") && !specialName.startsWith("special:hyprstack-minimized-")) {
                root.lastSpecialWorkspace = specialName;
            }
        }

        target: root.focusedMonitor
    }

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hics-layouts-${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const state = root.stateObject(text());
            if (!state) return;
            root.desktopOrders = state.desktopOrders ?? {};
            root.desktopSlots = state.desktopSlots ?? {};
            root.windowStates = state.windows ?? {};
        }
    }

    FileView {
        path: `${Paths.config}/layouts.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const state = root.stateObject(text());
            if (!state) return;
            root.layoutMode = ["tiling","scrolling","stacking","canvas"].includes(state.mode ?? state.default_mode) ? (state.mode ?? state.default_mode) : "scrolling";
            root.switcherCurrentWorkspace = state.switcherCurrentWorkspace === true;
        }
    }

    FileView {
        path: `${Paths.config}/workspaces.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const state = root.stateObject(text());
            if (!state) return;
            root.perMonitorWorkspaces = state.per_monitor === true;
            const count = Number(state.count ?? 10);
            root.workspaceCount = Number.isFinite(count) && count <= 2147483647 ? Math.max(1, Math.floor(count)) : 10;
            root.workspaceBases = state.monitor_bases ?? {};
        }
    }

    FileView {
        id: kbLayoutFile

        path: root.xkbRulesPath
        onLoaded: root.kbMap = KeyboardLayouts.parseRules(text())
    }

    IpcHandler {
        function refreshDevices(): void {
            extras.refreshDevices();
        }

        function cycleSpecialWorkspace(direction: string): void {
            root.cycleSpecialWorkspace(direction);
        }

        function listSpecialWorkspaces(): string {
            return root.publicSpecials().map(w => w.name).join("\n");
        }

        function toggleLayoutAll(): void {
            const modes = ["tiling", "scrolling", "stacking", "canvas"];
            LayoutModes.select(modes[(modes.indexOf(root.layoutMode) + 1) % modes.length]);
        }

        target: "hypr"
    }

    CustomShortcut {

        name: "refreshDevices"
        description: "Reload devices"
        onPressed: extras.refreshDevices()
        onReleased: extras.refreshDevices()
    }

    HyprExtras {
        id: extras

        usingLua: Hyprland.usingLua
    }
}
