import QtQuick
import Quickshell
import Quickshell.Widgets
import Hyprstack.I18n
import qs.components.controls
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils
import qs.modules.launcher.services

Item {
    id: root

    required property var modelData
    required property ScreenState screenState

    property string presentation: "minimal"
    property bool highlighted: false
    readonly property bool tool: !!modelData?.shellAction
    readonly property bool starred: !tool && !!modelData && Strings.testRegexList(GlobalConfig.launcher.favouriteApps, modelData.id)
    property bool selectionOnly: false
    signal chosen(var entry)
    signal launched()
    function dock(): var { return ShellState.componentsFor(screenState.modelData)?.panels?.dock ?? null; }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    StyledRect {
        anchors.fill: parent
        visible: root.presentation!=="minimal"
        radius: appMouse.motionPressed ? Tokens.rounding.medium : Tokens.rounding.large
        color: root.highlighted ? Colours.palette.m3primaryContainer : root.presentation==="tiles" ? Colours.tPalette.m3surfaceContainerHigh : "transparent"
        Behavior on color { CAnim {} }
        Behavior on radius { Anim {type: Anim.StandardSmall} }
    }

    transform: ButtonPress { input: appMouse; down: appMouse.motionPressed }
    StateLayer {
        id: appMouse
        Accessible.name: root.modelData?.name ?? ""
        hintText: root.presentation !== "minimal" && (!label.visible || label.truncated)
            ? root.modelData?.name ?? "" : ""
        property point pressPoint
        property bool dragged: false
        preventStealing: DockConf.enabled && !root.selectionOnly
        onPressed: event => { pressPoint = Qt.point(event.x, event.y); dragged = false; }
        onPositionChanged: event => {
            if (root.tool || root.selectionOnly || !DockConf.enabled || !(pressedButtons & Qt.LeftButton)) return;
            if (!dragged && Math.hypot(event.x - pressPoint.x, event.y - pressPoint.y) > 8 * Tokens.scale)
                dragged = true;
            const target = root.dock();
            if (dragged && target?.visible)
                target.dragApplication(root.modelData, appMouse.mapToItem(target, event.x, event.y));
        }
        onReleased: if (dragged) root.dock()?.dropApplication(root.modelData)
        onCanceled: root.dock()?.cancelDrag()
        radius: Tokens.rounding.large
        acceptedButtons: !root.tool && !root.selectionOnly ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        onClicked: event => {
            if (dragged) return;
            if (event.button === Qt.RightButton) {
                pinMenu.expanded = true;
                return;
            }
            if (root.selectionOnly) { root.chosen(root.modelData); return; }
            if (root.tool) {root.modelData.onClicked(root);return;}
            Apps.launch(root.modelData);
            root.launched();
            if (!Overview.active) root.screenState.launcher = false;
        }
    }

    Menu {
        id: pinMenu
        attachTo: root
        updateActiveOnSelection: false
        items: [MenuItem {
            text: root.starred ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites")
            icon: root.starred ? "star_half" : "star"
            onClicked: {
                const ids=GlobalConfig.launcher.favouriteApps;
                GlobalConfig.launcher.favouriteApps=root.starred ? ids.filter(id=>id!==root.modelData.id) : [...ids,root.modelData.id];
            }
        }, MenuItem {
            text: Taskbar.pinned.includes(root.modelData?.id) ? Tr.tr("Unpin from dock") : Tr.tr("Pin to dock")
            icon: Taskbar.pinned.includes(root.modelData?.id) ? "keep_off" : "keep"
            onClicked: if (DockConf.enabled && root.modelData) Taskbar.togglePin(root.modelData.id)
        }]
    }
    Connections {
        target: DockConf
        function onEnabledChanged() { if (!DockConf.enabled) pinMenu.expanded = false; }
    }

    Item {
        anchors.fill: parent
        visible: root.presentation==="minimal"
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        MaterialIcon {
            anchors.centerIn: icon
            visible: root.tool || icon.backer.status === Image.Error || !icon.source.toString()
            text: root.tool ? root.modelData.icon : "apps"
            fontStyle: Tokens.font.icon.large
        }
        IconImage {
            id: icon

            asynchronous: true
            source: parent.visible && !root.tool ? Icons.themeIcon(root.modelData?.icon ?? "", "image-missing") : ""
            backer.cache: false
            implicitSize: parent.height * 0.8

            anchors.verticalCenter: parent.verticalCenter
        }

        Item {
            anchors.left: icon.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.verticalCenter: icon.verticalCenter

            implicitWidth: Math.max(0, parent.width - icon.width - favouriteIcon.width - 2 * Tokens.spacing.medium)
            implicitHeight: name.implicitHeight

            StyledText {
                id: name

                text: root.modelData?.name ?? ""
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font: Tokens.font.body.medium
            }

        }

        Loader {
            id: favouriteIcon

            asynchronous: true
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            active: root.starred

            sourceComponent: MaterialIcon {
                text: "favorite"
                fill: 1
                color: Colours.palette.m3primary
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: root.presentation!=="minimal"
        readonly property bool grid: root.presentation==="grid"
        MaterialIcon {
            anchors.centerIn: picture
            visible: root.tool || picture.backer.status === Image.Error || !picture.source.toString()
            text: root.tool ? root.modelData.icon : "apps"
            fontStyle: Tokens.font.icon.large
        }
        IconImage {
            id: picture
            asynchronous: true
            source: parent.visible && !root.tool ? Icons.themeIcon(root.modelData?.icon ?? "", "image-missing") : ""
            implicitSize: LauncherPrefs.size*Tokens.scale
            x: parent.grid ? (parent.width-width)/2 : Tokens.padding.medium
            y: parent.grid && LauncherPrefs.labels ? Tokens.spacing.small : (parent.height-height)/2
        }
        StyledText {
            id: label
            maximumLineCount: parent.grid || root.presentation === "tiles" ? 2 : 1
            wrapMode: maximumLineCount > 1 ? Text.WordWrap : Text.NoWrap
            visible: !parent.grid || LauncherPrefs.labels
            x: parent.grid ? Tokens.spacing.small : picture.x+picture.width+Tokens.spacing.medium
            y: parent.grid ? picture.y+picture.height+Tokens.spacing.small : (parent.height-height-(description.text ? description.implicitHeight : 0))/2
            width: Math.max(0,parent.width-x-(parent.grid || !root.starred ? Tokens.spacing.small : 28*Tokens.scale))
            horizontalAlignment: parent.grid ? Text.AlignHCenter : Text.AlignLeft
            text: root.modelData?.name ?? ""
            textFormat: Text.PlainText
            font: parent.grid ? Tokens.font.label.medium : root.presentation === "tiles" ? Tokens.font.label.large : Tokens.font.body.medium
            elide: Text.ElideRight
            color: root.highlighted ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
        }
        StyledText {
            id: description
            readonly property string detail: root.modelData?.comment || root.modelData?.genericName || ""
            text: root.presentation === "list" && detail !== label.text ? detail : ""
            visible: text.length > 0
            x: label.x
            y: label.y + label.height
            width: label.width
            textFormat: Text.PlainText
            font: Tokens.font.body.small
            color: root.highlighted ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
            elide: Text.ElideRight
        }
        MaterialIcon {
            visible: root.starred
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.spacing.small
            text: "star"
            fill: 1
            color: Colours.palette.m3primary
        }
    }
}
