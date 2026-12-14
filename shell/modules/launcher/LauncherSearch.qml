pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import qs.components.controls
import qs.services

SearchBar {
    id: root
    property Browser browser
    bg.color: Colours.palette.m3surfaceContainerHigh
    placeholderText: Tr.tr("Search apps · = calculate · ! run")
    clearIcon.anchors.rightMargin: Tokens.padding.medium + (more.visible ? more.width + Tokens.spacing.extraSmall : 0)

    IconButton {
        id: more
        objectName: "launcherResultActions"
        anchors.right: parent.right
        anchors.rightMargin: Tokens.padding.small
        anchors.verticalCenter: parent.verticalCenter
        visible: root.width > 290 * Tokens.scale && !!root.browser?.selectedResult
        type: IconButton.Tonal
        icon: root.browser?.choosing ? "arrow_back" : "more_horiz"
        Accessible.name: root.browser?.choosing ? Tr.tr("Back") : Tr.tr("Actions")
        hintText: Accessible.name + "  ·  Ctrl+K"
        onClicked: {
            root.browser.actionIndex = root.browser.choosing ? -1 : 0;
            root.forceActiveFocus();
        }
    }
}
