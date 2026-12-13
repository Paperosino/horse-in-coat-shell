pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import Hyprstack.Components
import Hyprstack.Services
import Hyprstack.I18n
import qs.components
import qs.services

Item {
    id: root
    required property bool showResources
    implicitWidth: 208 * Tokens.scale
    implicitHeight: 94 * Tokens.scale
    ServiceRef { service: root.showResources && root.visible && !ShellState.privateInput && !GameMode.effectsSuspended ? ControlVitals : null }
    function percent(value:var):string {
        return Number.isFinite(value) ? Math.round(value*100)+"%" : "—";
    }
    Column {
        anchors.centerIn:parent
        width:root.implicitWidth
        scale:Math.min(root.width/width,root.height/root.implicitHeight)
        spacing:Tokens.spacing.small
        StyledText {
            width:parent.width
            horizontalAlignment:Text.AlignHCenter
            elide:Text.ElideRight
            font:Tokens.font.body.medium
            color:Colours.palette.m3primary
            text:root.showResources ? Tr.tr("System resources") : Time.format("ddd, d MMMM")
        }
        StyledText {
            width:parent.width
            horizontalAlignment:Text.AlignHCenter
            font:Tokens.font.title.large
            fontSizeMode:Text.HorizontalFit
            text:root.showResources ? "CPU "+root.percent(ControlVitals.values.cpu)+"   RAM "+root.percent(ControlVitals.values.memory) : Time.timeStr
        }
    }
}
