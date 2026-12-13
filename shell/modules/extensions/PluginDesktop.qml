pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
Item {
    id: root
    required property ShellScreen screen
    property var history: []
    property int session: 0
    property string selected: ""
    property bool panelOpen: false
    readonly property bool editing: Plugins.desktopEditing
    readonly property var layouts: GlobalConfig.background.widgetLayouts[screen.name] ?? ({})
    readonly property var builtins: [":clock",":resources"]
    function label(id:string):string {
        return id===":clock" ? Tr.tr("Clock & Date") : Tr.tr("System resources");
    }
    function store(id:string,value:var,remember=true):void {
        const next=Object.assign({},layouts);
        if (remember) history=history.slice(-39).concat([{id,previous:next[id]??null}]);
        if (value===null) delete next[id];
        else next[id]=value;
        GlobalConfig.background.widgetLayouts=Object.assign({},GlobalConfig.background.widgetLayouts,{[screen.name]:next});
    }
    function toggle(id:string):void {
        if (layouts[id]) {
            selected="";
            panelOpen=false;
            store(id,null);
        } else {
            store(id,{x:Math.max(0,Math.round(width-280*Tokens.scale)),y:Math.round((id===":clock"?128:280)*Tokens.scale)});
            selected=id;
            panelOpen=true;
        }
        forceActiveFocus();
    }
    onEditingChanged: {
        selected = "";
        panelOpen = false;
        session++;
        history = [];
        if (editing) forceActiveFocus();
    }
    function undo(): void {
        if (!history.length || Plugins.busy) return;
        const step = history[history.length - 1];
        if (builtins.includes(step.id)) {
            store(step.id,step.previous,false);
            history=history.slice(0,-1);
            return;
        }
        Plugins.saveDesktopLayout(step.id, screen.name, step.previous, result => {
            if (!result.error && history[history.length-1] === step) history = history.slice(0,-1);
        });
    }
    Keys.onPressed: event => {
        if (!editing) return;
        if (event.matches(StandardKey.Undo)) undo();
        else if (event.key === Qt.Key_Escape) {
            if (panelOpen) panelOpen = false;
            else if (selected) selected = "";
            else Plugins.desktopEditing = false;
        } else return;
        event.accepted = true;
    }
    function relayout(): void { for(let i=0;i<widgets.count;i++) widgets.itemAt(i)?.applyGeometry(); }
    onWidthChanged: relayout()
    onHeightChanged: relayout()
    StyledRect {
        visible:Plugins.desktopEditing;z:1000
        anchors.top:parent.top;anchors.horizontalCenter:parent.horizontalCenter;anchors.topMargin:Tokens.spacing.large
        width:tools.implicitWidth+Tokens.padding.large*2;height:tools.implicitHeight+Tokens.padding.medium*2
        radius:Tokens.rounding.full;color:Colours.tPalette.m3surfaceContainerHigh
        Row {
            id:tools;anchors.centerIn:parent;spacing:Tokens.spacing.small
            TextMetrics { id: titleMeasure; text: layoutTitle.text; font: layoutTitle.font }
            StyledText {
                id: layoutTitle
                anchors.verticalCenter:parent.verticalCenter
                width: Math.min(Math.ceil(titleMeasure.advanceWidth), Math.max(0,root.width-330*Tokens.scale))
                elide: Text.ElideRight
                text: Plugins.error || Tr.tr("Desktop widget layout")
            }
            Repeater {
                model:root.builtins
                IconButton {
                    required property string modelData
                    objectName:"toggle"+modelData
                    icon:modelData===":clock" ? "schedule" : "memory"
                    checked:!!root.layouts[modelData]
                    Accessible.name:root.label(modelData)
                    onClicked:root.toggle(modelData)
                }
            }
            IconButton {
                objectName: "undoWidget"
                icon: "undo"
                enabled: !!root.history.length && !Plugins.busy
                Accessible.name: Tr.tr("Undo")
                onClicked: root.undo()
            }
            IconButton {icon:"check";Accessible.name:Tr.tr("Finish editing");onClicked:Plugins.desktopEditing=false}
        }
    }
    Repeater {
        id: widgets
        model: ScriptModel { values: root.builtins.filter(id=>!!root.layouts[id]).concat(Plugins.enabled.filter(p => !!p.entryPoints.desktopWidget).map(p => p.id)) }
        delegate: StyledRect {
            id: frame
            objectName:"desktopWidget-"+modelData
            required property string modelData
            readonly property bool builtin:root.builtins.includes(modelData)
            readonly property var manifest: builtin ? null : Plugins.byId(modelData)
            readonly property var geometry: builtin ? (root.layouts[modelData] ?? ({})) : manifest?.desktopLayout?.[root.screen.name] ?? ({})
            readonly property bool locked: geometry.locked ?? false
            readonly property bool editing: Plugins.desktopEditing
            readonly property int grid: geometry.grid ?? 16
            readonly property bool selected: root.selected === modelData
            readonly property real baseWidth: Math.max(64,((builtin ? card.item : widget.item)?.implicitWidth || 160)+2*Tokens.padding.medium)
            readonly property real baseHeight: Math.max(48,((builtin ? card.item : widget.item)?.implicitHeight || 96)+2*Tokens.padding.medium)
            function resizeAxis(value, base, minimum, limit, free) {
                const step = base / 20;
                return Math.round(Math.max(minimum,Math.min(limit,free ? value : Math.round(value/step)*step)));
            }
            function select(): void {
                root.selected = modelData;
                root.panelOpen = true;
                forceActiveFocus();
            }
            function align(value: real): real { return geometry.snap === false ? value : Math.round(value / grid) * grid; }
            function applyGeometry(): void {
                if (move.pressed || resize.pressed) return;
                width = Math.min(Math.max(64,root.width), Math.max(64, Number(geometry.width ?? baseWidth)));
                height = Math.min(Math.max(48,root.height), Math.max(48, Number(geometry.height ?? baseHeight)));
                x = Math.max(0, Math.min(root.width - width, Number(geometry.x ?? manifest?.settings.desktopX ?? 32)));
                y = Math.max(0, Math.min(root.height - height, Number(geometry.y ?? manifest?.settings.desktopY ?? 32)));
            }
            function persist(changes: var): void {
                if (builtin) {
                    root.store(modelData,Object.assign({},geometry,changes));
                    return;
                }
                const generation = root.session;
                const id = modelData;
                Plugins.saveDesktopLayout(id, root.screen.name, changes, result => {
                    if (result.previousGeometry && root.session === generation)
                        root.history = root.history.slice(-39).concat([{id, previous:result.previousGeometry}]);
                    if (result.error) applyGeometry();
                });
            }
            function savePlacement(free: bool): void {
                x = Math.max(0, Math.min(root.width - width, free ? x : align(x)));
                y = Math.max(0, Math.min(root.height - height, free ? y : align(y)));
                persist({x:x,y:y});
            }
            onGeometryChanged: applyGeometry()
            onBaseWidthChanged: if (geometry.width == null) Qt.callLater(applyGeometry)
            onBaseHeightChanged: if (geometry.height == null) Qt.callLater(applyGeometry)
            Component.onCompleted: Qt.callLater(applyGeometry)
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer
            border.width: editing ? 2 * Tokens.scale : 0
            border.color: locked || !selected ? Colours.palette.m3outline : Colours.palette.m3primary
            clip: true
            Accessible.role: Accessible.Pane
            Accessible.name: builtin ? root.label(modelData) : manifest?.name ?? modelData
            activeFocusOnTab: editing
            Keys.onPressed: event => {
                if (!editing || locked) return;
                const dx = event.key === Qt.Key_Left ? -grid : event.key === Qt.Key_Right ? grid : 0;
                const dy = event.key === Qt.Key_Up ? -grid : event.key === Qt.Key_Down ? grid : 0;
                if (!dx && !dy) return;
                const free = !!(event.modifiers & Qt.ShiftModifier);
                if (event.modifiers & Qt.ControlModifier) {
                    const w = width + Math.sign(dx)*(free ? 1 : baseWidth/20);
                    const h = height + Math.sign(dy)*(free ? 1 : baseHeight/20);
                    persist({width:resizeAxis(w,baseWidth,64,root.width-x,free || !dx),
                             height:resizeAxis(h,baseHeight,48,root.height-y,free || !dy)});
                } else {
                    x+=free ? Math.sign(dx) : dx;
                    y+=free ? Math.sign(dy) : dy;
                    savePlacement(free);
                }
                event.accepted=true;
            }
            Loader {
                id:card
                active:frame.builtin
                anchors.fill:parent
                anchors.margins:Tokens.padding.medium
                sourceComponent:DesktopCard {resources:frame.modelData===":resources"}
            }
            PluginSlot {
                id: widget
                api:frame.builtin ? null : Plugins.apiFor(pluginId)
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                pluginId: frame.modelData
                slot: "desktopWidget"
                onLoaded: {
                    if ("screenName" in item) item.screenName=root.screen.name;
                    if ("width" in item) item.width=Qt.binding(() => widget.width);
                    if ("height" in item) item.height=Qt.binding(() => widget.height);
                    Qt.callLater(frame.applyGeometry);
                }
            }
            MouseArea {
                id: move
                anchors.fill: parent
                visible: frame.editing
                acceptedButtons: Qt.AllButtons
                preventStealing: true
                property point start
                property point origin
                onPressed: mouse => {
                    frame.select();
                    origin = Qt.point(frame.x,frame.y);
                    start = Qt.point(mouse.x,mouse.y);
                }
                onPositionChanged: mouse => {
                    if (!pressed || frame.locked || !(pressedButtons & Qt.LeftButton)) return;
                    frame.x = Math.max(0,Math.min(root.width-frame.width,frame.x+mouse.x-start.x));
                    frame.y = Math.max(0,Math.min(root.height-frame.height,frame.y+mouse.y-start.y));
                }
                onReleased: mouse => {
                    if (!frame.locked && (frame.x !== origin.x || frame.y !== origin.y))
                        frame.savePlacement(!!(mouse.modifiers & Qt.ShiftModifier));
                }
                onCanceled: Qt.callLater(frame.applyGeometry)
                onWheel: wheel => wheel.accepted = true
            }
            Row {
                visible: frame.editing && frame.selected && root.panelOpen
                scale: Math.min(1,frame.width/Math.max(1,implicitWidth))
                transformOrigin: Item.TopRight
                anchors.top: parent.top;anchors.right: parent.right
                IconButton { icon:"grid_4x4";Accessible.name:Tr.tr("Grid spacing");onClicked:frame.persist({grid:frame.grid===16?32:frame.grid===32?8:16}) }
                IconButton { icon:frame.locked?"lock":"lock_open";Accessible.name:Tr.tr("Lock widget");onClicked:frame.persist({locked:!frame.locked}) }
                IconButton { icon:"grid_on";Accessible.name:Tr.tr("Snap widget to grid");onClicked:frame.persist({snap:frame.geometry.snap===false}) }
                IconButton { enabled:!frame.locked;icon:"restart_alt";Accessible.name:Tr.tr("Reset widget size");onClicked:frame.persist({width:null,height:null}) }
            }
            StyledRect {
                visible: frame.editing && !frame.locked
                anchors.right:parent.right;anchors.bottom:parent.bottom
                width:28*Tokens.scale;height:width;radius:Tokens.rounding.small
                color:Colours.palette.m3primaryContainer
                MaterialIcon {anchors.centerIn:parent;text:"open_in_full";fontStyle:Tokens.font.icon.small}
                MouseArea {
                    id: resize
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.SizeFDiagCursor
                    property point offset
                    property bool moved
                    onPressed: mouse => {
                        frame.select();
                        moved = false;
                        offset = Qt.point(width-mouse.x,height-mouse.y);
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const p = mapToItem(frame,mouse.x,mouse.y);
                        const free = !!(mouse.modifiers & Qt.ShiftModifier);
                        frame.width = frame.resizeAxis(p.x+offset.x,frame.baseWidth,64,root.width-frame.x,free);
                        frame.height = frame.resizeAxis(p.y+offset.y,frame.baseHeight,48,root.height-frame.y,free);
                        moved = true;
                    }
                    onReleased: if (moved) frame.persist({width:frame.width,height:frame.height})
                    onCanceled: Qt.callLater(frame.applyGeometry)
                    onDoubleClicked: frame.persist({width:null,height:null})
                }
            }
        }
    }
}
