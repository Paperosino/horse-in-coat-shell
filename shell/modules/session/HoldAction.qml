pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

StyledRect {
    id: root
    required property string icon
    required property string label
    property color ink: activeFocus ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
    signal confirmed()
    property int keyHeld: 0
    property real progress: 0
    property bool holding: visible && enabled && activeFocus &&
        (keyHeld !== 0 || (pointer.pressed && pointer.containsMouse))
    Accessible.role: Accessible.Button
    Accessible.name: label
    activeFocusOnTab: true
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: body.implicitHeight + Tokens.padding.small * 2
    color: activeFocus ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
    radius: holding ? Tokens.rounding.medium : Tokens.rounding.large
    transform: ButtonPress { input: pointer; down: root.holding }
    border.color: Colours.palette.m3primary
    border.width: activeFocus ? 2 * Tokens.scale : 0
    Behavior on radius { Anim { type: Anim.FastSpatial } }
    onActiveFocusChanged: if (!activeFocus) keyHeld=0
    onHoldingChanged: {
        fill.stop();
        if (holding) {
            confirm.restart();
            progress=0;
            fill.to=1;
            fill.duration=800;
        } else {
            confirm.stop();
            fill.to=0;
            fill.duration=GlobalConfig.appearance.reducedMotion ? 0 : 220;
        }
        fill.start();
    }
    NumberAnimation {
        id: fill
        target: root
        property: "progress"
    }
    Timer {
        id:confirm
        interval:800
        onTriggered: if (root.holding) root.confirmed()
    }
    Rectangle {
        width: parent.width*root.progress
        height: parent.height
        radius: parent.radius
        color: Qt.alpha(Colours.palette.m3primary,0.26)
    }
    RowLayout {
        id: body
        spacing: Tokens.spacing.small
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 2 * Tokens.padding.small)
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text:root.icon; color:root.ink }
        StyledText {
            Layout.minimumWidth: 0
            Layout.fillWidth:true
            color:root.ink
            text:root.label
            font:Tokens.font.label.medium
            horizontalAlignment:Text.AlignHCenter
            wrapMode:Text.Wrap
        }
    }
    MouseArea {
        id:pointer
        anchors.fill:parent
        hoverEnabled:true
        onPressed: root.forceActiveFocus()
    }
    Keys.onPressed: event => {
        if (![Qt.Key_Space,Qt.Key_Return,Qt.Key_Enter].includes(event.key)) return;
        event.accepted=true;
        if (!event.isAutoRepeat && !keyHeld) keyHeld=event.key;
    }
    Keys.onReleased: event => {
        if (event.key!==keyHeld) return;
        event.accepted=true;
        if (!event.isAutoRepeat) keyHeld=0;
    }
}
