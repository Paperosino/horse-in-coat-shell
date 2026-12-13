pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.launcher.services
import qs.modules.launcher.items

Item {
    id: root
    required property SearchBar search
    required property ScreenState screenState
    property bool active: screenState.launcher
    property bool favorites: false
    property bool temporaryGrid: false
    readonly property string presentation: temporaryGrid ? "grid" : LauncherPrefs.layout
    readonly property bool applications: results.requestedState === "apps"
    readonly property bool custom: applications && root.presentation !== "minimal"
    readonly property bool grid: root.presentation === "grid"
    readonly property bool tiles: root.presentation === "tiles"
    readonly property int columns: !custom ? 1 : grid ? Math.min(LauncherPrefs.columns, Math.max(1,Math.floor(width/(Math.max(76,LauncherPrefs.size+24)*Tokens.scale)))) : tiles ? Math.max(1,Math.min(3,Math.floor(width/(200*Tokens.scale)))) : 1
    readonly property var view: custom ? icons : results
    readonly property int count: view.count
    readonly property var currentItem: view.currentItem
    readonly property string prefix: GlobalConfig.launcher.actionPrefix
    readonly property bool fileHint: applications && !favorites && LauncherPrefs.suggestFiles && results.fileResults.length>0
    readonly property real toolbarHeight: tools.height+destinations.height+suggestion.height
    implicitHeight: toolbarHeight+Math.max(74*Tokens.scale,custom ? Math.min(icons.cellHeight*Math.ceil(count/columns),Config.launcher.maxShown*Tokens.sizes.launcher.itemHeight) : results.implicitHeight)
    property int actionIndex: -1
    readonly property bool choosing: actionIndex >= 0
    readonly property var actions: {
        if (!choosing || !currentItem) return [];
        const item = currentItem.modelData;
        const rows = [{id:"primary", label:results.displayState === "calc" ? Tr.tr("Copy") : Tr.tr("Open"), icon:"check"}];
        if (applications && item?.id) {
            const starred = Strings.testRegexList(GlobalConfig.launcher.favouriteApps, item.id);
            rows.push({id:"star", label:starred ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites"), icon:starred ? "star_half" : "star"});
            if (DockConf.enabled)
                rows.push({id:"pin", label:Taskbar.pinned.includes(item.id) ? Tr.tr("Unpin from dock") : Tr.tr("Pin to dock"), icon:"keep"});
        }
        if (item?.name) rows.push({id:"copy", label:Tr.tr("Copy"), icon:"content_copy"});
        rows.push({id:"back", label:Tr.tr("Back"), icon:"arrow_back"});
        return rows;
    }
    onCurrentItemChanged: actionIndex = -1
    Connections {
        target: root.search
        function onTextChanged() { root.actionIndex = -1; }
    }
    function actionKey(event: var): bool {
        if (event.key === Qt.Key_A && event.modifiers === Qt.ControlModifier && !search.text.length) {
            if (!event.isAutoRepeat) {
                choose(0);
                temporaryGrid = true;
            }
        } else if (event.key === Qt.Key_K && event.modifiers === Qt.ControlModifier && currentItem) {
            if (!event.isAutoRepeat) actionIndex = choosing ? -1 : 0;
        } else if (choosing && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            actionIndex = (actionIndex + actions.length + (event.key === Qt.Key_Left ? -1 : 1)) % actions.length;
        } else return false;
        event.accepted = true;
        return true;
    }
    function executeAction(index: int): void {
        const id = actions[index]?.id;
        const item = currentItem?.modelData;
        actionIndex = -1;
        if (id === "primary") accept();
        else if (id === "pin") Taskbar.togglePin(item.id);
        else if (id === "copy") Quickshell.clipboardText = item.filePath ?? item.name;
        else if (id === "star") {
            const ids = GlobalConfig.launcher.favouriteApps;
            GlobalConfig.launcher.favouriteApps = Strings.testRegexList(ids,item.id)
                ? ids.filter(value => value !== item.id) : [...ids,item.id];
        }
    }
    function reset(): void {
        temporaryGrid = false;
        actionIndex = -1;
        favorites=LauncherPrefs.favoritesFirst;
        search.text="";
        search.forceActiveFocus();
    }
    onActiveChanged: if (active) reset()
    Component.onCompleted: if (active) reset()
    function move(step: int): void {
        if (!count) return;
        view.currentIndex=Math.max(0,Math.min(count-1,view.currentIndex+step));
        view.positionViewAtIndex(view.currentIndex,GridView.Contain);
    }
    function incrementCurrentIndex(): void { move(columns); }
    function decrementCurrentIndex(): void { move(-columns); }
    function accept(): void {
        if (!active || results.requestedState!==results.displayState) return;
        if (choosing) { executeAction(actionIndex); return; }
        if (!currentItem) {
            if (fileHint) choose(4);
            return;
        }
        if (applications) {
            Apps.launch(currentItem.modelData);
            if (!Overview.active) screenState.launcher=false;
        } else if (results.displayState==="calc") currentItem.onClicked();
        else currentItem.modelData?.onClicked(results);
    }
    function choose(i: int): void {
        temporaryGrid = false;
        actionIndex = -1;
        favorites=i===1;
        const query=applications ? search.text.trim() : "";
        search.text=["","",prefix,"=",prefix+"files "+query,"! "][i];
        search.forceActiveFocus();
        search.cursorPosition=search.text.length;
    }
    Row {
        id: destinations
        width: parent.width
        visible: Overview.active
        height: visible ? 38*Tokens.scale : 0
        Repeater {
            model: [-1,0,1]
            delegate: StyledRect {
                id: destination
                required property int modelData
                readonly property int pos: (Overview.snapshot.workspaces??[]).indexOf(Overview.selectedWorkspace)
                readonly property int total: Overview.snapshot.workspaces?.length??0
                width: modelData===0 ? destinations.width-2*destinations.height : destinations.height
                height: destinations.height
                radius: height/2
                color: modelData ? Colours.tPalette.m3surfaceContainer : "transparent"
                transform: ButtonPress { input:nav; down:nav.motionPressed }
                MaterialIcon {
                    visible: destination.modelData!==0
                    anchors.centerIn: parent
                    text: destination.modelData<0 ? "chevron_left" : "chevron_right"
                    opacity: nav.enabled ? 1 : .32
                }
                StyledText {
                    visible: !destination.modelData
                    anchors.centerIn: parent
                    width: parent.width
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    text: Tr.tr("Workspace %1 of %2").arg(destination.pos+1).arg(destination.total)
                }
                StateLayer {
                    id: nav
                    radius: destination.radius
                    enabled: destination.modelData!==0 && destination.pos+destination.modelData>=0 && destination.pos+destination.modelData<destination.total
                    onClicked: Overview.navigate(destination.modelData<0 ? "K" : "J")
                }
            }
        }
    }
    Row {
        id: tools
        y: destinations.height
        width: parent.width
        height: 42*Tokens.scale
        spacing: 4*Tokens.scale
        Repeater {
            model: root.choosing ? root.actions.map(a => a.icon) : ["apps","star","bolt","calculate","folder","terminal"]
            delegate: StyledRect {
                id: chip
                required property int index
                required property string modelData
                readonly property bool chosen: root.choosing ? index === root.actionIndex : index===(root.applications ? (root.favorites ? 1 : 0) : root.resultTab)
                width: (tools.width+tools.spacing)/(root.choosing ? Math.max(1, root.actions.length) : 6)-tools.spacing
                height: tools.height-Tokens.spacing.small
                radius: hit.motionPressed ? height*.24 : height*.5
                color: chosen ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHigh
                Behavior on radius { Anim {type:Anim.StandardSmall} }
                Behavior on color { CAnim {} }
                transform: ButtonPress {input:hit;down:hit.motionPressed}
                Accessible.role: Accessible.Button
                Accessible.name: root.choosing ? root.actions[index]?.label ?? "" : [Tr.tr("Applications"),Tr.tr("Favourites"),Tr.tr("Commands"),Tr.tr("Calculator"),Tr.tr("File search"),Tr.tr("Run command")][index]
                MaterialIcon {
                    anchors.centerIn: parent
                    text: chip.modelData
                    color: chip.chosen ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                }
                StateLayer { id:hit; radius:chip.radius; onClicked:root.choosing ? root.executeAction(chip.index) : root.choose(chip.index) }
            }
        }
    }
    StyledRect {
        id: suggestion
        anchors.top: tools.bottom
        visible: root.choosing || root.fileHint
        width: root.width
        height: visible ? 38*Tokens.scale : 0
        radius: Tokens.rounding.large
        color: Colours.tPalette.m3surfaceContainer
        transform: ButtonPress {input:files;down:files.motionPressed}
        StyledText {
            anchors.centerIn: parent
            width: parent.width-Tokens.padding.large*2
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: root.choosing ? root.actions[root.actionIndex]?.label ?? "" : Tr.tr("Files · %1").arg(results.fileResults[0]?.name??"")
        }
        StateLayer {id:files;radius:suggestion.radius;onClicked:root.choosing ? root.executeAction(root.actionIndex) : root.choose(4)}
    }
    readonly property int resultTab: results.requestedState==="calc" ? 3 : results.requestedState==="files" ? 4 : results.requestedState==="run" ? 5 : 2
    AppList {
        id: results
        objectName: "launcherAppList"
        search: root.search
        screenState: root.screenState
        active: root.active
        favoritesOnly: root.favorites
        suppressApps: root.custom
        anchors.fill: parent
        anchors.topMargin: root.toolbarHeight
        visible: !root.custom
        clip: true
    }
    GridView {
        id: icons
        anchors.fill: parent
        anchors.topMargin: root.toolbarHeight
        visible: root.custom
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: width/root.columns
        cellHeight: Math.max(root.grid || root.tiles ? 0 : 62, LauncherPrefs.size+(root.grid && LauncherPrefs.labels ? 48 : root.tiles ? 36 : 24))*Tokens.scale
        model: ScriptModel {
            values: root.active && root.custom ? results.applicationsFor(root.search.text) : []
            onValuesChanged: icons.currentIndex=0
        }
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: icons.cellWidth
            height: icons.cellHeight
            readonly property bool selected: GridView.isCurrentItem
            AppItem {
                anchors.fill: parent
                anchors.margins: 3*Tokens.scale
                screenState: root.screenState
                modelData: cell.modelData
                presentation: root.presentation
                highlighted: cell.selected
            }
        }
    }
    StyledText {
        visible: !root.count && !root.fileHint
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.toolbarHeight/2
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: Colours.palette.m3onSurfaceVariant
        textFormat: Text.PlainText
        text: results.displayState==="script" ? results.scriptMessage || Tr.tr("No results") : results.displayState==="files" ? results.fileMessage : root.favorites && root.applications ? Tr.tr("Right-click an application to add it to favourites") : Tr.tr("No results")
    }
}
