pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.services
import qs.components
import qs.components.controls
import qs.modules.nexus.common

ColumnLayout {
    id: root
    property string selected:"vitals"
    readonly property var labels: ({
        vitals:"System resources", switches:"Quick toggles", volume:"Volume",
        mixer:"Audio mixer", brightness:"Brightness", media:"Media", actions:"Session",
        cpu:"CPU", temperature:"Temperature", memory:"Memory", disk:"Disk", gpu:"GPU",
        network:"Network", battery:"Battery", graph:"Live graph", lock:"Lock",
        suspend:"Suspend", hibernate:"Hibernate", logout:"Log out", reboot:"Restart", shutdown:"Power off",
        wifi:"Wi-Fi", bluetooth:"Bluetooth", mic:"Microphone", settings:"Settings", gameMode:"Game mode",
        dnd:"Do not disturb", presentation:"Presentation mode", camera:"Camera", vpn:"VPN"
    })
    enabled:ControlLayout.ready
    StyledText {
        Layout.fillWidth:true
        wrapMode:Text.Wrap
        text:Tr.tr("Drag blocks to reorder. Select a block to edit its contents.")
    }
    ColumnLayout {
        id: preview
        Layout.fillWidth:true
        spacing:Tokens.spacing.small
        Repeater {
            model:ControlLayout.order
            StyledRect {
                id:tile
                required property string modelData
                required property int index
                Layout.fillWidth:true
                implicitHeight:row.implicitHeight+Tokens.padding.small
                radius:Tokens.rounding.medium
                z:drag.active ? 1 : 0
                color:root.selected===modelData ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                transform:Translate {y:drag.active ? drag.translation.y : 0}
                RowLayout {
                    id:row
                    anchors.fill:parent
                    anchors.margins:Tokens.padding.small
                    MaterialIcon {text:"drag_indicator"}
                    StyledText {
                        Layout.fillWidth:true
                        text:Tr.tr(root.labels[tile.modelData])
                        elide:Text.ElideRight
                        opacity:ControlLayout.shown(tile.modelData) ? 1 : 0.55
                    }
                    IconButton {
                        icon:ControlLayout.shown(tile.modelData) ? "visibility" : "visibility_off"
                        Accessible.name:Tr.tr(root.labels[tile.modelData])
                        onClicked:ControlLayout.flip(tile.modelData)
                    }
                }
                TapHandler {onTapped:root.selected=tile.modelData}
                DragHandler {
                    id:drag
                    target:null
                    xAxis.enabled:false
                    onActiveChanged: {
                        if (active) root.selected=tile.modelData;
                        else {
                            const target=tile.index+Math.round(translation.y/(tile.height+preview.spacing));
                            if (target!==tile.index) ControlLayout.move(tile.modelData,target);
                        }
                    }
                }
            }
        }
    }
    Repeater {
        model:ControlLayout.parts[root.selected] ?? []
        ToggleRow {
            required property string modelData
            text:Tr.tr(root.labels[modelData])
            checked:ControlLayout.shown(modelData)
            onToggled:ControlLayout.flip(modelData)
        }
    }
    GenericSettingRow {
        z:1
        spec:({type:"choice",label:"Position", choices:ControlLayout.locations.map((value,i)=>({
            value,label:["Right","Top left","Top center","Top right","Center"][i]}))})
        value:ControlLayout.position
        onEdited:value=>{ControlLayout.position=value;ControlLayout.save();}
    }
    StepperRow {
        label:Tr.tr("Edge gap")
        from:0;to:96;value:ControlLayout.gap
        onMoved:v=>{ControlLayout.gap=v;ControlLayout.save();}
    }
    RowButton {text:Tr.tr("Reset layout");icon:"restart_alt";onClicked:ControlLayout.reset()}
}
