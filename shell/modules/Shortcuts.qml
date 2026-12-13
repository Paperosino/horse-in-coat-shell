import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack
import Hyprstack.Services
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Hypr.focusedWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: {if(!Onboarding.running)WindowFactory.create();}
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onReleased: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            const open = !screenState.dashboard;
            if (open) screenState.launcher = false;
            ShellState.componentsForActive().interactionWrapper.dashboardHoverBlocked = !open;
            screenState.dashboard = open;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "controlCenter"
        description: "Toggle control center"
        onPressed: {
            if (!Onboarding.running && !root.hasFullscreen)
                ShellState.forActive()?.toggleControlCenter();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboard"
        description: "Toggle clipboard history"
        onPressed: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (screenState)
                ShellState.toggleClipboard(screenState);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {name:"clipboardPasteLatest";description:"Paste latest clipboard entry";onPressed:{if(!Onboarding.running)ClipboardHistory.pasteLatest();}}

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboardDelete"
        description: "Delete latest clipboard entry"
        onPressed: {
            if (Onboarding.running) return;
            const entries=Clipboard.entries.filter(e=>!e.pinned).sort((a,b)=>b.timestamp-a.timestamp);
            if(entries.length)Clipboard.deleteEntry(entries[0]);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: {
            if (Onboarding.running) return;
            // A chord can lose its release when a layer surface takes focus.
            // Open on the compositor's press, before requesting keyboard focus.
            if (!root.hasFullscreen || Overview.active) {
                const screenState = Overview.active ? ShellState.forScreen(Overview.screen) : ShellState.forActive();
                if (screenState)
                    ShellState.setLauncher(screenState, !screenState.launcher);
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: {if(!Onboarding.running)root.launcherInterrupted = true;}
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            ShellState.setNotificationCenter(screenState, !screenState.sidebar);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (Onboarding.running) return;
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (Onboarding.running) return;
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && !(Overview.active && drawer==="launcher") && ["launcher", "session", "controlCenter", "dashboard"].includes(drawer))
                    return;
                const screenState = ShellState.forActive();
                if (drawer === "launcher")
                    ShellState.setLauncher(screenState, !screenState.launcher);
                else if (drawer === "controlCenter")
                    screenState.toggleControlCenter();
                else if (drawer === "clipboard")
                    ShellState.toggleClipboard(screenState);
                else
                    screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (drawer==="controlCenter") return screenState.controlCenter && screenState.session ? "1" : "0";
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        function page(id: string): void { if (PageRegistry.indexOf(id) >= 0) WindowFactory.openPage(id); }

        target: "nexus"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    LoggingCategory {
        id: lc

        name: "hyprstack.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
