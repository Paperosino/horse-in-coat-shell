pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.Services
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root
    required property bool running
    property bool expanded:false
    property var history: []
    property real phase: 1
    readonly property var sample: ControlVitals.values
    Layout.fillWidth: true
    ServiceRef { service: root.running ? ControlVitals : null }
    ServiceRef { service:root.running && root.expanded && ControlLayout.shown("network") ? NetworkUsage : null }
    ServiceRef { service:root.running && ControlLayout.shown("gpu") ? Gpu : null }
    Connections {
        target: ControlVitals
        enabled: root.running && ControlLayout.shown("graph")
        function onSampled() {
            if (!Number.isFinite(root.sample.cpu)) {root.history=[];return;}
            root.history=root.history.slice(-44).concat([root.sample.cpu]);
            if (GlobalConfig.appearance.reducedMotion) chart.requestPaint();
            else if(root.expanded)sweep.restart();
        }
    }
    NumberAnimation {
        id:sweep
        target:root
        property:"phase"
        from:0
        to:1
        duration:250
    }
    onRunningChanged: if (!running) { sweep.stop(); history=[]; }
    onExpandedChanged: if(expanded) chart.requestPaint()
    onPhaseChanged: if(expanded) chart.requestPaint()
    GridLayout {
        Layout.fillWidth:true
        columns:width>=540*Tokens.scale?4:width>=268*Tokens.scale?2:1
        columnSpacing:Tokens.spacing.small
        rowSpacing:Tokens.spacing.small
        uniformCellWidths:true
        Metric {key:"cpu"; label:"CPU"; reading:root.sample.cpu; tint:GlobalConfig.appearance.highContrast?ControlLayout.primary:Colours.palette.term9}
        Metric {key:"gpu"; label:"GPU"; reading:Gpu.temperatureAvailable?Gpu.temperature:undefined; percent:false;tint:ControlLayout.warm}
        Metric {key:"memory";label:Tr.tr("Memory");reading:root.sample.memory;tint:GlobalConfig.appearance.highContrast?ControlLayout.primary:Colours.palette.term4}
        Metric {key:"disk";label:Tr.tr("Disk");reading:root.sample.disk;tint:ControlLayout.positive}
    }
    Flow {
        Layout.fillWidth:true
        visible:root.expanded
        spacing:Tokens.spacing.large
        StyledText {
            visible:ControlLayout.shown("temperature") && Number.isFinite(root.sample.temperature)
            text:"CPU  "+Math.round(root.sample.temperature??0)+" °C"
        }
        StyledText {
            visible:ControlLayout.shown("network") && Number.isFinite(NetworkUsage.downloadSpeed)
            text:"↓ "+Units.formatBytes(NetworkUsage.downloadSpeed,true)+"  ↑ "+Units.formatBytes(NetworkUsage.uploadSpeed,true)
        }
        StyledText {
            visible:ControlLayout.shown("battery") && UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery
            text:Tr.tr("Battery")+"  "+Math.round(UPower.displayDevice.percentage*100)+"%"
        }
    }
    Canvas {
        id:chart
        Layout.fillWidth:true
        implicitHeight:52*Tokens.scale
        visible: root.expanded && ControlLayout.shown("graph") && root.history.length>1
        onPaint: {
            const c=getContext("2d");
            c.clearRect(0,0,width,height);
            c.strokeStyle=Colours.palette.m3primary;
            c.lineWidth=2*Tokens.scale;
            c.beginPath();
            const data=root.history;
            for (let i=0;i<data.length;i++) {
                const x=width*(1-(data.length-2-i+root.phase)/40);
                const y=2+(1-data[i])*(height-4);
                if (i===0) c.moveTo(x,y);
                else c.lineTo(x,y);
            }
            c.stroke();
        }
    }
    component Metric: StyledRect {
        id:metric
        required property string key
        required property string label
        required property var reading
        required property color tint
        property bool percent:true
        visible:ControlLayout.shown(key) && Number.isFinite(reading)
        Layout.fillWidth:true
        Layout.minimumWidth:0
        implicitHeight:Math.max(58*ControlLayout.unit*Tokens.scale,content.implicitHeight+2*Tokens.padding.small)
        color:ControlLayout.raised
        radius:Tokens.rounding.medium
        transform:ButtonPress {input:touch;down:touch.motionPressed}
        RowLayout {
            id:content
            anchors.fill:parent
            anchors.margins:Tokens.padding.small
            spacing:Tokens.spacing.small
            CircularProgress {
                implicitSize:Math.min(42*Tokens.scale,metric.width*0.29)
                strokeWidth:5*Tokens.scale
                value:Number.isFinite(metric.reading)?metric.reading*(metric.percent?1:0.01):0
                fgColour:metric.tint
                bgColour:Colours.palette.m3outlineVariant
                wavePaused:true
                hasEndIndicator:false
            }
            ColumnLayout {
                Layout.fillWidth:true
                spacing:0
                StyledText { Layout.fillWidth:true;elide:Text.ElideRight;text:metric.label;font:Tokens.font.label.large }
                StyledText {
                    text:metric.visible?Math.round(metric.reading*(metric.percent?100:1))+(metric.percent?"%":" °C"):""
                    color:Colours.light?Colours.palette.m3onSurface:metric.tint
                    font:Tokens.font.label.large
                }
            }
        }
        StateLayer {
            id:touch
            keyboardFocusable:true
            acceptedButtons:Qt.LeftButton|Qt.RightButton
            Accessible.name:metric.label
            hintText:Tr.tr("System resources")
            onClicked:root.expanded=!root.expanded
        }
    }
}
