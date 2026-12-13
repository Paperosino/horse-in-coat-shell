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
    implicitHeight: body.implicitHeight + Tokens.padding.large * 2
    color: activeFocus ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
    radius: holding ? Tokens.rounding.medium : Tokens.rounding.large
    scale: holding && !GlobalConfig.appearance.reducedMotion ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: GlobalConfig.appearance.reducedMotion ? 0 : 220; easing.type:Easing.OutBack; easing.overshoot:2.2 } }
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
    ColumnLayout {
        id: body
        anchors.centerIn: parent
        width: parent.width-Tokens.padding.medium
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text:root.icon }
        StyledText {
            Layout.fillWidth:true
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
