pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.nexus

PopupWindow {
    id: root
    property var actions: []
    property real entrance: 1
    onVisibleChanged: {
        entranceAnimation.stop();
        if (visible) {
            viewport.contentY = 0;
            entrance = 0;
            entranceAnimation.restart();
            Qt.callLater(() => { if (visible) (actionsList.itemAt(0) as RowButton)?.focusAction(); });
        }
    }
    Anim { id: entranceAnimation; target: root; property: "entrance"; to: 1; type: Anim.FastSpatial }
    property string panelId: ""
    color: "transparent"
    grabFocus: true
    implicitWidth: Math.min(340 * contentItem.Tokens.scale, (screen?.width ?? 360) - 16)
    implicitHeight: Math.min(column.implicitHeight + 2 * contentItem.Tokens.padding.small, (screen?.height ?? 720) - 24)

    function openAt(item: Item, x: real, y: real, above: bool): void {
        visible = false;
        anchor.item = item;
        anchor.rect.x = x;
        anchor.rect.y = y;
        anchor.rect.width = 1;
        anchor.rect.height = 1;
        anchor.edges = above ? Edges.Top : Edges.Bottom;
        anchor.gravity = above ? Edges.Top : Edges.Bottom;
        visible = true;
    }

    ShellSurface {
        opacity: root.entrance
        scale: 0.94 + root.entrance * 0.06
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainer
        focus: true
        Keys.onEscapePressed: root.visible = false
        Flickable {
            id: viewport
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            clip: true
            contentHeight: column.implicitHeight
            contentWidth: width
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: column
                width: viewport.width
                spacing: Tokens.spacing.extraSmall
                Repeater {
                    id: actionsList
                    model: root.actions
                    RowButton {
                        required property var modelData
                        menuView: viewport
                        text: Tr.tr(modelData.label)
                        icon: modelData.icon ?? "settings"
                        onClicked: {
                            root.visible = false;
                            if (modelData.action) modelData.action();
                            else if (modelData.page === "statusbar-layout") WindowFactory.openPanelSettings(root.panelId);
                            else WindowFactory.openPage(modelData.page);
                        }
                    }
                }
            }
        }
    }
}
