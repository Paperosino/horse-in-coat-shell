pragma ComponentBehavior: Bound

import QtQuick
import "../../utils/scripts/wheel.js" as WheelSteps
import Quickshell
import Hyprstack.Services
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils
import qs.modules.launcher as Launcher
import qs.modules.launcher.services

Item {
    id: root
    readonly property var taskWheel: ({})

    required property ShellScreen screen
    required property ScreenState screenState
    required property bool panelVisible
    readonly property bool engaged: pointerField.hovered || raisedInput.containsMouse || raisedInput.pressed
        || menuOpen || listOpen || !!draggedKey
    readonly property bool atBottom: DockConf.atBottom
    readonly property bool vertical: DockConf.vertical
    property real maxWidth: screen.width
    property real maxHeight: screen.height
    property real viewportHeight: screen.height
    readonly property real iconRasterScale: Math.max(1, DockConf.magnification * 1.12 * 1.05)
    readonly property real iconSize: DockConf.iconSize * Tokens.scale
    readonly property alias listSurface: appList
    readonly property alias menuSurface: taskMenu
    readonly property alias previewSurface: windowPreview
    readonly property bool draggingFiles: fileDrag.containsDrag
    readonly property string fileDragTarget: fileDrag.task?.group?.key ?? ""
    readonly property bool motionEnabled: DockConf.animations && !GlobalConfig.appearance.reducedMotion && !GameMode.reduceDockMotion
    readonly property real motionPadding: motionEnabled ? (DockConf.lift * Tokens.scale + root.iconSize * 0.3 + 12 * Tokens.scale) : 0
    property real wavePosition: vertical ? height / 2 : width / 2
    readonly property real hoverAmount: hoverSpring.value
    MotionSpring {id:hoverSpring;target:root.motionEnabled && (pointerField.hovered || raisedInput.containsMouse) && !root.menuOpen && !root.listOpen && !root.draggedKey ? 1 : 0;enabled:root.motionEnabled;damping:DockConf.damping}
    readonly property var motionButtons: {
        const buttons = [];
        if (startAppsButton.item) buttons.push(startAppsButton.item);
        for (const item of taskRow.children)
            if (item.objectName === "dockTaskButton") buttons.push(item);
        if (endAppsButton.item) buttons.push(endAppsButton.item);
        return buttons;
    }
    // Sample actual animated icon geometry, never the cursor coordinate.
    // Seven overlapping lobes cover the wave and fit the shared SDF budget.
    readonly property var membraneShapes: {
        const shapes = [];
        if (!motionEnabled) return shapes;
        for (let i=0; i<motionButtons.length; ++i) {
            const button=motionButtons[i];
            if (!button || button.wave<0.0005) continue;
            const p=button.mapToItem(root,button.width/2,button.height/2);
            if ((vertical ? p.y<0 || p.y>height : p.x<0 || p.x>width)) continue;
            // Scale follows Translate in the icon transform list, so it also
            // scales the displacement. Keep the membrane in that same space.
            const lift=DockConf.lift*Tokens.scale*button.wave*button.visualScale;
            const normal=vertical ? (DockConf.position==="left"?1:-1) : (atBottom?-1:1);
            const padding=6*Tokens.scale*Math.min(1,button.wave*8);
            const w=button.width*button.visualScale*(vertical?1+0.08*button.wave:1)+2*padding;
            const h=button.height*button.visualScale*(vertical?1:1+0.08*button.wave)+2*padding;
            const cx=p.x+(vertical?normal*lift:0), cy=p.y+(vertical?0:normal*lift);
            shapes.push({x:cx-w/2,y:cy-h/2,w:w,h:h,weight:button.wave,index:i});
        }
        return shapes.sort((a,b)=>b.weight-a.weight).slice(0,7).sort((a,b)=>a.index-b.index);
    }
    readonly property rect membraneBounds: {
        if (!membraneShapes.length) return Qt.rect(0,0,0,0);
        let x=Infinity,y=Infinity,right=-Infinity,bottom=-Infinity;
        for (const shape of membraneShapes) {
            x=Math.min(x,shape.x); y=Math.min(y,shape.y);
            right=Math.max(right,shape.x+shape.w); bottom=Math.max(bottom,shape.y+shape.h);
        }
        return Qt.rect(x,y,right-x,bottom-y);
    }
    property point absorptionCenter: Qt.point(0,0)
    property real absorptionAmount: 0
    readonly property bool taskMotion: visible && Hypr.stacking && DockConf.windowAnimations && !GlobalConfig.appearance.reducedMotion
    onTaskMotionChanged: if (!taskMotion) {
        membraneImpulse.stop();
        absorptionAmount = 0;
    }
    property string lastTargets: ""
    function waveWeight(item: Item): real {
        const p = item.mapToItem(root, item.width/2,item.height/2);
        const d = (vertical ? p.y : p.x) - wavePosition;
        const sigma = DockConf.spread * Tokens.scale;
        return Math.exp(-d*d/(2*sigma*sigma)) * hoverSpring.target;
    }
    function reportTargets(): void {
        if (!Hypr.stacking || !screen || !QsWindow.window) return;
        const targets = [];
        const monitor = Hypr.monitorFor(screen)?.lastIpcObject;
        const ox = monitor?.x ?? screen.x, oy = monitor?.y ?? screen.y;
        if (visible) for (let i=0;i<taskRepeater.count;i++) {
            const button=taskRepeater.itemAt(i);
            if (!button?.windows.length) continue;
            const p=button.visual.mapToItem(QsWindow.window.contentItem,button.width/2,button.height/2);
            const edge=button.mapToItem(root,button.width/2,button.height/2);
            if ((vertical ? edge.y < 0 || edge.y > height : edge.x < 0 || edge.x > width)) continue;
            const size=button.width;
            const icon=button.entry && DockConf.windowAnimations && !GlobalConfig.appearance.reducedMotion ? button.entry.animationIcon() : "";
            for(const window of button.windows) targets.push({address:window.lastIpcObject.address,id:window.lastIpcObject.stableId,
                x:ox+p.x-size/2,y:oy+p.y-size/2,w:size,h:size,barTop:oy+p.y+size/2,icon:icon});
        }
        const serialized=JSON.stringify(targets);
        if(serialized!==lastTargets){lastTargets=serialized;Hypr.setTaskTargets(screen.name,serialized,"dock");}
    }
    function scheduleTargets(): void { if (visible && Hypr.stacking && !targetRefresh.running) targetRefresh.start(); }
    Connections {target:ExtraPanels;function onLiveHeightsChanged():void {root.scheduleTargets();}function onPanelsChanged():void {root.scheduleTargets();}}
    onXChanged:scheduleTargets()
    onYChanged:scheduleTargets()
    onWidthChanged:scheduleTargets()
    onHeightChanged:scheduleTargets()
    onGroupsChanged:scheduleTargets()
    Timer {id:targetRefresh;interval:80;onTriggered:root.reportTargets()}
    onMotionEnabledChanged: scheduleTargets()
    Connections {
        target: GlobalConfig.appearance
        function onReducedMotionChanged(): void { root.scheduleTargets(); }
    }
    Connections {target:Hypr;function onStackingChanged(){root.lastTargets="";root.scheduleTargets();}function onConfigReloaded(){root.lastTargets="";root.scheduleTargets();}}
    Connections {target:ApplicationCatalogue;function onIconsChanged(){root.scheduleTargets();}}
    Connections {target:Hypr.monitorFor(root.screen);function onLastIpcObjectChanged(){root.scheduleTargets();}}
    Item {
        z:1000
        x:-root.motionPadding;y:-root.motionPadding
        width:root.width+2*root.motionPadding;height:root.height+2*root.motionPadding
        HoverHandler {
            id:pointerField
            blocking:false
            onPointChanged: if(hovered) root.wavePosition = root.vertical ? point.position.y-root.motionPadding : point.position.x-root.motionPadding
        }
    }
    property var raisedPressTask: null
    property var pointerTask: null
    readonly property rect inputBounds: raisedInput.inputBounds
    readonly property rect restingInputBounds: {
        const bounds = membraneBounds;
        const x = Math.min(0, bounds.x), y = Math.min(0, bounds.y);
        return Qt.rect(x, y, Math.max(width, bounds.x+bounds.width)-x,
            Math.max(height, bounds.y+bounds.height)-y);
    }
    function raisedTaskAt(point: point): var {
        // One router owns both the original slots and transformed visuals.
        // Delegate MouseAreas must not overlap and steal each other's quarters.
        let selected=null, nearest=Infinity, slot=null;
        for (const task of motionButtons) {
            if (!task || !task.visible) continue;
            const center=task.mapToItem(root,task.width/2,task.height/2);
            if (vertical ? center.y<0 || center.y>height : center.x<0 || center.x>width) continue;
            const base=task.mapFromItem(root,point.x,point.y);
            if(base.x>=0 && base.y>=0 && base.x<task.width && base.y<task.height)slot=task;
            const local=task.visual.mapFromItem(root,point.x,point.y);
            const padX=vertical ? task.width*.04*task.wave : 0;
            const padY=vertical ? 0 : task.height*.04*task.wave;
            if(local.x < -padX || local.x > task.width+padX || local.y < -padY || local.y > task.height+padY)continue;
            const visualCenter=task.visual.mapToItem(root,task.width/2,task.height/2);
            const distance=Math.hypot(point.x-visualCenter.x,point.y-visualCenter.y);
            if(distance<nearest){nearest=distance;selected=task;}
        }
        return selected ?? slot;
    }
    MouseArea {
        id:raisedInput
        // Rendering beyond the dock must have input in the same window space,
        // independently of the scroll view and other drawer contents.
        parent:root.QsWindow.window?.contentItem ?? root
        z:9000
        enabled:root.visible && !root.menuOpen
        property rect pressBounds:Qt.rect(0,0,0,0)
        property bool holdingBounds:false
        readonly property rect inputBounds:holdingBounds ? pressBounds : root.restingInputBounds
        readonly property point origin:root.mapToItem(parent,inputBounds.x,inputBounds.y)
        x:origin.x;y:origin.y
        width:inputBounds.width;height:inputBounds.height
        containmentMask:QtObject {
            function contains(point: point): bool {
                if (raisedInput.pressed) return true;
                const local = raisedInput.mapToItem(root,point.x,point.y);
                if (root.listOpen) {
                    const apps = startAppsButton.item ?? endAppsButton.item;
                    return !!apps && root.raisedTaskAt(local) === apps;
                }
                // Keep wheel events flowing across separators and clipped slots.
                // onPressed still rejects clicks without an actual button.
                return (taskScroll.limit > 0 && root.contains(local)) || root.raisedTaskAt(local) !== null;
            }
        }
        hoverEnabled:true
        onEntered:{
            const point=mapToItem(root,mouseX,mouseY);
            root.pointerTask=root.raisedTaskAt(point);
            root.wavePosition=root.vertical ? point.y : point.x;
        }
        onExited:if(!pressed)root.pointerTask=null
        acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
        cursorShape:Qt.PointingHandCursor
        preventStealing:true
        property var pressedAction: null
        property point pressPoint
        property bool dragged:false
        onPressed:event=>{
            pressBounds=root.restingInputBounds;holdingBounds=true;
            pressPoint=mapToItem(root,event.x,event.y);
            root.raisedPressTask=root.raisedTaskAt(pressPoint);
            const task = root.raisedPressTask;
            pressedAction = event.button === Qt.LeftButton && task?.group ? task.clickAction()
                : event.button === Qt.MiddleButton && task?.group
                    ? WheelSteps.middleAction(DockConf.middleClick, task.windows, Hypr.activeToplevel, task.entry, Overview.active) : null;
            dragged=false;
            if(!root.raisedPressTask)event.accepted=false;
        }
        onPositionChanged:event=>{
            const point=mapToItem(root,event.x,event.y);
            root.pointerTask=root.raisedTaskAt(point);
            if(!pressed)root.wavePosition=root.vertical ? point.y : point.x;
            const task=root.raisedPressTask;
            if(!task || !task.group || !(pressedButtons & Qt.LeftButton))return;
            const p=mapToItem(root,event.x,event.y);
            if(!dragged && Math.hypot(p.x-pressPoint.x,p.y-pressPoint.y)>8*Tokens.scale) {
                dragged=true;root.closePopups();root.draggedKey=task.group.key;root.dragIcon=task.iconSource;
            }
            if(dragged)root.updateDrag(p);
        }
        onReleased:{if(dragged)root.finishDrag();Qt.callLater(()=>holdingBounds=false);}
        onCanceled:{pressedAction=null;holdingBounds=false;root.raisedPressTask=null;root.cancelDrag();}
        onClicked:event=>{
            const task=root.raisedPressTask;root.raisedPressTask=null;
            const action = pressedAction;
            pressedAction = null;
            if (!task || dragged) return;
            if (task.group) task.activate(event.button, action);
            else task.activate(event.button);
        }
        onWheel:event=>{
            const task=root.raisedTaskAt(mapToItem(root,event.x,event.y));
            const pixels = event.pixelDelta;
            const smooth = pixels.x !== 0 || pixels.y !== 0;
            const delta = smooth ? pixels : event.angleDelta;
            const horizontal = Math.abs(delta.x) > Math.abs(delta.y);
            if (taskScroll.limit > 0 && !root.draggedKey &&
                    (horizontal || (event.modifiers & Qt.ShiftModifier) || !task?.windows?.length)) {
                const amount = horizontal ? delta.x : delta.y;
                taskScroll.scrollTo(taskScroll.offset - amount * (smooth ? 1 : (root.iconSize + taskRow.spacing) / 120));
                root.taskWheel.rest = 0;
                event.accepted = true;
                return;
            }
            if(!task || !task.windows?.length){event.accepted=false;return;}
            const target = WheelSteps.taskWindow(root.taskWheel, event.angleDelta, task.group, Hypr.activeToplevel);
            if (target) task.act("dock-activate", target);
            event.accepted=true;
        }
    }
    // Native file drags have their own Wayland data-device stream. A single
    // target follows the same transformed icon geometry as the pointer router.
    DropArea {
        id:fileDrag
        parent:raisedInput.parent
        z:raisedInput.z+1
        // Hyprland 0.56 sends drag-enter at the surface centre, followed by
        // correctly positioned motion. Receive the offer on the owning surface
        // and hit-test icons on motion; its shaped Wayland input mask is intact.
        anchors.fill:parent
        enabled:root.visible && !root.listOpen && !root.menuOpen
        property var task:null
        property int generation:0
        property point dwellOrigin
        property bool revealed: false
        function cancelDwell(): void {
            ++generation;
            revealDrag.stop();
            task = null;
            revealed = false;
        }
        onEnabledChanged: if (!enabled) cancelDwell()
        function updatePoint(p: point): void {
            const target=root.raisedTaskAt(p);
            // Measure cumulative movement from the last rest point, so a
            // series of slow subpixel events also cancels the dwell.
            if (task !== target || Math.hypot(p.x - dwellOrigin.x, p.y - dwellOrigin.y) >= 2) {
                if (task !== target) revealed = false;
                task = target;
                dwellOrigin = p;
                revealDrag.stop();
                if (!revealed && task?.windows?.length) revealDrag.start();
            }
            root.wavePosition=root.vertical?p.y:p.x;
        }
        onEntered:drag=>{
            drag.accepted=drag.hasUrls;
            if(!drag.accepted)return;
            const current=++generation;
            if (Math.abs(drag.x-width/2)>.1 || Math.abs(drag.y-height/2)>.1)
                updatePoint(mapToItem(root,drag.x,drag.y));
            // Correct the pinned compositor's synthetic centre coordinates
            // once per enter, including a drag that stops moving immediately.
            Hypr.extras.request("j/cursorpos",(success,text)=>{
                if(!root||!fileDrag||!success||!fileDrag.containsDrag||fileDrag.generation!==current)return;
                try {
                    const cursor=JSON.parse(text),monitor=Hypr.monitorFor(root.screen)?.lastIpcObject;
                    fileDrag.updatePoint(root.mapFromItem(root.QsWindow.window.contentItem,cursor.x-(monitor?.x??root.screen.x),cursor.y-(monitor?.y??root.screen.y)));
                } catch(error) { console.warn("Could not locate dragged file over dock"); }
            });
        }
        onPositionChanged:drag=>{
            // The synthetic initial motion can repeat the same centre before
            // the one-shot cursor reply; it must not invalidate that repair.
            if(Math.abs(drag.x-width/2)>.1||Math.abs(drag.y-height/2)>.1)++generation;
            updatePoint(mapToItem(root,drag.x,drag.y));
        }
        onExited: cancelDwell()
        onDropped: drop => { cancelDwell(); drop.accepted = false; }
        Timer {
            id:revealDrag;interval:1000
            onTriggered:{
                const task=fileDrag.task;
                if (!fileDrag.enabled || !fileDrag.containsDrag || !task?.windows?.length ||
                        root.raisedTaskAt(fileDrag.dwellOrigin) !== task) return;
                fileDrag.revealed = true;
                Hypr.windowAction("dock-activate", WheelSteps.groupTarget(task.windows, Hypr.activeToplevel, false));
                task.flashDragTarget();
            }
        }
    }
    SequentialAnimation {
        id:membraneImpulse
        NumberAnimation {target:root;property:"absorptionAmount";to:1;duration:70}
        NumberAnimation {target:root;property:"absorptionAmount";to:0;duration:240;easing.type:Easing.OutCubic}
    }
    property var previewWindow: null
    property var hoveredWindow: null
    property bool previewWarm: false
    readonly property bool privateScreen: Presentation.privateOn(screen)
    readonly property bool previewsAllowed: menuOpen && DockConf.windowPreviews && !privateScreen
    onPreviewsAllowedChanged: if (!previewsAllowed) resetPreview()
    function resetPreview(): void {
        previewDelay.stop();
        previewReset.stop();
        hoveredWindow = previewWindow = null;
        previewWarm = false;
    }
    function hoverWindow(window): void {
        if (!previewsAllowed || !window || hoveredWindow === window) return;
        hoveredWindow = window;
        previewReset.stop();
        if (previewWarm) previewWindow = window;
        else previewDelay.restart();
    }
    function leaveWindow(window): void {
        if (!previewsAllowed || hoveredWindow !== window) return;
        hoveredWindow = null;
        previewDelay.stop();
        previewReset.restart();
    }
    Timer { id: previewDelay; interval: 1000; onTriggered: { if (root.hoveredWindow) { root.previewWarm = true; root.previewWindow = root.hoveredWindow; } } }
    Timer { id: previewReset; interval: 5000; onTriggered: { root.previewWarm = false; root.previewWindow = null; } }
    readonly property Item openSurface: appList.visible ? appList : taskMenu.visible ? taskMenu : null
    readonly property bool unifiedSurface: !vertical && openSurface !== null
        && Math.abs(openSurface.width - width) < 1 && Math.abs(openSurface.x) < 1
    property var menuTask: null
    property bool menuOpen: false
    onMenuTaskChanged: if (menuOpen && !menuTask) closeMenu()
    // Keep delegates alive during the closing animation and through the
    // current click handler, including when motion is disabled.
    readonly property bool keepMenu: menuOpen || taskMenu.progress > 0
    onKeepMenuChanged: if (!keepMenu) Qt.callLater(releaseMenu)
    function releaseMenu(): void {
        if (keepMenu) return;
        menuScroll.cancelFlick();
        menuTask = null;
    }
    function closeMenu(): void { menuOpen = false; resetPreview(); }
    function closePopups(): void { listOpen = false; closeMenu(); }
    function dismissOutside(item: Item, x: real, y: real): void {
        if (!menuOpen && !listOpen) return;
        const surfaces = menuOpen ? [taskMenu, windowPreview] : [root, appList];
        const inside = surfaces.some(surface => {
            if (!surface.visible) return false;
            const p = surface.mapFromItem(item, x, y);
            const left = surface === windowPreview ? windowPreview.revealX : 0;
            const width = surface === windowPreview ? windowPreview.revealWidth : surface.width;
            return p.x >= left && p.y >= 0 && p.x <= left + width && p.y <= surface.height;
        });
        if (!inside) closePopups();
    }
    readonly property real offsetScale: 0

    readonly property real listNaturalWidth: Math.max(Tokens.sizes.launcher.itemWidth,LauncherPrefs.layout==="grid" ? LauncherPrefs.columns*96*Tokens.scale : LauncherPrefs.layout==="tiles" ? 604*Tokens.scale : 0) + Tokens.padding.large * 2
    readonly property int popupGap: Math.round(8 * Tokens.scale)
    property bool listOpen: false

    property string draggedKey: ""
    property string dropKey: ""
    property bool dropAfter: false
    property point dragPoint: Qt.point(0, 0)
    property string dragIcon: ""
    property bool externalDrag: false

    function updateDrag(point: point): void {
        dragPoint = point;
        dropKey = "";
        const coordinate = vertical ? point.y : point.x;
        for (let i = 0; i < taskRepeater.count; ++i) {
            const item = taskRepeater.itemAt(i);
            if (!item || item.group.key === draggedKey) continue;
            const start = item.mapToItem(root, 0, 0);
            dropKey = item.group.key;
            dropAfter = coordinate > (vertical ? start.y + item.height / 2 : start.x + item.width / 2);
            if (!dropAfter) break;
        }
    }
    function cancelDrag(): void { draggedKey = dropKey = ""; externalDrag = false; }
    function finishDrag(): void {
        const key = draggedKey, target = dropKey, after = dropAfter;
        const inside = dragPoint.x >= 0 && dragPoint.y >= 0 && dragPoint.x <= width && dragPoint.y <= height;
        cancelDrag();
        if (inside && target) Qt.callLater(() => Taskbar.move(key, target, after, groups.map(g => g.key)));
    }
    function dragApplication(entry: var, point: point): void {
        externalDrag = true;
        draggedKey = entry.id;
        dragIcon = Quickshell.iconPath(entry.icon, "image-missing");
        updateDrag(point);
    }
    function dropApplication(entry: var): void {
        const inside = dragPoint.x >= 0 && dragPoint.y >= 0 && dragPoint.x <= width && dragPoint.y <= height;
        const target = dropKey, after = dropAfter;
        cancelDrag();
        if (!DockConf.enabled || !inside) return;
        if (!Taskbar.pinned.includes(entry.id)) Taskbar.togglePin(entry.id);
        if (target) Qt.callLater(() => Taskbar.move(entry.id, target, after, groups.map(g => g.key)));
        listOpen = false;
    }

    readonly property var taskModel: DockConf.enabled ? ShellState.componentsFor(screen)?.taskModel : null
    readonly property var groups: taskModel?.groups ?? []

    visible: DockConf.enabled && panelVisible
    implicitWidth: Math.min(maxWidth, dock.implicitWidth)
    implicitHeight: Math.min(maxHeight, dock.implicitHeight)
    onVisibleChanged: { if (!visible) closePopups(); else if(screenState.launcher)listOpen=true; Qt.callLater(reportTargets); }
    Component.onCompleted: if(visible && screenState.launcher)listOpen=true
    onVerticalChanged: listOpen = false
    Connections {
        target: DockConf
        function onPositionChanged() { root.closePopups(); root.scheduleTargets(); }
        function onLiftChanged(): void { root.scheduleTargets(); }
        function onMagnificationChanged(): void { root.scheduleTargets(); }
        function onWindowAnimationsChanged(): void { root.scheduleTargets(); }
    }
    onListOpenChanged: {
        if (screenState.launcher !== listOpen) ShellState.setLauncher(screenState, listOpen);
        if (listOpen) {
            closeMenu();
            screenState.dashboard = screenState.sidebar = screenState.session = screenState.clipboard = false;
            search.text = "";
            Qt.callLater(() => search.forceActiveFocus());
        }
    }

    Connections {
        target: root.screenState
        function onLauncherChanged() { if (root.visible) root.listOpen = root.screenState.launcher; }
        function onSidebarChanged() { if (root.screenState.sidebar) root.closePopups(); }
        function onSessionChanged() { if (root.screenState.session) root.closePopups(); }
        function onDashboardChanged() { if (root.screenState.dashboard) root.closePopups(); }
    }

    // Dock surface
    Item {
        id: dock

        readonly property real contentWidth: taskRow.implicitWidth + Tokens.padding.small * 2

        implicitWidth: !root.vertical && (root.listOpen || root.menuOpen) ? Math.max(root.listOpen ? root.listNaturalWidth : taskMenu.naturalWidth, contentWidth) : contentWidth
        implicitHeight: taskRow.implicitHeight + Tokens.padding.small * 2

        width: root.width
        height: root.height
        anchors.centerIn: parent

        Behavior on implicitWidth { Anim { type: Anim.Standard } }

        Flickable {
            id: taskScroll
            readonly property real limit: root.vertical ? contentHeight - height : contentWidth - width
            readonly property real offset: root.vertical ? contentY : contentX

            function scrollTo(value: real): void {
                cancelFlick();
                const next = Math.max(0, Math.min(limit, value));
                if (root.vertical) contentY = next;
                else contentX = next;
            }

            function reveal(button: Item): void {
                if (limit <= 0) return;
                const point = button.mapToItem(contentItem, 0, 0);
                const start = root.vertical ? point.y : point.x;
                const end = start + root.iconSize;
                const span = root.vertical ? height : width;
                if (start < offset) scrollTo(start);
                else if (end > offset + span) scrollTo(end - span);
            }

            x:root.vertical && DockConf.position === "right" ? -root.motionPadding : 0
            y:!root.vertical && root.atBottom ? -root.motionPadding : 0
            width:parent.width+(root.vertical ? root.motionPadding : 0)
            height:parent.height+(!root.vertical ? root.motionPadding : 0)
            clip: true
            onOffsetChanged: {
                root.scheduleTargets();
                if (raisedInput.containsMouse && !raisedInput.pressed)
                    root.pointerTask = root.raisedTaskAt(raisedInput.mapToItem(root, raisedInput.mouseX, raisedInput.mouseY));
            }
            contentWidth: Math.max(width, taskRow.implicitWidth + Tokens.padding.small * 2)
            contentHeight: Math.max(height, taskRow.implicitHeight + Tokens.padding.small * 2)
            boundsBehavior: Flickable.StopAtBounds
            interactive: !root.draggedKey

            Grid {
                id: taskRow
                columns: root.vertical ? 1 : taskRepeater.count + 2

                x: (root.vertical && DockConf.position === "right" ? root.motionPadding : 0) + Math.max(Tokens.padding.small, (root.width - width) / 2)
                y: (!root.vertical && root.atBottom ? root.motionPadding : 0) + Math.max(Tokens.padding.small, (root.height - height) / 2)
                spacing: Tokens.spacing.small
                move: Transition { Anim { properties: "x,y" } }

                Loader {
                    id: startAppsButton
                    active: DockConf.menuButtonPosition === "start"
                    visible: active
                    width: active ? root.iconSize : 0
                    height: width
                    sourceComponent: AppsButton {}
                }
                DockSeparator { visible: taskRepeater.count > 0 && DockConf.menuButtonPosition === "start" }


                Repeater {
                    id: taskRepeater

                    model: ScriptModel {
                        values: root.groups.map(g => g.key)
                    }

                    delegate: Item {
                        id: task
                        objectName: "dockTaskButton"
                        activeFocusOnTab: true
                        onActiveFocusChanged: if (activeFocus) taskScroll.reveal(task)
                        Accessible.role: Accessible.Button
                        Accessible.name: task.entry?.name ?? task.group?.app ?? ""
                        Accessible.onPressAction: task.activate(Qt.LeftButton, task.clickAction())
                        Keys.onReturnPressed: task.activate(Qt.LeftButton, task.clickAction())
                        Keys.onSpacePressed: task.activate(Qt.LeftButton, task.clickAction())

                        required property string modelData

                        readonly property var group: root.taskModel?.byKey.get(modelData) ?? ({key:modelData,app:modelData,windows:[],entry:null})
                        readonly property var windows: group?.windows ?? []
                        readonly property bool active: windows.some(w => w === Hypr.activeToplevel && !Hypr.isMinimized(w))
                        readonly property bool allMinimized: windows.length > 0 && windows.every(w => Hypr.isMinimized(w))
                        readonly property bool pinned: Taskbar.pinned.includes(group.key)
                        readonly property var entry: group?.entry
                        readonly property string iconSource: entry?.icon ? Icons.themeIcon(entry.icon, "image-missing") : ""
                        readonly property string badgeId: ApplicationBadges.canonicalId(entry?.id || group?.key || "")
                        readonly property real badgeScale: root.iconSize / 44
                        readonly property int badgeCount: {
                            if (!DockConf.notificationBadges || root.privateScreen) return 0;
                            const source = DockConf.badgeSource;
                            if (source !== "notifications") {
                                const badge = ApplicationBadges.entries[badgeId];
                                if (badge !== undefined) return badge.visible ? badge.count : 0;
                                // Standalone Telegram can publish its total only in the title.
                                if (badgeId === "org.telegram.desktop") {
                                    for (const w of windows) {
                                        const title = (w?.title ?? "").replace(/[\u200e\u200f\u2066-\u2069]/g, "");
                                        const match = title.match(/(?:^|\s[–—-]\s)\(([0-9]+)\)(?:\s|$)/);
                                        if (match) return Math.min(Number(match[1]), 999999);
                                    }
                                }
                            }
                            return source === "applications" ? 0 : (Notifs.unreadByApplication[badgeId] ?? 0);
                        }
                        Accessible.description: badgeCount > 0 ? Tr.tr("Unread notifications: %1").arg(badgeCount) : ""
                        readonly property bool hovered: taskMouse.containsMouse || popupOpen
                        readonly property bool popupOpen: root.menuOpen && root.menuTask === task
                        onWindowsChanged: {
                            if (!popupOpen) return;
                            if (root.hoveredWindow && !windows.includes(root.hoveredWindow))
                                root.leaveWindow(root.hoveredWindow);
                            if (root.previewWindow && !windows.includes(root.previewWindow))
                                root.previewWindow = null;
                        }

                        width: root.iconSize
                        height: root.iconSize
                        readonly property alias visual: taskVisual
                        readonly property real wave: waveSpring.value
                        // A single trailing update captures the final spring position.
                        onWaveChanged: root.scheduleTargets()
                        onXChanged: root.scheduleTargets()
                        onYChanged: root.scheduleTargets()
                        onVisualScaleChanged: root.scheduleTargets()
                        MotionSpring {id:waveSpring;target:root.motionEnabled ? root.waveWeight(task) : 0;enabled:root.motionEnabled;stiffness:360;damping:DockConf.damping}
                        readonly property int minimizedCount: windows.filter(w=>Hypr.isMinimized(w)).length
                        property bool motionReady: false
                        property int previousMinimized: minimizedCount
                        property real impulseScale: 1
                        readonly property real visualScale: (1+(DockConf.magnification-1)*wave)*(GlobalConfig.appearance.reducedMotion?1:impulseScale)*((taskMouse.pressed&&!taskMouse.dragged)||(raisedInput.pressed && root.raisedPressTask===task && !raisedInput.dragged)?0.9:1)
                        property real accentPulse: 0
                        property real dragPulse: 0
                        function flashDragTarget(): void {
                            if (root.motionEnabled) dragFeedback.restart();
                        }
                        NumberAnimation {
                            id: dragFeedback
                            target: task
                            property: "dragPulse"
                            from: 1
                            to: 0
                            duration: 360
                            easing.type: Easing.OutQuad
                        }
                        readonly property real highlightPulse: Math.max(accentPulse, root.motionEnabled ? dragPulse : 0)
                        readonly property bool canAbsorb: root.taskMotion && windows.length > 0
                        onCanAbsorbChanged: if (!canAbsorb) {
                            absorbDelay.stop();
                            absorption.stop();
                            impulseScale = 1;
                            accentPulse = 0;
                        }
                        Component.onCompleted: Qt.callLater(()=>{previousMinimized=minimizedCount;motionReady=true;})
                        onMinimizedCountChanged: {
                            absorbDelay.stop();
                            if (motionReady && canAbsorb) {
                                if(minimizedCount>previousMinimized) absorbDelay.restart(); else absorption.restart();
                            }
                            previousMinimized=minimizedCount;
                        }
                        Timer {id:absorbDelay;interval:DockConf.animationDuration*0.72;onTriggered:if (task.canAbsorb) absorption.restart()}
                        ParallelAnimation {
                            id:absorption
                            NumberAnimation {target:task;property:"accentPulse";from:1;to:0;duration:360;easing.type:Easing.OutQuad}
                            SequentialAnimation {
                            ScriptAction {script:{root.absorptionCenter=task.mapToItem(root,task.width/2,task.height/2);membraneImpulse.restart();}}
                            NumberAnimation {target:task;property:"impulseScale";to:0.86;duration:65}
                            NumberAnimation {target:task;property:"impulseScale";to:1.12;duration:95;easing.type:Easing.OutQuad}
                            NumberAnimation {target:task;property:"impulseScale";to:1;duration:180;easing.type:Easing.OutCubic}
                            }
                        }
                        opacity: root.draggedKey === task.group.key && !root.externalDrag ? 0.35 : 1

                        Behavior on width {
                            Anim {}
                        }

                        Behavior on height {
                            Anim {}
                        }

                        function showMenu(): void {
                            root.closePopups();
                            menuScroll.cancelFlick();
                            menuScroll.contentY = 0;
                            root.menuTask = task;
                            root.menuOpen = true;
                            menuStart.forceActiveFocus();
                        }

                        function act(operation: string, window: HyprlandToplevel): void {
                            if (!window || !windows.includes(window)) return;
                            root.reportTargets();
                            root.closeMenu();
                            Hypr.windowAction(operation, window);
                        }

                        function clickAction(): var {
                            if (!windows.length || (Overview.active && entry))
                                return { operation: "launch", entry, overview: Overview.active };
                            const cycle = DockConf.cycleWindows && windows.length > 1;
                            return WheelSteps.captureAction(Hypr.stacking && !cycle ? "task-click" : "dock-activate",
                                WheelSteps.groupTarget(windows, Hypr.activeToplevel, cycle));
                        }

                        function launch(): void {
                            root.closeMenu();
                            if (entry) Apps.launch(entry);
                        }

                        Item {
                            id:taskVisual
                            anchors.fill:parent
                            transform:[
                                Translate {x:root.vertical ? (DockConf.position==="left"?1:-1)*DockConf.lift*Tokens.scale*task.wave : 0;y:root.vertical ? 0 : (root.atBottom?-1:1)*DockConf.lift*Tokens.scale*task.wave},
                                Scale {origin.x:task.width/2;origin.y:task.height/2;xScale:task.visualScale;yScale:xScale}
                            ]
                        StyledRect {
                            anchors.fill: parent
                            transform:Scale {origin.x:task.width/2;origin.y:task.height/2;xScale:root.vertical?1+0.08*task.wave:1;yScale:root.vertical?1:1+0.08*task.wave}
                            radius: Tokens.rounding.large
                            color: task.active ? Colours.palette.m3primary
                                : task.hovered ? Qt.alpha(Colours.palette.m3onSurface, 0.12) : "transparent"

                            Behavior on color {
                                CAnim {}
                            }
                        }

                        Rectangle {
                            visible: root.draggedKey !== "" && root.dropKey === task.group.key
                            color: Colours.palette.m3primary
                            radius: Tokens.rounding.full
                            width: root.vertical ? parent.width : 3 * Tokens.scale
                            height: root.vertical ? 3 * Tokens.scale : parent.height
                            x: root.vertical || !root.dropAfter ? 0 : parent.width - width
                            y: !root.vertical || !root.dropAfter ? 0 : parent.height - height
                        }

                        Rectangle {
                            anchors.centerIn:parent
                            width:parent.width*(1+0.45*task.highlightPulse);height:width;radius:width/2
                            color:task.active ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                            opacity:GlobalConfig.appearance.reducedMotion ? 0 : task.highlightPulse*0.22+task.wave*0.06
                        }

                        Rectangle {
                            objectName: "dockNotificationBadge"
                            z: 20
                            anchors.right: parent.right; anchors.top: parent.top
                            anchors.rightMargin: 0; anchors.topMargin: 0
                            readonly property bool showing: task.badgeCount > 0
                            width: Math.max(18 * task.badgeScale, badgeLabel.implicitWidth + 8 * task.badgeScale)
                            height: 18 * task.badgeScale; radius: height / 2
                            color: Colours.palette.m3error
                            border.width: 1.5 * task.badgeScale; border.color: Colours.palette.m3surfaceContainer
                            opacity: showing ? 1 : 0
                            scale: showing ? 1 : 0.65
                            visible: opacity > 0
                            Behavior on opacity { enabled: !GlobalConfig.appearance.reducedMotion; Anim { type: Anim.FastEffects } }
                            Behavior on scale { enabled: !GlobalConfig.appearance.reducedMotion; Anim { type: Anim.FastSpatial } }
                            StyledText {
                                id: badgeLabel; objectName: "dockBadgeLabel"; anchors.centerIn: parent
                                text: task.badgeCount > 99 ? "99+" : String(task.badgeCount)
                                color: Colours.palette.m3onError
                                renderTypeQuality: Text.HighRenderTypeQuality
                                font: Tokens.font.label.builders.small.scale(DockConf.iconSize / 44).build()
                            }
                        }

                        ScalableIcon {
                            id: appIcon
                            objectName: "dockApplicationIcon"

                            anchors.centerIn: parent
                            implicitSize: Math.round(parent.width * 0.62)
                            visible: !!task.iconSource && status !== Image.Error
                            source: task.iconSource
                            backer.cache: false
                            opacity: task.allMinimized ? 0.55 : 1

                            Behavior on opacity {
                                Anim { type: Anim.FastEffects }
                            }
                        }

                        Grid {
                            id: indicators
                            columns: root.vertical ? 1 : 4
                            spacing: 2 * Tokens.scale
                            x: root.vertical ? (DockConf.position === "left" ? parent.width - width : 0) : (parent.width - width) / 2
                            y: root.vertical ? (parent.height - height) / 2 : parent.height - height
                            move: Transition { Anim { properties: "x,y"; type: Anim.StandardSmall } }
                            Repeater {
                                model: 4
                                delegate: Item {
                                    id: indicator
                                    required property int index
                                    readonly property bool overflow: index === 3 && task.windows.length > 4
                                    readonly property color tint: task.active ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                    property bool initialized: false
                                    property real reveal: initialized && index < Math.min(4, task.windows.length) ? 1 : 0
                                    Component.onCompleted: Qt.callLater(() => initialized = true)
                                    width: (overflow ? 8 : 4) * Tokens.scale * reveal
                                    height: 5 * Tokens.scale * reveal
                                    opacity: reveal
                                    scale: 0.5 + reveal * 0.5
                                    visible: reveal > 0
                                    Behavior on reveal { Anim { type: Anim.FastSpatial } }
                                    Behavior on width { Anim { type: Anim.StandardSmall } }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 4 * Tokens.scale
                                        height: width
                                        radius: width / 2
                                        color: indicator.tint
                                        opacity: indicator.overflow ? 0 : 1
                                        visible: opacity > 0
                                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                                        Behavior on color { CAnim {} }
                                    }
                                    StyledText {
                                        anchors.centerIn: parent
                                        text: "+"
                                        font.pixelSize: 11 * Tokens.scale
                                        color: indicator.tint
                                        opacity: indicator.overflow ? 1 : 0
                                        visible: opacity > 0
                                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                                    }
                                }
                            }
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.62)
                            visible: !appIcon.visible
                            text: Icons.getAppCategoryIcon(task.entry?.id ?? task.modelData, "apps")
                            color: task.active ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                            Behavior on color {
                                CAnim {}
                            }
                            opacity: task.allMinimized ? 0.55 : 1
                        }

                        }
                        function activate(button: int, action: var): void {
                            if (button === Qt.RightButton) {
                                task.showMenu();
                            } else if (action?.operation === "launch") {
                                if (button === (action.middle ? Qt.MiddleButton : Qt.LeftButton) && action.entry
                                        && action.entry === entry && action.overview === Overview.active)
                                    task.launch();
                            } else if (WheelSteps.matchesAction(action) && (action.operation === "close") === (button === Qt.MiddleButton)) {
                                task.act(action.operation, action.window);
                            }
                        }
                        QtObject {
                            id: taskMouse
                            readonly property bool containsMouse: root.pointerTask === task
                            readonly property bool pressed: raisedInput.pressed && root.raisedPressTask === task
                            readonly property bool dragged: raisedInput.dragged
                        }


                    }
                }

                DockSeparator { visible: taskRepeater.count > 0 && DockConf.menuButtonPosition !== "start" }

                Loader {
                    id: endAppsButton
                    active: DockConf.menuButtonPosition !== "start"
                    visible: active
                    width: active ? root.iconSize : 0
                    height: width
                    sourceComponent: AppsButton {}
                }

            }
        }
    }

    // Same AppList and search control as the launcher, inside the drawer surface.
    Item {
        id: appList
        width: Math.min(root.listNaturalWidth, root.vertical ? root.screen.width - root.width - 32 * Tokens.scale : root.maxWidth)
        height: openProgress * naturalHeight
        readonly property real naturalHeight: Math.max(0, Math.min(root.screen.height * 0.65, 552 * Tokens.scale,
            root.vertical ? root.viewportHeight : root.atBottom ? root.y : root.viewportHeight - root.y - root.height))
        property real openProgress: root.listOpen && root.visible ? 1 : 0
        x: root.vertical ? (DockConf.position === "left" ? root.width : -width) : (root.width - width) / 2
        y: root.vertical ? (root.height - height) / 2 : (root.atBottom ? -height : root.height)
        visible: height > 0
        clip: true
        Behavior on openProgress { Anim { type: Anim.Emphasized } }
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: appList.naturalHeight
            opacity: appList.openProgress
            Launcher.LauncherSearch {
                id: search
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                objectName: "dockLauncherSearch"
                browser: apps
                Keys.onPressed: event => apps.actionKey(event)
                Keys.onEscapePressed: {
                    if (apps.choosing) apps.actionIndex = -1;
                    else root.listOpen = false;
                }
                Keys.onUpPressed: apps.decrementCurrentIndex()
                Keys.onDownPressed: apps.incrementCurrentIndex()
                onAccepted: apps.accept()
            }
            Launcher.Browser {
                id: apps
                search: search
                screenState: root.screenState
                active: root.listOpen
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: search.bottom
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.medium
                clip: true
            }
        }
    }

    // Keep key handling inside the menu when a focused window delegate disappears.
    FocusScope {
        id: taskMenu
        // Never reopen with a previously focused destructive action selected.
        Item {
            id: menuStart
            focus: true
            onActiveFocusChanged: if (activeFocus) taskMenu.focusedRow = null
        }
        property Item focusedRow: null
        function restoreTitle(task: Item, index: int): void {
            if (!root.menuOpen || root.menuTask !== task || !menuStart.activeFocus || !windowRows.count) return;
            windowRows.itemAt(Math.min(index, windowRows.count - 1))?.focusTitle();
        }
        function windowLabel(client: var, index: int): string {
            const title = root.privateScreen ? "" : (client?.title ?? "").trim();
            return title || (index >= 0 ? Tr.tr("Window %1").arg(index + 1) : "");
        }
        readonly property var selectedTask: root.menuTask ?? ({ entry: null, windows: [], group: {key: ""}, pinned: false })
        readonly property point buttonPoint: root.menuTask ? root.menuTask.mapToItem(root, 0, 0) : Qt.point(0, 0)
        readonly property real naturalWidth: Math.min(root.screen.width - 32 * Tokens.scale, 300 * Tokens.scale)
        readonly property real naturalHeight: Math.max(0, Math.min(menuColumn.implicitHeight + 24 * Tokens.scale,
            root.vertical ? root.viewportHeight : root.atBottom ? root.y : root.viewportHeight - root.y - root.height))
        property real progress: root.menuOpen && root.visible ? 1 : 0
        width: root.vertical ? naturalWidth * progress : Math.min(naturalWidth, root.width)
        height: naturalHeight * (root.vertical ? 1 : progress)
        x: root.vertical ? (DockConf.position === "left" ? root.width : -width)
            : root.width <= naturalWidth ? 0 : Math.max(-root.x, Math.min(root.maxWidth - root.x - width, buttonPoint.x + root.iconSize / 2 - width / 2))
        y: root.vertical ? Math.max(-root.y, Math.min(root.viewportHeight - root.y - height, buttonPoint.y + root.iconSize / 2 - height / 2))
            : root.atBottom ? -height : root.height
        visible: root.keepMenu
        enabled: root.menuOpen
        clip: true
        focus: root.menuOpen
        Keys.onEscapePressed: root.closeMenu()
        Keys.onPressed: event => {
            const key = event.key;
            const tab = key === Qt.Key_Tab || key === Qt.Key_Backtab;
            const page = key === Qt.Key_PageUp || key === Qt.Key_PageDown;
            if (!tab && !page && ![Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End].includes(key)) return;
            event.accepted = true;
            const buttons = [];
            function collect(item) {
                if (!item.visible || !item.enabled) return;
                if (item instanceof TaskMenuButton) buttons.push(item);
                else for (const child of item.children) collect(child);
            }
            collect(menuColumn);
            if (!buttons.length) return;
            const titlesOnly = !tab && buttons.some(b => b.objectName === "dockWindowTitle");
            const back = key === Qt.Key_Up || key === Qt.Key_PageUp || key === Qt.Key_End || key === Qt.Key_Backtab
                || (tab && (event.modifiers & Qt.ShiftModifier));
            if (back) buttons.reverse();
            if (page) {
                const targets = titlesOnly ? buttons.filter(b => b.objectName === "dockWindowTitle") : buttons;
                const current = buttons.find(b => b.keyFocused);
                if (!current) {
                    targets[0].focusButton();
                    return;
                }
                const y = current.mapToItem(menuScroll.contentItem, 0, 0).y;
                let target = null;
                for (const candidate of targets) {
                    const distance = (candidate.mapToItem(menuScroll.contentItem, 0, 0).y - y) * (back ? -1 : 1);
                    if (distance <= 0) continue;
                    if (target && distance > menuScroll.height) break;
                    target = candidate;
                }
                (target ?? targets[targets.length - 1]).focusButton();
                return;
            }
            const edge = key === Qt.Key_Home || key === Qt.Key_End;
            // Up and Down start at the current window even on its action buttons.
            const start = edge ? 0 : buttons.findIndex(b => titlesOnly && taskMenu.focusedRow
                ? b.objectName === "dockWindowTitle" && b.windowRow === taskMenu.focusedRow
                : b.keyFocused) + 1;
            for (let i = 0; i < buttons.length; ++i) {
                const button = buttons[(start + i) % buttons.length];
                if (titlesOnly && button.objectName !== "dockWindowTitle") continue;
                button.focusButton();
                break;
            }
        }
        Behavior on progress { Anim { type: Anim.Emphasized } }
        Flickable {
            id: menuScroll
            anchors.fill: parent
            contentHeight: menuColumn.implicitHeight + 24 * Tokens.scale
            contentWidth: width
            clip: true
            opacity: taskMenu.progress
        Column {
            id: menuColumn

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 12 * Tokens.scale
            spacing: 4 * Tokens.scale

            StyledText {
                width: parent.width
                textFormat: Text.PlainText
                text: taskMenu.selectedTask.entry?.name ?? taskMenu.selectedTask.group?.app ?? taskMenu.selectedTask.modelData ?? ""
                elide: Text.ElideRight
                font: Tokens.font.body.medium
            }

            TaskMenuButton {
                width: parent.width
                visible: !!taskMenu.selectedTask.entry
                text: taskMenu.selectedTask.pinned ? Tr.tr("Unpin from dock") : Tr.tr("Pin to dock")
                onClicked: {
                    root.closeMenu();
                    Taskbar.togglePin(taskMenu.selectedTask.group.key);
                }
            }

            TaskMenuButton {
                width: parent.width
                visible: !!taskMenu.selectedTask.entry
                text: Tr.tr("Open new window")
                onClicked: taskMenu.selectedTask.launch()
            }

            Repeater {
                model: taskMenu.selectedTask.entry?.actions ?? []
                delegate: TaskMenuButton {
                    objectName: "dockApplicationAction"
                    required property var modelData
                    width: menuColumn.width
                    text: modelData.name
                    onClicked: {
                        const entry = taskMenu.selectedTask.entry;
                        root.closeMenu();
                        if (entry?.actions.includes(modelData)) Apps.launchDesktopEntry(modelData, entry.id);
                    }
                }
            }

            Repeater {
                id: windowRows
                model: ScriptModel {
                    values: taskMenu.selectedTask.windows
                }
                onItemRemoved: (index, item) => {
                    if (!root.menuOpen || !taskMenu.activeFocus || item !== taskMenu.focusedRow) return;
                    menuStart.forceActiveFocus();
                    // Resolve the new index after reindexing. A destructive
                    // action must never remain selected for a different client.
                    Qt.callLater(taskMenu.restoreTitle, root.menuTask, index);
                }

                delegate: Column {
                    id: menuWindow
                    required property int index
                    required property HyprlandToplevel modelData
                    width: menuColumn.width
                    spacing: 2 * Tokens.scale
                    function focusTitle(): void { titleButton.focusButton(); }
                    // Keep the preview on the same client across its actions.
                    readonly property bool wantsPreview: root.previewsAllowed && (titleButton.hovered
                        || closeButton.hovered || quitButton.hovered
                        || titleButton.keyFocused || closeButton.keyFocused || quitButton.keyFocused)
                    onWantsPreviewChanged: {
                        if (wantsPreview) root.hoverWindow(modelData);
                        else root.leaveWindow(modelData);
                    }
                    function stepAction(forward: bool): void {
                        if (forward) {
                            if (titleButton.keyFocused) closeButton.focusButton();
                            else if (closeButton.keyFocused && quitButton.visible) quitButton.focusButton();
                        } else if (quitButton.keyFocused) closeButton.focusButton();
                        else focusTitle();
                    }
                    // Holding the arrow must not select Force quit in one press.
                    Keys.onLeftPressed: event => { if (!event.isAutoRepeat) stepAction(LayoutMirroring.enabled); }
                    Keys.onRightPressed: event => { if (!event.isAutoRepeat) stepAction(!LayoutMirroring.enabled); }
                    TaskMenuButton {
                        id: titleButton
                        windowRow: menuWindow
                        width: parent.width
                        objectName: "dockWindowTitle"
                        text: taskMenu.windowLabel(menuWindow.modelData, menuWindow.index)
                        onClicked: taskMenu.selectedTask.act("dock-activate", menuWindow.modelData)
                    }
                    Row {
                        spacing: 6 * Tokens.scale
                        readonly property bool shellWindow: Number(menuWindow.modelData?.lastIpcObject?.pid) === Quickshell.processId
                            || menuWindow.modelData?.lastIpcObject?.class === "org.hics.Shell"
                        readonly property real actionHeight: Math.max(closeButton.implicitHeight, shellWindow ? 0 : quitButton.implicitHeight)
                        TaskMenuButton {
                            id: closeButton
                            objectName: "dockCloseWindow"
                            windowRow: menuWindow
                            height: parent.actionHeight
                            wrapAction: true
                            width: parent.shellWindow ? menuColumn.width : (menuColumn.width - 6 * Tokens.scale) * 0.3
                            text: Tr.tr("Close")
                            onClicked: taskMenu.selectedTask.act("close", menuWindow.modelData)
                        }
                        TaskMenuButton {
                            width: (menuColumn.width - 6 * Tokens.scale) * 0.7
                            id: quitButton
                            windowRow: menuWindow
                            height: parent.actionHeight
                            wrapAction: true
                            objectName: "dockForceQuit"
                            visible: !parent.shellWindow
                            destructive: true
                            text: Tr.tr("Force quit")
                            onClicked: {
                                taskMenu.selectedTask.act("force-quit", menuWindow.modelData);
                            }
                        }
                    }
                }
            }
        }
        }
    }

    Item {
        id: windowPreview
        readonly property bool requested: root.previewsAllowed && !!root.previewWindow && taskMenu.visible && fits
        property var heldWindow: null
        // The same hovered client can become displayable again after a resize.
        readonly property var requestedWindow: requested ? root.previewWindow : null
        property real contentOpacity: 1
        onRequestedWindowChanged: if (requestedWindow) {
            heldWindow = requestedWindow;
            if (reveal > 0.999) contentArrival.restart();
        }
        Anim { id: contentArrival; target: windowPreview; property: "contentOpacity"; from: 0.65; to: 1; type: Anim.FastEffects }
        property real reveal: requested ? 1 : 0
        Behavior on reveal { enabled: root.menuOpen; Anim { type: Anim.FastSpatial } }
        onRevealChanged: if (reveal < 0.001 && !requested) heldWindow = null
        // Keep the shared edge and input mask inside the available viewport.
        readonly property real seam: 14 * Tokens.scale
        readonly property real leftSpace: root.x + taskMenu.x + seam
        readonly property real rightSpace: root.maxWidth - root.x - taskMenu.x - taskMenu.width + seam
        readonly property bool opensRight: rightSpace >= 320 * Tokens.scale || rightSpace >= leftSpace
        readonly property bool fits: width >= 120 * Tokens.scale && height >= 100 * Tokens.scale
        readonly property real revealX: opensRight ? 0 : width * (1 - reveal)
        readonly property real revealWidth: width * reveal
        visible: root.previewsAllowed && fits && taskMenu.visible && (requested || reveal > 0.001)
        width: Math.max(0, Math.min(320 * Tokens.scale, Math.max(leftSpace, rightSpace)))
        height: Math.min(200 * Tokens.scale, root.viewportHeight)
        x: opensRight ? taskMenu.x + taskMenu.width - seam : taskMenu.x - width + seam
        y: Math.max(-root.y, Math.min(root.viewportHeight - root.y - height, taskMenu.y))
        HoverHandler { onHoveredChanged: { if (hovered) previewReset.stop(); else if (root.previewsAllowed && !root.hoveredWindow) previewReset.restart(); } }
        Item {
            x: windowPreview.revealX; width: windowPreview.revealWidth; height: windowPreview.height
            clip: true
            Column {
                x: 18 * Tokens.scale - parent.x
                y: 18 * Tokens.scale + (1 - windowPreview.reveal) * 6 * Tokens.scale
                width: windowPreview.width - 36 * Tokens.scale
                height: windowPreview.height - 36 * Tokens.scale
                opacity: windowPreview.reveal * windowPreview.contentOpacity
                spacing: 8 * Tokens.scale
                StyledText {
                    width: parent.width
                    text: windowPreview.visible ? taskMenu.windowLabel(windowPreview.heldWindow,
                        taskMenu.selectedTask.windows.indexOf(windowPreview.heldWindow)) : ""
                    elide: Text.ElideRight
                    font: Tokens.font.body.small
                }
                StyledClippingRect {
                    width: parent.width
                    height: parent.height - 30 * Tokens.scale
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3surfaceContainerLowest
                    clip: true
                    Loader {
                        id: captureLoader
                        anchors.fill: parent
                        readonly property var targetWindow: windowPreview.visible && taskMenu.selectedTask.windows?.includes(windowPreview.heldWindow)
                            ? windowPreview.heldWindow : null
                        property bool retried: false
                        property bool resetting: false
                        readonly property bool readyFrame: (item as ScreencopyView)?.hasContent ?? false
                        onTargetWindowChanged: {
                            retried = false;
                            if (retryCapture.running) retryCapture.restart();
                        }
                        active: !!targetWindow?.wayland && !resetting
                        // A compositor handoff can end the first capture before a frame arrives.
                        Timer {
                            id: retryCapture
                            running: captureLoader.active && !captureLoader.retried && !captureLoader.readyFrame
                            interval: 600
                            onTriggered: {
                                if (!captureLoader.active || captureLoader.retried || captureLoader.readyFrame) return;
                                captureLoader.retried = true;
                                captureLoader.resetting = true;
                                Qt.callLater(() => captureLoader.resetting = false);
                            }
                        }
                        sourceComponent: ScreencopyView {
                            objectName: "dockWindowCapture"
                            captureSource: windowPreview.heldWindow?.wayland ?? null
                            live: !!windowPreview.heldWindow && !Hypr.isMinimized(windowPreview.heldWindow)
                            constraintSize: Qt.size(320, 180)
                        }
                    }
                    Image {
                        objectName: "dockPreviewFallback"
                        anchors.centerIn: parent
                        width: Math.min(48 * Tokens.scale, parent.width, parent.height)
                        height: width
                        visible: !!captureLoader.targetWindow && !captureLoader.readyFrame
                        source: visible ? (taskMenu.selectedTask?.iconSource || Quickshell.iconPath("application-x-executable")) : ""
                        fillMode: Image.PreserveAspectFit
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (windowPreview.requested && windowPreview.heldWindow && taskMenu.selectedTask.windows?.includes(windowPreview.heldWindow)) taskMenu.selectedTask.act("dock-activate", windowPreview.heldWindow); } }
                }
            }
        }
    }

    component AppsButton: Item {
        id: gridButton
        objectName: "dockAppsButton"
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) taskScroll.reveal(gridButton)
        Accessible.role: Accessible.Button
        Accessible.name: Tr.tr("Applications")
        Accessible.onPressAction: gridButton.activate(Qt.LeftButton)
        Keys.onReturnPressed: gridButton.activate(Qt.LeftButton)
        Keys.onSpacePressed: gridButton.activate(Qt.LeftButton)
        readonly property bool hovered: gridMouse.containsMouse || root.listOpen
        readonly property var group: null
        readonly property var windows: []
        readonly property real impulseScale: Math.max(1, pressScale)
        readonly property real wave: gridWaveSpring.value
        readonly property real hitScale: (1 + (DockConf.magnification - 1) * wave) * impulseScale
        property real pressScale: gridMouse.pressed || (raisedInput.pressed && root.raisedPressTask === gridButton) ? 0.85 : 1
        Behavior on pressScale { Anim { type: Anim.FastSpatial } }
        readonly property real visualScale: (1 + (DockConf.magnification - 1) * wave) * pressScale
        readonly property alias visual: gridVisual
        MotionSpring { id: gridWaveSpring; target: root.motionEnabled ? root.waveWeight(gridButton) : 0; enabled: root.motionEnabled; stiffness: 360; damping: DockConf.damping }
        width: root.iconSize
        height: root.iconSize
        function activate(button: int): void {
            if (button === Qt.LeftButton) root.listOpen = !root.listOpen;
        }
        Item {
            id: gridVisual
            anchors.fill: parent
            transform: [
                Translate { x: root.vertical ? (DockConf.position === "left" ? 1 : -1) * DockConf.lift * Tokens.scale * gridButton.wave : 0; y: root.vertical ? 0 : (root.atBottom ? -1 : 1) * DockConf.lift * Tokens.scale * gridButton.wave },
                Scale { origin.x: gridButton.width / 2; origin.y: gridButton.height / 2; xScale: gridButton.visualScale; yScale: xScale }
            ]
            StyledRect {
                anchors.fill: parent
                transform: Scale { origin.x: gridButton.width / 2; origin.y: gridButton.height / 2; xScale: root.vertical ? 1 + 0.08 * gridButton.wave : 1; yScale: root.vertical ? 1 : 1 + 0.08 * gridButton.wave }
                radius: Tokens.rounding.large
                color: gridButton.hovered ? Qt.alpha(Colours.palette.m3primary, 0.12) : "transparent"
                Behavior on color { CAnim {} }
            }
            MaterialIcon {
                anchors.centerIn: parent
                text: "apps"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.medium
            }
        }
        QtObject {
            id: gridMouse
            readonly property bool containsMouse: root.pointerTask === gridButton
            readonly property bool pressed: raisedInput.pressed && root.raisedPressTask === gridButton
        }
    }

    component DockSeparator: Rectangle {
        width: root.vertical ? root.iconSize * 0.6 : Math.max(1, Math.round(Tokens.scale))
        height: root.vertical ? Math.max(1, Math.round(Tokens.scale)) : root.iconSize * 0.6
        radius: Tokens.rounding.full
        color: Colours.palette.m3outlineVariant
    }

    ScalableIcon {
        visible: root.draggedKey !== ""
        x: root.dragPoint.x - width / 2
        y: root.dragPoint.y - height / 2
        width: root.iconSize
        height: width
        source: root.dragIcon
        opacity: 0.85
        z: 10
    }

    component TaskMenuButton: Rectangle {
        required property string text

        signal clicked
        readonly property bool hovered: click.containsMouse
        readonly property bool keyFocused: click.activeFocus
        property Item windowRow: null
        onKeyFocusedChanged: if (keyFocused) taskMenu.focusedRow = windowRow
        function focusButton(): void {
            click.forceActiveFocus(Qt.TabFocusReason);
            menuScroll.cancelFlick();
            const top = mapToItem(menuScroll.contentItem, 0, 0).y;
            if (top < menuScroll.contentY) menuScroll.contentY = top;
            else if (top + height > menuScroll.contentY + menuScroll.height)
                menuScroll.contentY = top + height - menuScroll.height;
        }

        property bool destructive: false
        property bool wrapAction: false
        implicitHeight: Math.max(38 * Tokens.scale, caption.implicitHeight + Tokens.padding.small * 2)
        radius: Tokens.rounding.medium
        color: destructive ? Qt.alpha(Colours.palette.m3error, 0.1) : Colours.palette.m3surfaceContainerHigh

        StyledText {
            id: caption
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: parent.wrapAction ? Text.AlignHCenter : Text.AlignLeft
            wrapMode: parent.wrapAction ? Text.Wrap : Text.NoWrap
            maximumLineCount: parent.wrapAction ? 2 : 1
            anchors.leftMargin: Tokens.padding.small
            anchors.rightMargin: Tokens.padding.small
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            color: parent.destructive ? Colours.palette.m3error : Colours.palette.m3onSurface
            text: parent.text
            elide: Text.ElideRight
            font: Tokens.font.body.small
        }

        transform: ButtonPress { input: click; down: click.motionPressed }
        StateLayer {
            id: click
            keyboardFocusable: true
            Accessible.name: parent.text
            hintText: caption.truncated ? parent.text : ""
            radius: parent.radius
            onClicked: parent.clicked()
        }
    }

}
