pragma Singleton

import QtQuick
import Quickshell
import Hyprstack
import qs.components
import qs.services

Singleton {
    property ShellRoot shellRoot
    property bool privateInput: false
    property bool hintsEnabled: false
    property bool audibleButtons: false
    signal buttonReleased()
    signal sessionUnlocked()
    signal batteryWarning()
    signal desktopTrashed()
    property bool greetingPending: Quickshell.env("HICS_FIRST_START") === "1"
    Timer { interval: 10000; running: ShellState.greetingPending; onTriggered: ShellState.greetingPending = false }

    signal launcherTool(string key)
    property ScreenState pendingScreen
    property string pendingTool:""
    readonly property var pendingPanels:pendingScreen ? componentsFor(pendingScreen.modelData)?.panels : null
    readonly property bool menuVisible:!!(pendingPanels?.session?.visible || pendingPanels?.launcher?.visible || pendingPanels?.dock?.listSurface?.visible)
    onMenuVisibleChanged:if(!menuVisible && pendingTool) Qt.callLater(finishLauncherTool)
    function runLauncherTool(state:ScreenState,key:string):void {
        if (!state || privateInput || Onboarding.running) return;
        pendingScreen=state;
        pendingTool=key;
        setLauncher(state,false);
        toolDeadline.restart();
        Qt.callLater(finishLauncherTool);
    }
    function finishLauncherTool():void {
        if (!pendingTool || menuVisible) return;
        const key=pendingTool;
        const allowed=pendingScreen && !pendingScreen.launcher && !privateInput && !Onboarding.running;
        pendingTool="";
        pendingScreen=null;
        toolDeadline.stop();
        if (allowed) launcherTool(key);
    }
    Timer {
        id:toolDeadline
        interval:3000
        onTriggered:{
            ShellState.pendingTool="";
            ShellState.pendingScreen=null;
        }
    }
    function setLauncher(state: ScreenState, open: bool): void {
        if (!state)
            return;
        for (const other of states.instances)
            if (other !== state)
                other.launcher = false;
        if (open) {
            state.dashboard = state.sidebar = state.session = state.clipboard = false;
            const components = componentsFor(state.modelData);
            if (components?.interactionWrapper)
                components.interactionWrapper.dashboardHoverBlocked = true;
            components?.panels?.popouts.close();
        }
        state.launcher = open;
    }

    function toggleClipboard(state: ScreenState): void {
        if (!state) return;
        Overview.close(false);
        const open = !state.clipboard;
        for (const other of states.instances)
            other.clipboard = false;
        if (open) {
            state.launcher = state.dashboard = state.sidebar = state.session = false;
            const components = componentsFor(state.modelData);
            components?.panels?.popouts.close();
            Clipboard.query = "";
            Clipboard.reload();
            state.clipboard = true;
        } else {
            state.clipboard = false;
        }
    }

    function closeDrawers(): void {
        for (const state of states.instances) {
            state.launcher = state.dashboard = state.sidebar = state.session = state.clipboard = false;
            componentsFor(state.modelData)?.panels?.popouts.close();
        }
    }

    function setNotificationCenter(state: ScreenState, open: bool): void {
        if (!state)
            return;
        for (const other of states.instances)
            other.sidebar = false;
        if (open) {
            state.launcher = state.dashboard = state.session = state.clipboard = false;
            const components = componentsFor(state.modelData);
            components?.panels?.popouts.close();
            state.sidebar = true;
            Notifs.markAllRead();
        }
    }

    function anySidebarOpen(): bool {
        return states.instances.some(s => s.sidebar);
    }

    function forScreen(screen: ShellScreen): ScreenState {
        for (const s of states.instances)
            if (s.modelData === screen)
                return s;
        return null;
    }

    function forActive(): ScreenState {
        const mon = Hypr.focusedMonitor;
        for (const s of states.instances)
            if (Hypr.monitorFor(s.modelData) === mon)
                return s;
        return null;
    }

    function componentsFor(screen: ShellScreen): Components {
        for (const c of components.instances)
            if (c.modelData === screen)
                return c;
        return null;
    }

    function componentsForActive(): Components {
        const mon = Hypr.focusedMonitor;
        for (const c of components.instances)
            if (Hypr.monitorFor(c.modelData) === mon)
                return c;
        return null;
    }

    Variants {
        id: states

        model: Screens.screens

        ScreenState {}
    }

    Variants {
        id: components

        model: Screens.screens

        Components {}
    }

    component Components: QtObject {
        required property ShellScreen modelData

        property var background
        property var rootWindow
        property var interactionWrapper
        property var bar
        property var panels
        property var overview

        // One task model per output, shared by the dock and task strips.
        readonly property bool needsTasks: !!panels && (DockConf.enabled || (Hypr.stacking
            && (bar?.content?.rowEntries?.some(item => item.entryId === "tasks")
                || ExtraPanels.panels.some(panel => panel.screen === modelData.name))))
        readonly property var taskInput: needsTasks ? Taskbar.inputs(modelData) : null
        property var taskModel: null
        onTaskInputChanged: {
            const next = Taskbar.reconcile(taskInput, taskModel);
            if (next !== taskModel) taskModel = next;
        }

        function find(name: string, rootItem: Item): var {
            return CUtils.findChild(rootItem ?? rootWindow?.contentItem, name);
        }

        function findAll(name: string, rootItem: Item): var {
            return CUtils.findChildren(rootItem ?? rootWindow?.contentItem, name);
        }

        function findMatching(pattern: string, rootItem: Item): var {
            return CUtils.findChildrenMatching(rootItem ?? rootWindow?.contentItem, pattern);
        }
    }

    component ComponentRef: QtObject {
        required property ShellScreen screen
        required property string slot
        required property var component

        readonly property QtObject target: ShellState.componentsFor(screen)

        onTargetChanged: {
            if (target)
                target[slot] = component;
        }
        Component.onDestruction: {
            if (target && target[slot] === component)
                target[slot] = null;
        }
    }
}
