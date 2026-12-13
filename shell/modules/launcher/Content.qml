pragma ComponentBehavior: Bound

import QtQuick
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.launcher.services

Item {
    id: root

    required property ScreenState screenState
    required property var panels
    required property real maxHeight

    readonly property int padding: Tokens.padding.large
    readonly property int rounding: Tokens.rounding.extraLarge
    function focusSearch(): void { searchObject.forceActiveFocus(); }

    implicitWidth: listWrapper.width + padding * 2
    implicitHeight: searchObject.height + listWrapper.height + padding + searchObject.anchors.bottomMargin

    Item {
        id: listWrapper

        implicitWidth: list.width
        implicitHeight: list.height + root.padding

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: searchObject.top
        anchors.bottomMargin: root.padding

        ContentList {
            id: list

            content: root
            screenState: root.screenState
            panels: root.panels
            maxHeight: root.maxHeight - searchObject.implicitHeight - root.padding * 3
            search: searchObject
            padding: root.padding
            rounding: root.rounding
        }
    }

    SearchBar {
        id: searchObject

        objectName: "launcherSearch"

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.padding
        anchors.bottomMargin: CUtils.clamp(root.padding - (Config.border.thickness * Tokens.scale), 0, root.padding)

        topPadding: Math.round((Tokens.padding.medium + Tokens.padding.large) / 2)
        bottomPadding: Math.round((Tokens.padding.medium + Tokens.padding.large) / 2)

        placeholderText: Tr.tr("Type \"%1\" for commands or @ for radio").arg(GlobalConfig.launcher.actionPrefix)

        onAccepted: {
            if (!list.showWallpapers) { list.currentList?.accept(); return; }
            const currentItem=list.currentList?.currentItem;
            if (!currentItem) return;
            if (Colours.scheme==="dynamic" && currentItem.modelData.path!==Wallpapers.actualCurrent)
                Wallpapers.previewColourLock=true;
            Wallpapers.setWallpaper(currentItem.modelData.path);
            root.screenState.launcher=false;
        }

        Keys.onUpPressed: list.currentList?.decrementCurrentIndex()
        Keys.onDownPressed: list.currentList?.incrementCurrentIndex()

        Keys.onEscapePressed: {
            if (list.currentList?.choosing) list.currentList.actionIndex = -1;
            else if (list.currentList?.temporaryGrid) list.currentList.reset();
            else root.screenState.launcher = false;
        }

        Keys.onPressed: event => {
            if (!list.showWallpapers && list.currentList?.actionKey(event)) return;
            if (!GlobalConfig.launcher.vimKeybinds)
                return;

            if (event.modifiers & Qt.ControlModifier) {
                if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
                    list.currentList?.incrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
                    list.currentList?.decrementCurrentIndex();
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Tab) {
                list.currentList?.incrementCurrentIndex();
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                list.currentList?.decrementCurrentIndex();
                event.accepted = true;
            }
        }

        Component.onCompleted: forceActiveFocus()

        Connections {
            function onLauncherChanged(): void {
                if (!root.screenState.launcher)
                    searchObject.text = "";
            }

            function onSessionChanged(): void {
                if (!root.screenState.session)
                    searchObject.forceActiveFocus();
            }

            target: root.screenState
        }
    }
}
