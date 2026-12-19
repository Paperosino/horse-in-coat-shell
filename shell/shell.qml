//@ pragma AppId org.hics.Shell
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma IconTheme Adwaita

import "modules/configuration" as Configuration
import "modules/displays" as Displays
import "modules/extensions"
import "modules"
import "modules/drawers"
import "modules/background"
import "modules/areapicker"
import "modules/gamebar"
import "modules/lock"
import "modules/session" as SessionModule
import "modules/overview" as OverviewModule
import "modules/switcher" as SwitcherModule
import "modules/polkit" as PolkitModule
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack
import Hyprstack.Services
import Hyprstack.I18n
import qs.services

ShellRoot {
    id: root

    settings.watchFiles: false
    IpcHandler {
        target: "sessionHealth"
        function ready(): bool { return StartupPerformance.firstFrame; }
        function metrics(action:string): string { return JSON.stringify(StartupPerformance.metrics(action)); }
    }
    IpcHandler {
        target: "sessionControl"
        function transition(mode: string): bool {
            if (lockObject.transitioning || lockObject.lock.locked || !["on", "resume"].includes(mode)) return false;
            lockObject.transitioning = true;
            Qt.exit(mode === "on" ? 75 : 76);
            return true;
        }
    }

    Component.onCompleted: AnimationClock.activate()

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
    }

    GSFLoader {}
    ServiceLoader {}
    NightLight {
        settings: DesktopFeedback.night.enabled ? DesktopFeedback.night : ({paused:true})
        onFailedChanged: if (failed) Notifs.lastError = Tr.tr("Night light failed to start. Check hyprsunset.")
    }
    Loader {
        active: DesktopFeedback.sounds.enabled
        sourceComponent: InterfaceSounds { options: DesktopFeedback.sounds }
    }
    PluginHost {}
    Displays.Confirmation {}
    Configuration.Confirmation {}
    Loader {
        active: Onboarding.running
        source: active ? Qt.resolvedUrl("modules/TourContent.qml") : ""
    }
    PolkitModule.Polkit { id: authentication }

    Background {}
    Chalk { blocked:lockObject.lock.locked || authentication.active || Onboarding.running }
    Drawers {}
    AreaPicker {id:areaPicker}
    Connections {
        target:ShellState
        function onLauncherTool(key:string):void {
            if (lockObject.lock.locked || authentication.active || Onboarding.running) return;
            switch(key) {
            case "region":case "freeze":areaPicker.openPicker(key==="freeze",false,false);break;
            case "circle":case "qr":case "ocr":areaPicker.openPicker(true,true,true,key);break;
            case "record":case "audio":
                Recorder.start(key === "audio" ? ["-s"] : []); break;
            case "area":case "areaAudio":
                areaPicker.recordArea(key === "areaAudio");
                break;
            case "stop":if(Recorder.busy)Recorder.stop();break;
            case "pause":Recorder.togglePause();break;
            }
        }
    }
    GameBar {blocked:lockObject.lock.locked || authentication.active || Onboarding.running; selecting:areaPicker.selecting}
    Connections {
        target: lockObject.lock
        function onLockedChanged(): void {
            if (!lockObject.lock.locked) Qt.callLater(ShellState.sessionUnlocked);
        }
    }
    Lock {
        id: lockObject
    }

    Binding {
        target: ShellState
        property: "privateInput"
        value: lockObject.lock.locked || authentication.active
    }
    WorkspaceServices {locked:lockObject.lock.locked}
    SessionModule.LogoutFlow { locked: lockObject.lock.locked }
    Shortcuts {}
    ShortcutHelp { authenticationActive: authentication.active || lockObject.lock.locked }
    OverviewModule.OverviewWindows {}
    SwitcherModule.WindowSwitcher {}
    SwitcherModule.SnapAssist { blocked: lockObject.lock.locked || authentication.active || Onboarding.running }
    BatteryMonitor {}
    IdleMonitors {
        lock: lockObject
    }
}
