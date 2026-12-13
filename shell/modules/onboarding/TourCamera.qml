pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root
    objectName: "tourCamera"
    spacing: Tokens.spacing.small
    // Coordinates belong to the bundled 960 × 540 recording in both locales.
    // Never capture the user's screen or depend on the user's panel layout.
    readonly property var targets: [
        {key:"bar:workspaces", x:76, y:22, zoom:2.4, title:Tr.tr("Workspaces"),
         hint:Tr.tr("Choose a workspace on the panel to switch to its windows.")},
        {key:"dock:apps", x:417, y:517, zoom:2.7, title:Tr.tr("Dock"),
         hint:Tr.tr("Open the grid button in the dock to find applications.")},
        {key:"bar:clock", x:782, y:22, zoom:2.7, title:Tr.tr("Clock"),
         hint:Tr.tr("The clock and system indicators are on the panel.")}
    ]
    property int selected: 0
    readonly property var targetPoint: targets[selected]
    readonly property bool motion: visible && !PerformancePolicy.locked &&
        !GlobalConfig.appearance.reducedMotion && (Onboarding.data.settings.showDemos ?? true)
    readonly property bool ready: frame.status === Image.Ready
    readonly property bool highlighted: ready && shade.opacity===1
    property real progress: 1
    property real fromZoom: 1
    property real fromX: 0
    property real fromY: 0
    readonly property real zoom: fromZoom+(targetPoint.zoom-fromZoom)*progress
    readonly property real endX: Math.max(1-targetPoint.zoom,Math.min(0,0.5-targetPoint.zoom*targetPoint.x/960))
    readonly property real endY: Math.max(1-targetPoint.zoom,Math.min(0,0.5-targetPoint.zoom*targetPoint.y/540))
    readonly property real offsetX: fromX+(endX-fromX)*progress
    readonly property real offsetY: fromY+(endY-fromY)*progress
    readonly property real focusX: endX+targetPoint.x*targetPoint.zoom/960
    readonly property real focusY: endY+targetPoint.y*targetPoint.zoom/540

    function travel(index: int): void {
        flight.stop();
        const replay = index === selected;
        const z = zoom, x = offsetX, y = offsetY;
        fromZoom = replay ? 1 : z;
        fromX = replay ? 0 : x;
        fromY = replay ? 0 : y;
        selected = index;
        if (motion && ready) flight.restart();
        else progress = 1;
    }
    onMotionChanged: if (!motion) { flight.stop(); progress=1; }
    onReadyChanged: if (ready) travel(selected)
    NumberAnimation {
        id: flight
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: 760
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.25,0,0.12,1,1,1]
    }
    Flow {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        Repeater {
            model: root.targets
            TextButton {
                required property var modelData
                required property int index
                objectName: "tour-"+modelData.key
                text: modelData.title
                type: root.selected===index ? TextButton.Filled : TextButton.Tonal
                onClicked: root.travel(index)
            }
        }
    }
    Item {
        id: viewport
        objectName: "tourCameraViewport"
        Layout.fillWidth: true
        Layout.maximumWidth: 580*Tokens.scale
        Layout.alignment: Qt.AlignHCenter
        implicitHeight: width*9/16
        clip: true
        Image {
            id: frame
            source: Onboarding.poster("stacking")
            asynchronous: true
            width: viewport.width
            height: viewport.height
            x: root.offsetX*width
            y: root.offsetY*height
            transformOrigin: Item.TopLeft
            scale: root.zoom
            smooth: true
        }
        Canvas {
            id: shade
            anchors.fill: parent
            visible: root.ready
            opacity: root.progress===1 ? 1 : 0
            Behavior on opacity { enabled: root.motion; NumberAnimation { duration: 130 } }
            readonly property real cx: root.focusX*width
            readonly property real cy: root.focusY*height
            readonly property color accent: Colours.palette.m3primary
            onCxChanged: requestPaint()
            onCyChanged: requestPaint()
            onAccentChanged: requestPaint()
            onPaint: {
                const ctx=getContext("2d");
                ctx.reset();
                ctx.fillStyle="rgba(0,0,0,0.55)";
                ctx.fillRect(0,0,width,height);
                ctx.globalCompositeOperation="destination-out";
                ctx.beginPath();
                ctx.arc(cx,cy,Math.max(1,height*0.088),0,2*Math.PI);
                ctx.fillStyle="black";
                ctx.fill();
                ctx.globalCompositeOperation="source-over";
                ctx.strokeStyle=accent;
                ctx.lineWidth=2*Tokens.scale;
                ctx.stroke();
            }
        }
        StyledText {
            visible: frame.status===Image.Error
            anchors.centerIn:parent
            text:Tr.tr("Preview unavailable")
        }
    }
    StyledText {
        Layout.fillWidth:true
        text:root.targetPoint.hint
        wrapMode:Text.WordWrap
        color:Colours.palette.m3onSurfaceVariant
    }
}
