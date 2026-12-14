pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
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
    readonly property int columns: !custom ? 1 : grid ? Math.min(LauncherPrefs.columns, Math.max(1,Math.floor(width/(Math.max(LauncherPrefs.labels ? 124 : 76,LauncherPrefs.size+24)*Tokens.scale)))) : tiles ? Math.max(1,Math.min(3,Math.floor(width/(200*Tokens.scale)))) : 1
    readonly property var view: custom ? icons : results
    readonly property int count: view.count
    readonly property var currentItem: view.currentItem
    readonly property string prefix: GlobalConfig.launcher.actionPrefix
    readonly property bool fileHint: applications && !favorites && LauncherPrefs.suggestFiles && results.fileResults.length>0
    readonly property real toolbarHeight: tools.height+destinations.height+suggestion.height+extensionHint.height
    implicitHeight: toolbarHeight+Math.max(74*Tokens.scale,custom ? Math.min(icons.cellHeight*Math.ceil(count/columns),Config.launcher.maxShown*Tokens.sizes.launcher.itemHeight) : results.implicitHeight)
    property int actionIndex: -1
    readonly property bool choosing: actionIndex >= 0
    // Adapt only the selected delegate. Providers keep their own lazy models.
    readonly property var selectedResult: {
        const delegate = currentItem;
        const type = results.displayState;
        if (!active || !delegate || results.requestedState !== type) return null;
        const item = delegate.modelData;
        const calc = type === "calc";
        const copies = calc || type === "snip" || type === "symbols";
        const title = calc ? delegate.answer : item?.name ?? "";
        const subtitle = calc ? delegate.input : item?.desc ?? item?.comment ?? "";
        const actions = [{
            id:"primary", name:copies ? Tr.tr("Copy") : Tr.tr("Open"),
            icon:copies ? "content_copy" : "check",
            enabled:calc ? delegate.validResult : !!item,
            execute:() => {
                if (type === "apps" && !item?.shellAction) Apps.launch(item);
                else if (calc) delegate.onClicked();
                else item?.onClicked(results);
            },
            closeOnExecute:type === "apps" && !Overview.active
        }];
        if (type === "apps" && item?.id) {
            const starred = Strings.testRegexList(GlobalConfig.launcher.favouriteApps, item.id);
            actions.push({id:"star", name:starred ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites"),
                icon:starred ? "star_half" : "star", execute:() => {
                    const ids = GlobalConfig.launcher.favouriteApps;
                    GlobalConfig.launcher.favouriteApps = starred ? ids.filter(value => value !== item.id) : [...ids,item.id];
                }});
            if (DockConf.enabled)
                actions.push({id:"pin", name:Taskbar.pinned.includes(item.id) ? Tr.tr("Unpin from dock") : Tr.tr("Pin to dock"),
                    icon:"keep", execute:() => Taskbar.togglePin(item.id)});
        }
        const copyValue = item?.filePath ?? item?.copyValue ?? (type === "run" ? subtitle : title);
        if (!copies && copyValue)
            actions.push({id:"copy", name:Tr.tr("Copy"), icon:"content_copy",
                execute:() => { Quickshell.clipboardText = copyValue; }});
        actions.push({id:"back", name:Tr.tr("Back"), icon:"arrow_back", execute:() => {}});
        return {id:type + ":" + (item?.id ?? item?.filePath ?? item?.key ?? (results.displayText + ":" + view.currentIndex)),
            type, title, subtitle, icon:calc ? "function" : item?.icon ?? "",
            score:calc ? -10 : item?.score ?? view.currentIndex, actions};
    }
    readonly property var actions: choosing ? selectedResult?.actions ?? [] : []
    onCurrentItemChanged: actionIndex = -1
    Connections {
        target: root.search
        function onTextChanged() { root.actionIndex = -1; }
    }
    function actionKey(event: var): bool {
        if (event.modifiers === Qt.AltModifier && event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
            if (!event.isAutoRepeat) choose(event.key - Qt.Key_1);
        } else if (event.key === Qt.Key_A && event.modifiers === Qt.ControlModifier && !search.text.length) {
            if (!event.isAutoRepeat) {
                choose(0);
                temporaryGrid = true;
            }
        } else if (event.key === Qt.Key_K && event.modifiers === Qt.ControlModifier && selectedResult) {
            if (!event.isAutoRepeat) actionIndex = choosing ? -1 : 0;
        } else if (choosing && actions.length && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            actionIndex = (actionIndex + actions.length + (event.key === Qt.Key_Left ? -1 : 1)) % actions.length;
        } else if (custom && columns > 1 && !choosing && event.modifiers === Qt.NoModifier
                && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
                && !search.selectedText && (!search.text || event.key === Qt.Key_Left && search.cursorPosition === 0
                    || event.key === Qt.Key_Right && search.cursorPosition === search.text.length)) {
            move(event.key === Qt.Key_Left ? -1 : 1);
        } else return false;
        event.accepted = true;
        return true;
    }
    function executeAction(index: int): void {
        const action = selectedResult?.actions[index];
        if (!action || action.enabled === false) return;
        actionIndex = -1;
        action.execute();
        if (action.closeOnExecute) screenState.launcher = false;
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
        if (choosing && actions.length) {
            actionIndex = (actionIndex + actions.length + Math.sign(step)) % actions.length;
            return;
        }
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
        executeAction(0);
    }
    function choose(i: int): void {
        temporaryGrid = false;
        actionIndex = -1;
        if (applications && i === (favorites ? 1 : 0)) {
            search.forceActiveFocus();
            return;
        }
        favorites=i===1;
        // Keep the query when crossing between local applications and files.
        const fileMode = results.requestedState === "files";
        const query = applications ? search.text : fileMode ? search.text.slice((prefix+"files ").length) : "";
        search.text = [query, query, prefix, "=", prefix+"files "+query, "! "][i];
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
        readonly property int selected: root.choosing ? root.actionIndex : root.applications ? (root.favorites ? 1 : 0) : root.resultTab
        readonly property int slots: root.choosing ? Math.max(1, root.actions.length) : 6
        readonly property real unit: Math.max(0, (width - spacing * (slots - 1)) / slots)
        readonly property real extra: slots === 1 ? 0 : Math.min(120 * Tokens.scale, Math.max(0, (unit - 44 * Tokens.scale) * (slots - 1)))
        height: 56 * Tokens.scale
        spacing: Tokens.spacing.extraSmall
        Repeater {
            model: root.choosing ? root.actions.map(a => a.icon) : ["apps","star","bolt","calculate","folder","terminal"]
            delegate: StyledRect {
                id: chip
                required property int index
                required property string modelData
                readonly property bool chosen: index === tools.selected
                readonly property color ink: chosen ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                width: tools.unit + (chosen ? tools.extra : -tools.extra / Math.max(1, tools.slots - 1))
                height: tools.height - Tokens.spacing.medium
                radius: hit.motionPressed ? Tokens.rounding.medium : chosen ? height / 2 : Tokens.rounding.large
                color: chosen ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh
                Behavior on width { Anim { type: Anim.FastSpatial } }
                Behavior on radius { Anim {type:Anim.StandardSmall} }
                Behavior on color { CAnim {} }
                transform: ButtonPress {input:hit;down:hit.motionPressed}
                enabled: !root.choosing || root.actions[index]?.enabled !== false
                opacity: enabled ? 1 : 0.5
                Accessible.role: Accessible.Button
                Accessible.name: root.choosing ? root.actions[index]?.name ?? "" : [Tr.tr("Applications"),Tr.tr("Favourites"),Tr.tr("Commands"),Tr.trCtx("Calculator", "launcher action"),Tr.tr("File search"),Tr.tr("Run command")][index]
                RowLayout {
                    anchors.centerIn: parent
                    width: Math.max(1, Math.min(implicitWidth, parent.width - Tokens.padding.medium))
                    spacing: Tokens.spacing.small
                    MaterialIcon {
                        text: chip.modelData
                        color: chip.ink
                        fontStyle: Tokens.font.icon.medium
                    }
                    StyledText {
                        visible: chip.chosen && chip.width > 104 * Tokens.scale
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        font: Tokens.font.label.medium
                        text: !root.choosing && chip.index === 5 && chip.width < 220 * Tokens.scale ? Tr.tr("Command") : chip.Accessible.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: chip.ink
                    }
                }
                StateLayer { id:hit; hintText: chip.Accessible.name + (root.choosing ? "" : "  ·  Alt+" + (chip.index + 1)); keyboardFocusable: true; radius:chip.radius; onClicked:root.choosing ? root.executeAction(chip.index) : root.choose(chip.index) }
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
            text: root.choosing ? root.actions[root.actionIndex]?.name ?? "" : Tr.tr("Files · %1").arg(results.fileResults[0]?.name??"")
        }
        StateLayer {id:files;radius:suggestion.radius;onClicked:root.choosing ? root.executeAction(root.actionIndex) : root.choose(4)}
    }
    TextButton {
        id: extensionHint
        anchors.top: suggestion.bottom
        width: root.width
        visible: root.active && root.applications && !root.choosing && results.extensionRows.length>0
        height: visible ? implicitHeight : 0
        text: results.extensionRows[0]?.name ?? ""
        label.textFormat: Text.PlainText
        label.elide: Text.ElideRight
        label.maximumLineCount: 1
        onClicked: results.extensionRows[0]?.onClicked(results)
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
        FontMetrics { id: captionMetrics; font: Tokens.font.label.medium }
        cellHeight: root.grid && LauncherPrefs.labels
            ? (LauncherPrefs.size + 28) * Tokens.scale + 2 * captionMetrics.height
            : root.tiles ? Math.max((LauncherPrefs.size + 36) * Tokens.scale, 2 * tileMetrics.height + 16 * Tokens.scale)
            : Math.max(root.grid ? 0 : 62, LauncherPrefs.size + 24) * Tokens.scale
        FontMetrics { id: tileMetrics; font: Tokens.font.label.large }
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
    ColumnLayout {
        visible: !root.count && !root.fileHint
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.toolbarHeight / 2
        width: Math.max(1, parent.width - 2 * Tokens.padding.medium)
        spacing: Tokens.spacing.small
        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            visible: root.height - root.toolbarHeight > 148 * Tokens.scale
            text: root.favorites && root.applications ? "star" : "search"
            color: Colours.palette.m3primary
            fontStyle: Tokens.font.icon.extraLarge
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            textFormat: Text.PlainText
            text: results.displayState === "script" ? results.scriptMessage || Tr.tr("No results")
                : results.displayState === "run" ? (root.search.text.slice(1).trim()
                    ? Tr.tr("Check the quotes in your command.") : Tr.tr("Type a command after !"))
                : results.displayState === "files" || results.displayState === "symbols" ? results.fileMessage
                : root.favorites && root.applications && !root.search.text
                    ? Tr.tr("Right-click an application to add it to favourites") : Tr.tr("No results")
        }
        IconTextButton {
            Layout.alignment: Qt.AlignHCenter
            visible: root.applications && root.height - root.toolbarHeight > 112 * Tokens.scale
                && (root.favorites || !!root.search.text)
            type: IconTextButton.Tonal
            icon: root.favorites ? "apps" : "clear"
            text: root.favorites ? Tr.tr("Apps") : Tr.tr("Clear")
            onClicked: {
                if (root.favorites) root.choose(0);
                else root.search.clear();
                root.search.forceActiveFocus();
            }
        }
    }
}
