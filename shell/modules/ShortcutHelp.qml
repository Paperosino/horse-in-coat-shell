pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.misc
import qs.services
import Hyprstack.Config
import Hyprstack.I18n

Scope {
    id: root
    property bool opened: false
    property bool authenticationActive: false
    onAuthenticationActiveChanged: if (authenticationActive) {
        opened = false;
        hintTimer.stop();
    }
    property string hint: ""
    Timer { id: hintTimer; interval: 1800 }
    readonly property var prefs: GlobalConfig.utilities.comfort
    readonly property bool casting: ShellState.hintsEnabled
    function syncHints():void {
        Hypr.extras.message("eval if hics_shortcuts and hics_shortcuts.syncHints then hics_shortcuts.syncHints() end")
    }
    Component.onCompleted:Qt.callLater(syncHints)
    property bool passwordField: false
    property bool authWindow: false
    readonly property bool hideHints: authenticationActive || ShellState.privateInput || authWindow || passwordField
    onHideHintsChanged: if (hideHints) {
        hintTimer.stop();
        hint="";
    }
    Process {
        running: root.casting
        command: ["hics-shortcut-privacy"]
        stdout: SplitParser {
            onRead: line => {
                if (root.casting && (line==="private" || line==="public"))
                    root.passwordField=line==="private";
            }
        }
    }
    Connections {
        target: Hypr
        function onConfigReloaded():void {
            ShellState.hintsEnabled=false;
            Qt.callLater(root.syncHints);
            hintTimer.stop();
        }
    }
    readonly property var hintScreen: Quickshell.screens.find(s=>s.name===Hypr.focusedMonitor?.name) ?? Quickshell.screens[0]
    Variants {
        model: hintTimer.running && !root.hideHints && root.hintScreen
            ? (root.prefs.hintAllOutputs ? Quickshell.screens : [root.hintScreen]) : []
        StyledWindow {
            required property var modelData
            name: "shortcut-hint"
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            implicitWidth: Math.min((screen?.width ?? 800) * 0.85, label.implicitWidth + 2 * Tokens.padding.extraLarge)
            implicitHeight: label.implicitHeight + 2 * Tokens.padding.large
            StyledRect {
                anchors.fill: parent
                radius: height / 2
                color: Colours.palette.m3primaryContainer
                StyledText {
                    id: label
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - Tokens.padding.large)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: Colours.palette.m3onPrimaryContainer
                    font.family: Tokens.font.title.large.family
                    font.weight: Tokens.font.title.large.weight
                    font.pixelSize: Math.round(Tokens.font.title.large.pixelSize*Math.max(75,Math.min(200,root.prefs.hintTextPercent))/100)
                    text: root.hint
                }
            }
        }
    }
    property ShellScreen requestScreen
    function toggle(): void {
        if (authenticationActive) return;
        if (!opened) {
            requestScreen = Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0];
            Keybinds.reload();
        }
        opened = !opened;
    }
    CustomShortcut {
        name: "shortcutHelp"
        description: "Keyboard shortcuts"
        onPressed: root.toggle()
    }
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name==="custom" && event.data.startsWith("hics-hint-sync:")) {
                ShellState.hintsEnabled=event.data==="hics-hint-sync:on";
                return;
            }
            if (event.name === "custom" && event.data.startsWith("hics-hint:")) {
                const chord = event.data.slice(10, 106);
                if (chord==="on" || chord==="off") ShellState.hintsEnabled=chord==="on";
                if (root.hideHints) return;
                root.hint = chord === "on" || chord === "off"
                    ? Tr.tr("Show shortcut hints") + " · " + (chord === "on" ? Tr.tr("On") : Tr.tr("Off")) : chord;
                if (hintTimer.running) hintTimer.restart();
                else hintTimer.start();
            }
            if (event.name === "activewindow") {
                root.authWindow=/gcr-prompter|gcr-system-prompter|keyring[.]SystemPrompter|polkit-.*authentication/i.test(event.data);
                if (root.authWindow) root.opened=false;
            }
        }
    }
    LazyLoader {
        active: root.opened
        StyledWindow {
            id: panel
            name: "shortcut-help"
            Config.screen: screen?.name ?? ""
            Tokens.screen: screen?.name ?? ""
            screen: Quickshell.screens.includes(root.requestScreen) ? root.requestScreen : Quickshell.screens[0]
            implicitWidth: Math.min(920 * Tokens.scale, (screen?.width ?? 1000) - 48)
            implicitHeight: Math.min(760 * Tokens.scale, (screen?.height ?? 900) - 48)
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            onBackingWindowVisibleChanged: if (backingWindowVisible) Qt.callLater(() => contents.forceActiveFocus())
            StyledRect {
                id: contents
                anchors.fill: parent
                radius: Tokens.rounding.large
                color: Colours.palette.m3surface
                focus: true
                Keys.onEscapePressed: root.opened = false
                Loader {
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    property ShellScreen targetScreen: panel.screen
                    source: Qt.resolvedUrl("nexus/ShortcutHelpPage.qml")
                    onLoaded: item.targetScreen = targetScreen
                    onTargetScreenChanged: if (item) item.targetScreen = targetScreen
                }
                IconButton {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: Tokens.padding.medium
                    icon: "close"
                    onClicked: root.opened = false
                    Accessible.name: Tr.tr("Close")
                }
            }
        }
    }
}
