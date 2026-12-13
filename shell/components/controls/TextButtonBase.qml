import QtQuick
import Hyprstack.Config
import qs.components
import qs.services

ButtonBase {
    id: root

    property alias text: labelObject.text
    readonly property alias textLabel: labelObject

    horizontalPadding: Tokens.padding.medium
    verticalPadding: Tokens.padding.small

    activeColour: type === TextButtonBase.Filled ? Colours.palette.m3primary : Colours.palette.m3secondary
    inactiveColour: {
        if (!isToggle && type === TextButtonBase.Filled)
            return Colours.palette.m3primary;
        return type === TextButtonBase.Filled ? Colours.tPalette.m3surfaceContainer : Colours.palette.m3secondaryContainer;
    }
    activeOnColour: {
        if (type === TextButtonBase.Text)
            return Colours.palette.m3primary;
        return type === TextButtonBase.Filled ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondary;
    }
    inactiveOnColour: {
        if (!isToggle && type === TextButtonBase.Filled)
            return Colours.palette.m3onPrimary;
        if (type === TextButtonBase.Text)
            return Colours.palette.m3primary;
        return type === TextButtonBase.Filled ? Colours.palette.m3onSurface : Colours.palette.m3onSecondaryContainer;
    }

    implicitWidth: labelObject.implicitWidth + horizontalPadding * 2
    implicitHeight: labelObject.implicitHeight + verticalPadding * 2

    StyledText {
        id: labelObject

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: root.horizontalPadding
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        color: root.onColour
        font: root.font
    }
}
