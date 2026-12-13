pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Hyprstack
import Hyprstack.I18n
import qs.components
import qs.components.controls
import Hyprstack.Config
import qs.components.effects
import qs.services

MouseArea {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool dragging: false
    property bool onClient
    property bool saving: false
    readonly property bool frameReady:loader.freeze ? screencopy.status===Image.Ready : !saving
    property string framePath:""
    function releaseFrame() {
        if (!framePath) return;
        CUtils.deleteFile(Qt.resolvedUrl(framePath));
        framePath="";
    }
    Component.onDestruction:releaseFrame()
    readonly property bool circle:loader.mode==="circle"
    property bool choosing:false
    property var points:[]
    function choose(mode) {
        if (!choosing || saving) return;
        choosing=false;
        loader.mode=mode;
        save();
    }

    property real realBorderWidth: onClient ? (Hypr.options["general:border_size"] ?? 1) : 2
    property real realRounding: onClient ? (Hypr.options["decoration:rounding"] ?? 0) : 0

    property real ssx
    property real ssy

    property real sx: 0
    property real sy: 0
    property real ex: screen.width
    property real ey: screen.height

    property real rsx: Math.min(sx, ex)
    property real rsy: Math.min(sy, ey)
    property real sw: Math.abs(sx - ex)
    property real sh: Math.abs(sy - ey)

    property list<var> clients: {
        const mon = Hypr.monitorFor(screen);
        if (!mon)
            return [];

        const special = mon.lastIpcObject?.specialWorkspace;
        const wsId = special?.name ? special.id : mon.activeWorkspace?.id;
        if (wsId === undefined)
            return [];

        return Hypr.toplevelsForWs(wsId).sort((a, b) => {
            // Pinned first, then fullscreen, then floating, then any other
            const ac = a?.lastIpcObject;
            const bc = b?.lastIpcObject;
            if (!ac || !bc)
                return !ac - !bc; // Missing IPC last
            return (bc.pinned - ac.pinned) || ((bc.fullscreen !== 0) - (ac.fullscreen !== 0)) || (bc.floating - ac.floating);
        });
    }

    function checkClientRects(x: real, y: real, click=false): void {
        if (circle || saving || loader.closing || (pressed && !click)) return;
        for (const client of clients) {
            if (!client)
                continue;

            const ipc = client.lastIpcObject;
            if (!ipc?.at || !ipc?.size)
                continue;

            let {
                at: [cx, cy],
                size: [cw, ch]
            } = ipc;
            cx -= screen.x;
            cy -= screen.y;
            if (cx <= x && cy <= y && cx + cw >= x && cy + ch >= y) {
                onClient = true;
                sx = Math.max(0,cx);
                sy = Math.max(0,cy);
                ex = Math.min(width,cx+cw);
                ey = Math.min(height,cy+ch);
                return;
            }
        }
        onClient=false;
        sx=sy=0;
        ex=width;
        ey=height;
    }

    function save(): void {
        if (saving || loader.closing || sw < 1 || sh < 1)
            return;
        if (loader.ocr && sw * sh * Screen.devicePixelRatio ** 2 > 4096 * 2160) {
            Notifs.lastError = Tr.tr("Select a smaller area for text recognition");
            closeAnim.start();
            return;
        }
        saving = true;
        const tmpfile = loader.ocr
            ? Qt.resolvedUrl(Quickshell.env("XDG_RUNTIME_DIR") + "/hics-ocr-" + Quickshell.processId + "-" + Date.now() + ".png")
            : Qt.resolvedUrl(`/tmp/hics-picker-${Quickshell.processId}-${Date.now()}.png`);
        CUtils.saveItem(screencopy, tmpfile, Qt.rect(Math.ceil(rsx), Math.ceil(rsy), Math.floor(sw), Math.floor(sh)), path => {
            // Release exclusive input before another application is mapped.
            closeAnim.start();
            root.loader.completeCapture(path);
        }, () => {
            Notifs.lastError = "Unable to save screenshot";
            closeAnim.start();
        });
    }

    onClientsChanged: checkClientRects(mouseX, mouseY)

    anchors.fill: parent
    opacity: 0
    hoverEnabled: true
    cursorShape: Qt.CrossCursor

    Component.onCompleted: {
        Hypr.extras.refreshOptions();

        // Break binding if frozen
        if (loader.freeze) {
            clients = clients;
            // A mapped no_screen_share layer would black out its own source.
            framePath=Quickshell.env("XDG_RUNTIME_DIR")+"/hics-freeze-"+Quickshell.processId+"-"+Quickshell.screens.indexOf(screen)+"-"+Date.now()+".png";
            capture.command=["grim","-l","1","-o",screen.name,framePath];
            capture.running=true;
        }

        opacity = 1;

        const ipc = clients[0]?.lastIpcObject;
        if (ipc?.at && ipc?.size) {
            const cx = ipc.at[0] - screen.x;
            const cy = ipc.at[1] - screen.y;
            onClient = true;
            sx = cx;
            sy = cy;
            ex = cx + ipc.size[0];
            ey = cy + ipc.size[1];
        } else {
            sx = screen.width / 2 - 100;
            sy = screen.height / 2 - 100;
            ex = screen.width / 2 + 100;
            ey = screen.height / 2 + 100;
        }
    }

    onPressed: event => {
        dragging=false;
        checkClientRects(event.x,event.y,true);
        if (circle) {
            choosing=false;
            points=[Qt.point(event.x,event.y)];
            sx=ex=event.x;
            sy=ey=event.y;
            outline.requestPaint();
        }
        ssx = event.x;
        ssy = event.y;
    }

    onReleased: event => {
        if (closeAnim.running || saving || loader.closing)
            return;

        if (circle) {
            choosing=sw>=4 && sh>=4;
            if (!choosing) points=[];
            return;
        }
        if (dragging) {
            ex=Math.min(width,Math.max(0,event.x));
            ey=Math.min(height,Math.max(0,event.y));
            dragging=false;
        }
        if (root.loader.freeze) {
            save();
        } else {
            if (sw<1 || sh<1) return;
            const box=(screen.x+Math.ceil(rsx))+","+(screen.y+Math.ceil(rsy))+" "+Math.floor(sw)+"x"+Math.floor(sh);
            capture.output=Quickshell.env("XDG_RUNTIME_DIR")+"/hics-picker-"+Quickshell.processId+"-"+Date.now()+".png";
            capture.command=["grim","-g",box,capture.output];
            saving=true;
            // A protected picker layer appears black to grim until Hyprland
            // has actually unmapped it. Hide every output before capturing.
            loader.capturing=true;
            captureReady.start();
        }
    }

    onPositionChanged: event => {
        const x = event.x;
        const y = event.y;

        if (pressed) {
            if (circle) {
                const px=Math.max(0,Math.min(width,x)), py=Math.max(0,Math.min(height,y));
                sx=Math.min(sx,px);sy=Math.min(sy,py);
                ex=Math.max(ex,px);ey=Math.max(ey,py);
                if (points.length<2048) points.push(Qt.point(px,py));
                outline.requestPaint();
                return;
            }
            if (!dragging && Math.hypot(x-ssx,y-ssy)<3) return;
            const previousX=dragging?ex:ssx,previousY=dragging?ey:ssy;
            dragging=true;
            onClient=false;
            sx=ssx;sy=ssy;
            ex=Math.max(0,Math.min(width,x));
            ey=Math.max(0,Math.min(height,y));
            rope.tug(ex-previousX,ey-previousY);
        } else {
            checkClientRects(x, y);
        }
    }

    focus: true
    Keys.onReturnPressed: if (choosing) choose("ocr")
    Keys.onEscapePressed: closeAnim.start()

    SequentialAnimation {
        id: closeAnim

        PropertyAction {
            target: root.loader
            property: "closing"
            value: true
        }
        ParallelAnimation {
            Anim {
                target: root
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            Anim {
                target: root
                properties: "rsx,rsy"
                to: 0
            }
            Anim {
                target: root
                property: "sw"
                to: root.screen.width
            }
            Anim {
                target: root
                property: "sh"
                to: root.screen.height
            }
        }
        PropertyAction {
            target: root.loader
            property: "activeAsync"
            value: false
        }
    }

    Process {
        running: true
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pos = JSON.parse(text);
                root.checkClientRects(pos.x - root.screen.x, pos.y - root.screen.y);
            }
        }
    }

    Timer {
        id:captureReady
        interval:16
        onTriggered:Hypr.extras.request("j/layers",(ok,text)=>{
            if (!root || root.loader.closing || !root.loader.capturing) return;
            if (ok && !text.includes("hyprstack-area-picker")) capture.running=true;
            else captureReady.restart(); // bounded by AreaPicker's capture timeout
        })
    }
    Process {
        id:capture
        property string output:""
        onExited:(code,status)=>{
            if (code || status) {
                Notifs.lastError=Tr.tr("Unable to save screenshot");
                root.loader.activeAsync=false;
            } else if (root.loader.freeze) {
                screencopy.source=Qt.resolvedUrl(root.framePath);
            } else {
                root.loader.completeCapture(output);
                root.loader.activeAsync=false;
            }
        }
    }
    Image {
        id:screencopy
        anchors.fill:parent
        asynchronous:true
        cache:false
        fillMode:Image.Stretch
        onStatusChanged:if (status===Image.Ready || status===Image.Error) root.releaseFrame()
    }

    Canvas {
        id:outline
        anchors.fill:parent
        visible:root.circle && root.pressed
        z:2
        onPaint:{
            const ctx=getContext("2d");
            ctx.clearRect(0,0,width,height);
            ctx.strokeStyle=Colours.palette.m3primary;
            ctx.lineWidth=4*Tokens.scale;
            ctx.lineJoin="round";
            ctx.beginPath();
            root.points.forEach((p,i)=>i ? ctx.lineTo(p.x,p.y) : ctx.moveTo(p.x,p.y));
            ctx.stroke();
        }
    }
    StyledRect {
        z:3
        visible:root.circle && !root.pressed
        color:Colours.palette.m3surfaceContainer
        radius:Tokens.rounding.large
        width:Math.min(root.width-16,600*Tokens.scale)
        height:choices.implicitHeight+2*Tokens.padding.large
        x:Math.max(8,Math.min(root.width-width-8,root.rsx+(root.sw-width)/2))
        y:!root.choosing ? 16 : Math.max(0,Math.min(root.height-height,
            root.rsy+root.sh+height+16<root.height ? root.rsy+root.sh+8 : root.rsy-height-8))
        Column {
            id:choices
            anchors.centerIn:parent
            width:parent.width-2*Tokens.padding.large
            spacing:Tokens.spacing.small
            StyledText {
                width:parent.width
                wrapMode:Text.Wrap
                text:root.choosing ? Tr.tr("Send to Lens uploads the outlined rectangle to Google. Text search sends recognized text.") :
                    Tr.tr("Circle an area or drag diagonally. Escape cancels.")
            }
            Flow {
                width:parent.width
                visible:root.choosing
                spacing:Tokens.spacing.small
                TextButton {text:Tr.tr("Search text");onClicked:root.choose("search")}
                TextButton {text:Tr.tr("Send to Lens");onClicked:root.choose("upload")}
                TextButton {text:Tr.tr("Copy for Lens");onClicked:root.choose("lens")}
                TextButton {text:Tr.tr("Copy text");onClicked:root.choose("ocr")}
                TextButton {text:Tr.tr("Read QR");onClicked:root.choose("qr")}
            }
        }
    }
    StyledRect {
        id: overlay

        anchors.fill: parent
        color: Colours.palette.m3secondaryContainer
        opacity: 0.3

        layer.enabled: true
        layer.effect: Mask {
            maskSource: selectionWrapper
            maskInverted: true
        }
    }

    Item {
        id: selectionWrapper

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            id: selectionRect

            radius: root.realRounding
            x: root.rsx
            y: root.rsy
            implicitWidth: root.sw
            implicitHeight: root.sh
        }
    }

    Rectangle {
        id: border
        visible:!rope.visible

        color: "transparent"
        radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
        border.width: root.realBorderWidth
        border.color: Colours.palette.m3primary

        x: selectionRect.x - root.realBorderWidth
        y: selectionRect.y - root.realBorderWidth
        implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

        Behavior on border.color {
            CAnim {}
        }
    }

    RopeFrame {
        id:rope
        visible:root.dragging && root.pressed && !root.circle && !root.saving && !root.loader.closing
        x:root.rsx
        y:root.rsy
        width:root.sw
        height:root.sh
        reverseX:root.ex<root.sx
        reverseY:root.ey<root.sy
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

}
