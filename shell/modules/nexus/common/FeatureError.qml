import Hyprstack.Config
import Hyprstack.I18n
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    property string error: ""

    property string displayedError: error
    property bool expanded: false
    readonly property string explanation: {
        if (displayedError.includes("org.blueman.Applet"))
            return Tr.tr("Bluetooth authentication is unavailable. Start Blueman and try again.");
        if (displayedError.includes("org.hics.System1") && (displayedError.includes("not provided") || displayedError.includes("ServiceUnknown")))
            return Tr.tr("System settings service is unavailable");
        if (displayedError.includes("org.hics.Desktop1"))
            return Tr.tr("The hics desktop service is unavailable. Check your session services.");
        if (displayedError === "Not connected to D-Bus server")
            return Tr.tr("Could not reach the system bus. System settings are unavailable.");
        if (displayedError === "Could not connect: No such file or directory")
            return Tr.tr("Could not reach the service. Check that it is running.");
        return "";
    }
    readonly property bool notice: displayedError === "Sign out and back in to load hics capture rules"
    readonly property color ink: notice ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
    onErrorChanged: {
        expanded = false;
        if (error.length) displayedError = error;
    }
    property real reveal: error.length > 0 ? 1 : 0
    Behavior on reveal { Anim { type: Anim.FastEffects } }
    Layout.fillWidth: true
    visible: reveal > 0
    clip: true
    implicitHeight: (row.implicitHeight + Tokens.padding.medium * 2) * reveal
    radius: Tokens.rounding.large
    color: notice ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
    border.width: Tokens.scale
    border.color: notice ? Colours.palette.m3outlineVariant : Colours.palette.m3error

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.medium
        opacity: root.reveal
        spacing: Tokens.spacing.medium

        MaterialIcon {
            text: root.notice ? "info" : "error"
            color: root.notice ? root.ink : Colours.palette.m3error
            fontStyle: Tokens.font.icon.medium
        }

        StyledText {
            Layout.fillWidth: true
            text: root.explanation ? root.explanation + (root.expanded ? "\n" + root.displayedError : "") : Tr.tr(root.displayedError)
            textFormat: Text.PlainText
            color: root.ink
            wrapMode: Text.Wrap
            font: Tokens.font.body.medium
            Accessible.role: root.notice ? Accessible.StaticText : Accessible.AlertMessage
        }
        IconButton {
            visible: !!root.explanation
            type: IconButton.Text
            icon: root.expanded ? "expand_less" : "expand_more"
            Accessible.name: Tr.tr("Technical details")
            onClicked: root.expanded = !root.expanded
        }
    }
}
