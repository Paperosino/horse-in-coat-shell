import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

Item {
    id: root

    required property ScreenState screenState

    implicitWidth: icon.implicitHeight + Tokens.padding.small
    implicitHeight: icon.implicitHeight

    transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
    StateLayer {
        id: pressArea1
        // Cursed workaround to make the height larger than the parent
        anchors.fill: undefined
        anchors.centerIn: parent
        implicitWidth: implicitHeight
        implicitHeight: icon.implicitHeight + Tokens.padding.small
        radius: Tokens.rounding.full
        Accessible.name:Tr.tr("Power")
        hintText:Tr.tr("Power · Right-click for quick actions · Middle-click for system load")
        acceptedButtons:Qt.LeftButton|Qt.RightButton
        keyboardFocusable:true
        onClicked: event=>{
            if(event?.button===Qt.RightButton){root.screenState.toggleControlCenter();return;}
            root.screenState.controlCenter=false;
            const manager=ShellState.componentsFor(root.screenState.modelData)?.rootWindow?.surfaceManager;
            if (manager) manager.fromTrigger("session",root);
            else root.screenState.session=!root.screenState.session;
        }
    }

    TapHandler {
        acceptedButtons:Qt.MiddleButton
        onTapped:root.screenState.toggleControlCenter(true)
    }
    MaterialIcon {
        id: icon

        anchors.centerIn: parent

        text: "power_settings_new"
        color: Colours.palette.m3error
        fontStyle: Tokens.font.icon.builders.small.weight(Font.Bold).build()
    }
}
