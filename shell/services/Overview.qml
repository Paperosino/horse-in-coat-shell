pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.components.misc
import qs.services
import Hyprstack.Config
import Hyprstack.I18n
import "OverviewLayout.js" as Layout

Singleton {
    id: root

    property bool active: false
    readonly property bool launcherOpen: active && !!screen && !!ShellState.forScreen(screen)?.launcher
    onLauncherOpenChanged: if (active && nativeStarted) applyScene()
    property bool nativeStarted: false
    property string monitorName: ""
    property string selectedAddress: ""
    property int selectedWorkspace: 1
    property real preferredX: -1
    onSelectedWorkspaceChanged: preferredX = -1
    // Scoped to one overview session. Never keep window objects alive.
    property var rememberedWindows: new Map()
    property int originalWorkspace: 1
    property var snapshot: ({windows: [], workspaces: []})
    property string error: ""
    property int generation: 0
    readonly property bool stacking: snapshot.mode === "stacking"
    readonly property var screen: Screens.screens.find(s => s.name === monitorName) ?? null
    // Output geometry may change without a workspace or monitor hotplug event.
    readonly property rect outputGeometry: active && screen
        ? Qt.rect(screen.x, screen.y, screen.width, screen.height) : Qt.rect(0, 0, 0, 0)
    onOutputGeometryChanged: {
        if (active && screen && outputGeometry.width > 0 && outputGeometry.height > 0) {
            preferredX = -1;
            if (!refreshDelay.running) refreshDelay.start();
        }
    }
    readonly property var strip: Layout.desktopStrip(snapshot, screen?.width ?? 1280, screen?.height ?? 720, selectedWorkspace)
    readonly property var layout: stacking
        ? Layout.stacking(snapshot, screen?.width ?? 1280, screen?.height ?? 720, selectedWorkspace, strip.bottom)
        : Layout.scrolling(snapshot, screen?.width ?? 1280, screen?.height ?? 720, selectedAddress, selectedWorkspace, strip.bottom)
    readonly property var frames: layout.frames
    readonly property var rows: layout.rows
    readonly property var selected: snapshot.windows?.find(w => w.address === selectedAddress) ?? null

    function toggle(): void {
        if (Hypr.layoutMode === "canvas") { Hypr.extras.message('eval hyprstack_layouts.canvas_action("overview")'); return; }
        if (active) {
            close(true);
            return;
        }
        const monitor = Hypr.focusedMonitor;
        if (!monitor)
            return;
        monitorName = monitor.name;
        selectedAddress = Hypr.activeToplevel?.lastIpcObject.address ?? "";
        selectedWorkspace = originalWorkspace = Hypr.workspaceId(monitor.activeWorkspace);
        generation++;
        failedQueries = 0;
        snapshot = {mode: Hypr.layoutMode, windows: [], workspaces: [], width: screen?.width ?? 1280, height: screen?.height ?? 720};
        nativeStarted = false;
        error = "";
        ShellState.closeDrawers();
        active = true;
        Hypr.extras.message("eval hyprstack_layouts.set_overview(true)");
        refresh();
    }

    property bool refreshPending: false
    property bool queryRunning:false
    property int failedQueries: 0

    function refresh(): void {
        if (!active)
            return;
        // An immediate pointer/config request also covers queued geometry events.
        refreshDelay.stop();
        if (queryRunning) {
            refreshPending = true;
            return;
        }
        refreshPending = false;
        queryRunning = true;
        const requestedGeneration = generation;
        Hypr.extras.request(`j/repl return hyprstack_layouts.overview_snapshot(${Hypr.luaJsonText(monitorName)})`, (success,text) => {
            queryRunning = false;
            if (!active || requestedGeneration !== generation) { if (active) refresh(); return; }
            // The IPC peer can disconnect after writing only part of its JSON.
            // Keep the last complete scene during the bounded transport retry.
            let state = null;
            if (success && text) {
                try { state = JSON.parse(text); }
                catch (e) { state = null; }
            }
            if (!state || typeof state !== "object" || Array.isArray(state)) {
                error = success ? "Invalid overview snapshot" : "Overview request failed";
                if (++failedQueries < 3) refreshDelay.restart();
                else close(false);
                return;
            }
            failedQueries = 0;
            acceptSnapshot(state);
        });
    }

    property string lastScenePayload: ""
    property var windowCache: null
    function applyScene(): void {
        if (!active || !snapshot.monitor)
            return;
        windowCache = Layout.sceneWindows(windowCache, snapshot.windows, layout, strip.previews);
        const palette = Colours.palette;
        const rgb = c => [c.r, c.g, c.b];
        const scene = {dragMs: LayoutModes.config.overviewDragMs ?? 35, motionMs: LayoutModes.config.overviewMotionMs ?? 320, monitor: monitorName, mode: snapshot.mode, selected: selectedAddress,
            workspace: selectedWorkspace, originalWorkspace: originalWorkspace,
            camera: layout.camera ?? {zoom: 1, x: 0, y: 0}, originCamera: layout.originCamera ?? {zoom: 1, x: 0, y: 0},
            launcherOpen: launcherOpen, openLabel: Tr.tr("Open workspace"), removeLabel: Tr.tr("Remove workspace"),
            desktops: strip.cards, addButton: strip.addButton, reducedMotion: GlobalConfig.appearance.reducedMotion,
            worldRows: layout.worldRows ?? [], colour: rgb(palette.m3primary),
            surface: rgb(palette.m3surfaceContainer), ink: rgb(palette.m3onSurface),
            highlight: rgb(palette.m3surfaceContainerHighest), outline: rgb(palette.m3outlineVariant),
            danger: rgb(palette.m3error), wallpaper: Wallpapers.current,
            windows: windowCache.items};
        const payload = JSON.stringify(scene);
        if (nativeStarted && payload === lastScenePayload) return;
        lastScenePayload = payload;
        Hypr.extras.message(`eval hyprstack_layouts.overview_scene("show", ${Hypr.luaJsonText(payload)})`);
        nativeStarted = true;
    }

    function close(activateSelection: bool): void {
        if (!active)
            return;
        // Activate behind the still-rendered overview, then zoom into the new
        // native viewport. There is no intermediate return to the old desktop.
        const activate = activateSelection
            ? `hyprstack_layouts.overview_activate(${JSON.stringify(selectedAddress)}, ${JSON.stringify(selected?.identity ?? "")}, ${selectedWorkspace}, ${JSON.stringify(monitorName)}); ` : "";
        Hypr.extras.message(`eval ${activate}hyprstack_layouts.overview_scene("close", ${activateSelection}); hyprstack_layouts.set_overview(false)`);
        // Closing the launcher changes launcherOpen synchronously. Do not send
        // a new "show" after the native close command.
        nativeStarted = false;
        refreshDelay.stop();
        refreshPending = false;
        if (launcherOpen) ShellState.setLauncher(ShellState.forScreen(screen),false);
        active = false;
        preferredX = -1;
        rememberedWindows.clear();
        lastScenePayload = "";
        windowCache = null;
        snapshot = {windows: [], workspaces: []};
        selectedAddress = "";
    }

    function rememberBeforeLeaving(destination: int): void {
        if (destination !== selectedWorkspace && selected?.identity && selected.workspace === selectedWorkspace)
            rememberedWindows.set(selectedWorkspace, selected.identity);
    }

    function rememberedAddress(workspace: int): string {
        const saved = rememberedWindows.get(workspace);
        if (!saved) return "";
        return snapshot.windows.find(w => w.workspace === workspace && w.identity === saved)?.address ?? "";
    }

    function navigate(direction: string): void {
        if (!active)
            return;
        if (stacking && (direction === "UP" || direction === "DOWN")) {
            if (preferredX < 0) {
                const frame = frames.find(f => f.address === selectedAddress);
                if (frame) preferredX = frame.x + frame.width / 2;
            }
        } else preferredX = -1;
        const next = Layout.navigate(snapshot, selectedAddress, selectedWorkspace, direction, frames,
            preferredX >= 0 ? preferredX : undefined);
        if (next.workspace === selectedWorkspace && next.address === selectedAddress) return;
        rememberBeforeLeaving(next.workspace);
        const saved = next.workspace !== selectedWorkspace ? rememberedAddress(next.workspace) : "";
        selectedAddress = saved || next.address;
        selectedWorkspace = next.workspace;
        applyScene();
    }

    function select(address: string): void {
        const window = snapshot.windows?.find(w => w.address === address);
        if (!active || !window)
            return;
        preferredX = -1;
        rememberBeforeLeaving(window.workspace);
        selectedAddress = address;
        selectedWorkspace = window.workspace;
        applyScene();
    }

    function selectWorkspace(workspace: int): void {
        rememberBeforeLeaving(workspace);
        if (workspace !== selectedWorkspace || selected?.workspace !== workspace) {
            selectedWorkspace = workspace;
            selectedAddress = rememberedAddress(workspace) || snapshot.windows.find(w => w.workspace === workspace)?.address || "";
        }
        applyScene();
    }

    function cycle(backwards: bool): void {
        if (!active) return;
        const address = Layout.cycle(snapshot, selectedAddress, selectedWorkspace, backwards);
        if (address && address !== selectedAddress) select(address);
    }

    function closeSelected(): void {
        if (!active || !selected)
            return;
        Hypr.extras.message(`eval hyprstack_layouts.overview_close(${JSON.stringify(selectedAddress)}, ${JSON.stringify(selected.identity)}, ${JSON.stringify(monitorName)})`);
    }

    function handleDragDrop(input: var): void {
        const source = input.source;
        const target = input.target ?? "";
        const ws = input.workspace;
        Hypr.extras.message(`eval if hyprstack_layouts and hyprstack_layouts.overview_drag_drop then hyprstack_layouts.overview_drag_drop(${JSON.stringify(source)}, ${JSON.stringify(target)}, ${JSON.stringify(ws)}, ${JSON.stringify(monitorName)}) end`);
        refresh();
    }

    Component.onCompleted: Hypr.extras.message('eval hyprstack_layouts.overview_scene("reset"); hyprstack_layouts.set_overview(false)')
    onScreenChanged: if (active && !screen) close(false)

    function acceptSnapshot(state: var): void {
                try {
                    if (!state.monitor || (root.nativeStarted && !state.renderer?.active)) {
                        root.close(false);
                        return;
                    }
                    // Lua represents empty arrays as objects.
                    state.windows = Array.isArray(state.windows) ? state.windows : [];
                    state.workspaces = Array.isArray(state.workspaces) ? state.workspaces : [];
                    if (!root.nativeStarted)
                        root.selectedWorkspace = root.originalWorkspace = state.workspace;
                    const previousDesktops = root.snapshot.workspaces ?? [];
                    const previous = root.snapshot.windows ?? [];
                    if (root.rememberedWindows.size) {
                        const retained = new Map();
                        for (const w of state.windows)
                            if (w.identity && root.rememberedWindows.get(w.workspace) === w.identity)
                                retained.set(w.workspace, w.identity);
                        if (retained.size !== root.rememberedWindows.size)
                            root.rememberedWindows = retained;
                    }
                    root.snapshot = state;
                    const ids = root.stacking ? state.workspaces : Layout.workspaceIds(state);
                    const destination = Layout.survivingDesktop(previousDesktops, ids, root.selectedWorkspace, state.workspace);
                    if (destination !== root.selectedWorkspace) {
                        root.selectedWorkspace = destination;
                        root.selectedAddress = root.rememberedAddress(destination);
                    }
                    const previousIndex = previous.findIndex(w => w.address === root.selectedAddress);
                    const current = root.selected;
                    if (!current || current.workspace !== root.selectedWorkspace || (previousIndex >= 0 &&
                            current.identity !== previous[previousIndex].identity)) {
                        const local = state.windows.filter(w => w.workspace === root.selectedWorkspace);
                        const live = new Map(local.map(w => [w.address, w.identity]));
                        const neighbours = previous.slice(previousIndex + 1).concat(previous.slice(0, Math.max(0, previousIndex)).reverse());
                        const next = neighbours.find(w => w.workspace === root.selectedWorkspace && live.has(w.address) && live.get(w.address) === w.identity);
                        root.selectedAddress = next?.address ?? local[0]?.address ?? "";
                    }
                    root.error = "";
                    if (state.input?.action) {
                        if (state.input.action === "accept") {
                            if (!Layout.acceptsClick(state, previous)) {
                                root.applyScene();
                                return;
                            }
                            root.selectedAddress = state.input.address ?? "";
                            root.selectedWorkspace = state.input.workspace ?? root.selectedWorkspace;
                            root.applyScene();
                            root.close(true);
                        } else if (state.input.action === "add" || state.input.action === "reorder") {
                            if (state.input.action === "add" && state.input.workspace)
                                root.selectWorkspace(state.input.workspace);
                            else root.applyScene();
                        } else if (state.input.action === "remove") {
                            if (state.input.applied) {
                                if (root.originalWorkspace === state.input.source)
                                    root.originalWorkspace = state.input.target;
                                root.selectWorkspace(state.input.target);
                            } else root.applyScene();
                        } else if (state.input.action === "drag_drop") {
                            // A drop changes the window's location, never the overview camera.
                            // Selection has already been reconciled against the source desktop.
                            root.applyScene();
                        } else root.close(false);
                    } else root.applyScene();
                } catch (e) {
                    root.error = String(e);
                    console.warn("Invalid overview snapshot", e.name);
                    root.close(false);
                } finally {
                    if (root.refreshPending) {
                        root.refreshPending = false;
                        root.refresh();
                    }
                }
    }

    // Retain crash recovery without polling window snapshots or spawning hyprctl.
    Timer {interval:750;repeat:true;running:root.active;onTriggered:Hypr.extras.message('eval hyprstack_layouts.overview_scene("heartbeat")')}
    Timer {id:refreshDelay;interval:35;onTriggered:root.refresh()}

    Connections {
        target: Hypr
        function onConfigReloaded(): void { root.refresh(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            // A stream of title events must not postpone updates indefinitely.
            if (root.active && !refreshDelay.running && ["activespecial","activespecialv2","openwindow","closewindow","movewindow","movewindowv2","changefloatingmode","fullscreen","windowtitle","windowtitlev2","workspace","workspacev2","monitoradded","monitorremoved"].includes(event.name))
                refreshDelay.restart();
        }
    }

    CustomShortcut { name: "overview"; description: "Toggle window overview"; onPressed: root.toggle() }
    CustomShortcut { name: "overviewOpen"; description: "Open window overview"; onPressed: if (!root.active) root.toggle() }
    CustomShortcut { name: "overviewH"; description: "Overview left"; onPressed: root.navigate("H") }
    CustomShortcut { name: "overviewJ"; description: "Overview down"; onPressed: root.navigate("J") }
    CustomShortcut { name: "overviewK"; description: "Overview up"; onPressed: root.navigate("K") }
    CustomShortcut { name: "overviewL"; description: "Overview right"; onPressed: root.navigate("L") }
    CustomShortcut { name: "overviewRowUp"; description: "Previous window row in overview"; onPressed: root.navigate("UP") }
    CustomShortcut { name: "overviewRowDown"; description: "Next window row in overview"; onPressed: root.navigate("DOWN") }
    CustomShortcut { name: "overviewFirst"; description: "First window on desktop"; onPressed: root.navigate("HOME") }
    CustomShortcut { name: "overviewLast"; description: "Last window on desktop"; onPressed: root.navigate("END") }
    CustomShortcut { name: "overviewPreviousDesktop"; description: "Previous desktop in overview"; onPressed: root.navigate("K") }
    CustomShortcut { name: "overviewNextDesktop"; description: "Next desktop in overview"; onPressed: root.navigate("J") }
    CustomShortcut { name: "overviewCancel"; description: "Cancel overview"; onPressed: root.close(false) }
    CustomShortcut { name: "overviewAccept"; description: "Activate overview selection"; onPressed: root.close(true) }
    CustomShortcut { name: "overviewCycle"; description: "Next overview window"; onPressed: root.cycle(false) }
    CustomShortcut { name: "overviewBackcycle"; description: "Previous overview window"; onPressed: root.cycle(true) }
    CustomShortcut { name: "overviewClose"; description: "Close selected overview window"; onPressed: root.closeSelected() }
    CustomShortcut { name: "overviewPointer"; description: "Overview pointer selection"; onPressed: root.refresh() }

    IpcHandler {
        target: "overview"
        function toggle(): void { root.toggle(); }
        function close(): void { root.close(false); }
        function navigate(direction: string): void { root.navigate(direction.toUpperCase()); }
        function activate(): void { root.close(true); }
        function closeSelected(): void { root.closeSelected(); }
        function state(): string {
            return JSON.stringify({active: root.active, monitor: root.monitorName,
                mode: root.snapshot.mode, selected: root.selectedAddress, workspace: root.selectedWorkspace,
                error: root.error, frames: root.frames, rows: root.rows, windows: root.snapshot.windows,
                renderer: root.snapshot.renderer ?? {active: false}});
        }
    }
}
