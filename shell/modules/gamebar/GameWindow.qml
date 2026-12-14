pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.components.containers
import qs.services

StyledWindow {
    id:root
    required property var controller
    required property var stateOwner
    readonly property bool interactive:stateOwner.opened && stateOwner.shown
    readonly property var cards:[
        ["capture","photo_camera","Capture"],["performance","speed","Performance"],
        ["resources","memory","Resources"],["tasks","list","Tasks"],
        ["media","music_note","Media"],["voice","mic","Voice"],
        ["audio","volume_up","Audio"],["gallery","photo_library","Gallery"]]
    property var expanded:[]
    property int dragging:-1
    property int raised:-1
    property string hint:""
    onInteractiveChanged:if (!interactive) {dragging=-1;hint="";expanded=[];}
    name:"game-bar"
    anchors {left:true;right:true;top:true;bottom:true}
    exclusionMode:ExclusionMode.Ignore
    WlrLayershell.layer:WlrLayer.Overlay
    WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
    function toggle(index) {
        if (raised===index && expanded.includes(index) && !stateOwner.pinned.includes(index))
            expanded=expanded.filter(i=>i!==index);
        else {
            if (!expanded.includes(index)) expanded=expanded.concat([index]);
            raised=index;
        }
    }
    function pin(index) {
        const pins=stateOwner.pinned;
        if (!expanded.includes(index)) expanded=expanded.concat([index]);
        stateOwner.pinned=pins.includes(index) ? pins.filter(i=>i!==index) : pins.concat([index]);
    }
    function snap(value,extent,limit,axis,index) {
        const reach=controller.prefs.snapReach*contentItem.Tokens.scale;
        const grid=controller.prefs.snapGrid*contentItem.Tokens.scale;
        const targets=[0,(limit-extent)/2,limit-extent];
        for (let i=0;i<panels.count;i++) {
            const other=panels.itemAt(i) as Loader;
            if (i===index || !other?.active) continue;
            const start=other[axis], size=axis==="x" ? other.width : other.height;
            targets.push(start-extent,start,start+size,start+size-extent);
        }
        let best=value,dist=reach;
        for (const goal of targets) if (Math.abs(value-goal)<=dist) {
            best=goal;
            dist=Math.abs(value-goal);
        }
        const tick=Math.round(value/grid)*grid;
        if (dist===reach && Math.abs(value-tick)<reach) best=tick;
        return Math.max(0,Math.min(limit-extent,best));
    }
    mask:Region {
        Region {x:strip.x;y:strip.y;width:root.interactive ? strip.width : 0;height:root.interactive ? strip.height : 0}
        Hit {index:0} Hit {index:1} Hit {index:2} Hit {index:3}
        Hit {index:4} Hit {index:5} Hit {index:6} Hit {index:7}
    }
    component Hit: Region {
        required property int index
        readonly property var panel:panels.count>index ? panels.itemAt(index) : null
        x:panel?.x ?? 0
        y:panel?.y ?? 0
        width:root.interactive && panel?.active ? panel.width : 0
        height:root.interactive && panel?.active ? panel.height : 0
    }
    Item {
        anchors.fill:parent
        opacity:root.stateOwner.shown ? 1 : 0
        Behavior on opacity {NumberAnimation {duration:GlobalConfig.appearance.reducedMotion ? 0 : 145}}
        Canvas {
            anchors.fill:parent
            visible:root.dragging>=0
            onVisibleChanged:if (visible) requestPaint()
            onPaint:{
                const ctx=getContext("2d"),step=root.controller.prefs.snapGrid*Tokens.scale;
                ctx.clearRect(0,0,width,height);
                ctx.fillStyle=Qt.alpha(Colours.palette.m3primary,0.6);
                for(let x=0;x<width;x+=step) for(let y=0;y<height;y+=step) ctx.fillRect(x,y,2,2);
            }
        }
        StyledRect {
            id:strip
            z:100
            visible:root.interactive
            anchors.horizontalCenter:parent.horizontalCenter
            y:Tokens.spacing.medium
            width:buttons.implicitWidth+2*Tokens.padding.medium
            height:buttons.implicitHeight+2*Tokens.padding.medium
            radius:Tokens.rounding.extraLarge
            color:Colours.palette.m3surfaceContainer
            GridLayout {
                id:buttons
                anchors.centerIn:parent
                // Balance ten controls across rows instead of leaving a single orphan.
                readonly property int capacity: Math.max(1,Math.floor((root.width-2*Tokens.padding.medium)/(60*Tokens.scale)))
                columns: Math.ceil(10 / Math.ceil(10 / capacity))
                columnSpacing:Tokens.spacing.small
                Repeater {
                    model:root.cards
                    IconButton {
                        required property int index
                        required property var modelData
                        icon:modelData[1]
                        HoverHandler {onHoveredChanged:root.hint=hovered ? Tr.tr(parent.modelData[2]) : ""}
                        Accessible.name:Tr.tr(modelData[2])
                        isToggle:true
                        checked:panels.count>index && !!(panels.itemAt(index) as Loader)?.active
                        onClicked:root.toggle(index)
                    }
                }
                IconButton {HoverHandler {onHoveredChanged:root.hint=hovered ? Tr.tr("Game mode") : ""} icon:"sports_esports";isToggle:true;checked:GameMode.enabled;Accessible.name:Tr.tr("Game mode");onClicked:GameMode.enabled=!GameMode.enabled}
                IconButton {icon:"close";Accessible.name:Tr.tr("Close");onClicked:root.controller.current=""}
            }
        }
        StyledRect {
            visible:root.interactive && !!root.hint
            z:101
            anchors.horizontalCenter:strip.horizontalCenter
            y:strip.y+strip.height+Tokens.spacing.small
            width:caption.implicitWidth+2*Tokens.padding.medium
            height:caption.implicitHeight+Tokens.padding.medium
            radius:Tokens.rounding.large
            color:Colours.palette.m3secondaryContainer
            StyledText {id:caption;anchors.centerIn:parent;text:root.hint;color:Colours.palette.m3onSecondaryContainer}
        }
        Repeater {
            id:panels
            model:root.cards
            Loader {
                id:panel
                required property int index
                required property var modelData
                readonly property bool pinned:root.stateOwner.pinned.includes(index)
                readonly property int columns:Math.max(1,Math.floor((root.width-16)/(width+12)))
                readonly property int rowIndex:Math.floor(index/columns)
                readonly property bool singleColumn: columns === 1
                readonly property real defaultX: singleColumn ? (root.width-width)/2 : 12+(index%columns)*(width+12)
                // Keep the first card below the toolbar even if it is the last
                // item in the catalogue. Manually positioned cards retain x/y.
                readonly property real defaultY: {
                    if (!singleColumn) return topEdge + rowIndex * 230 * Tokens.scale;
                    let next = topEdge;
                    for (let i = 0; i < index; ++i) {
                        const previous = panels.itemAt(i) as Loader;
                        if (previous?.active && !root.stateOwner.positions[i])
                            next += previous.height + Tokens.spacing.small;
                    }
                    return next;
                }
                readonly property real topEdge:strip.y+strip.height+12
                readonly property var saved:root.stateOwner.positions[index]
                property real dx:0
                property real dy:0
                active:root.interactive ? (pinned || root.expanded.includes(index)) : pinned
                visible:active
                z:root.raised===index ? 10 : 1
                width:Math.min(root.width-2*Tokens.spacing.small,360*Tokens.scale)
                height:Math.min((item as Item)?.implicitHeight ?? 0,Math.max(1,root.height-strip.y-strip.height-16))
                x:Math.max(0,Math.min(root.width-width,(saved?.x ?? defaultX)+dx))
                y:Math.max(0,Math.min(root.height-height-(saved || root.dragging===index ? 0 : Tokens.spacing.small),(saved?.y ?? defaultY)+dy))
                Behavior on x {enabled:root.dragging<0 && !GlobalConfig.appearance.reducedMotion; SpringAnimation {spring:root.controller.prefs.spring;damping:root.controller.prefs.damping}}
                Behavior on y {enabled:root.dragging<0 && !GlobalConfig.appearance.reducedMotion; SpringAnimation {spring:root.controller.prefs.spring;damping:root.controller.prefs.damping}}
                sourceComponent:StyledRect {
                    radius:Tokens.rounding.large
                    color:Colours.palette.m3surfaceContainer
                    implicitHeight:header.height+body.implicitHeight+Tokens.padding.large*2
                    TapHandler {onPressedChanged:if(pressed) root.raised=panel.index}
                    RowLayout {
                        id:header
                        anchors {left:parent.left;right:parent.right;top:parent.top;margins:Tokens.padding.medium}
                        StyledText {
                            Layout.fillWidth:true
                            Layout.minimumWidth:0
                            wrapMode: Text.Wrap
                            text:Tr.tr(panel.modelData[2])
                            font:Tokens.font.title.medium
                            DragHandler {
                                target:null
                                onActiveTranslationChanged:if(active){panel.dx=activeTranslation.x;panel.dy=activeTranslation.y;}
                                onActiveChanged:{
                                    if(active){root.dragging=panel.index;root.raised=panel.index;return;}
                                    if (root.dragging!==panel.index) return;
                                    const x=root.snap(panel.x,panel.width,root.width,"x",panel.index);
                                    const y=root.snap(panel.y,panel.height,root.height,"y",panel.index);
                                    root.dragging=-1;
                                    panel.dx=panel.dy=0;
                                    root.stateOwner.positions=Object.assign({},root.stateOwner.positions,{[panel.index]:{x,y}});
                                }
                            }
                        }
                        IconButton {icon:"push_pin";Accessible.name:Tr.tr("Pin");checked:panel.pinned;isToggle:true;onClicked:root.pin(panel.index)}
                        IconButton {icon:"close";Accessible.name:Tr.tr("Close");onClicked:{
                            if (panel.pinned) root.pin(panel.index);
                            root.expanded=root.expanded.filter(i=>i!==panel.index);
                        }}
                    }
                    Flickable {
                        anchors {top:header.bottom;left:parent.left;right:parent.right;bottom:parent.bottom;margins:Tokens.padding.medium}
                        clip:true
                        contentWidth:width
                        contentHeight:body.implicitHeight
                        GameCard {
                            id:body
                            width:parent.width
                            kind:panel.modelData[0]
                            screen:root.screen
                            controller:root.controller
                        }
                    }
                }
            }
        }
    }
}
