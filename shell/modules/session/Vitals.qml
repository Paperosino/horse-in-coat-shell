pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.Services
import Hyprstack.I18n
import qs.components
import qs.services

ColumnLayout {
    id: root
    required property bool running
    property var history: []
    property real phase: 1
    readonly property var sample: ControlVitals.values
    Layout.fillWidth: true
    ServiceRef { service: root.running ? ControlVitals : null }
    ServiceRef { service:root.running && ControlLayout.shown("network") ? NetworkUsage : null }
    ServiceRef { service:root.running && ControlLayout.shown("gpu") ? Gpu : null }
    Connections {
        target: ControlVitals
        enabled: root.running && ControlLayout.shown("graph")
        function onSampled() {
            if (!Number.isFinite(root.sample.cpu)) {root.history=[];return;}
            root.history=root.history.slice(-44).concat([root.sample.cpu]);
            if (GlobalConfig.appearance.reducedMotion) chart.requestPaint();
            else sweep.restart();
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
    onPhaseChanged: chart.requestPaint()
    GridLayout {
        Layout.fillWidth:true
        columns: Math.max(1,Math.floor(width/(142*Tokens.scale)))
        Metric {key:"cpu"; label:"CPU"; reading:root.sample.cpu}
        Metric {key:"temperature"; label:"CPU °C"; reading:root.sample.temperature; percent:false}
        Metric {key:"memory"; label:Tr.tr("Memory"); reading:root.sample.memory}
        Metric {key:"disk"; label:Tr.tr("Disk"); reading:root.sample.disk}
        Metric {key:"gpu"; label:"GPU °C"; reading:Gpu.temperatureAvailable ? Gpu.temperature : undefined; percent:false}
        StyledText {
            visible:ControlLayout.shown("network") && Number.isFinite(NetworkUsage.downloadSpeed)
            Layout.fillWidth:true
            font:Tokens.font.body.small
            text:"↓ "+Units.formatBytes(NetworkUsage.downloadSpeed,true)+"  ↑ "+Units.formatBytes(NetworkUsage.uploadSpeed,true)
            wrapMode:Text.Wrap
        }
        Metric {key:"battery"; label:Tr.tr("Battery"); reading:UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery ? UPower.displayDevice.percentage : undefined}
    }
    Canvas {
        id:chart
        Layout.fillWidth:true
        implicitHeight:52*Tokens.scale
        visible: ControlLayout.shown("graph") && root.history.length>1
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
    component Metric: StyledText {
        required property string key
        required property string label
        required property var reading
        property bool percent:true
        visible: ControlLayout.shown(key) && Number.isFinite(reading)
        Layout.fillWidth:true
        font: Tokens.font.body.medium
        text: visible ? label+"  "+Math.round(reading*(percent?100:1))+(percent?"%":"") : ""
    }
}
