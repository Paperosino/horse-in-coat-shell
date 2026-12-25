import QtQuick
import Quickshell.Services.SystemTray
import Quickshell

QtObject {
    required property ShellScreen screen
    property string currentName
    property bool hasCurrent
    property SystemTrayItem trayTarget
    property Item taskButton
    // The originating network list is unloaded as the prompt opens.
    property var pendingNetwork: null
    onHasCurrentChanged: if (!hasCurrent) pendingNetwork = null
    onCurrentNameChanged: if (currentName !== "wirelesspassword") pendingNetwork = null

    signal detachRequested(mode: string)
}
