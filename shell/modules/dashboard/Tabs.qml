pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root
    objectName: "dashboardTabs"

    required property ScreenState screenState
    required property var tabs

    readonly property alias count: bar.count

    function syncCurrentIndex(): void {
        if (bar.count !== tabs.length || bar.count === 0)
            return;
        const index = Math.max(0, Math.min(screenState.dashboardTab, bar.count - 1));
        screenState.dashboardTab = index;
        if (bar.currentIndex !== index)
            bar.setCurrentIndex(index);
    }

    implicitHeight: bar.implicitHeight

    StyledRect {
        anchors.fill: parent
        radius: height / 2
        color: Colours.palette.m3surfaceContainerHigh
    }
    StyledRect {
        visible: bar.count > 0
        width: Math.max(0, bar.availableWidth / Math.max(1, bar.count) - Tokens.spacing.extraSmall * 2)
        height: parent.height - Tokens.spacing.extraSmall * 2
        x: Math.max(0, bar.currentIndex) * (width + Tokens.spacing.extraSmall * 2) + Tokens.spacing.extraSmall
        anchors.verticalCenter: parent.verticalCenter
        color: Colours.palette.m3primary
        radius: height / 2
        Behavior on x { Anim { type: Anim.FastSpatial } }
    }
    TabBar {
        id: bar

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        currentIndex: root.screenState.dashboardTab
        onCurrentIndexChanged: Qt.callLater(root.syncCurrentIndex)
        onCountChanged: {
            // Container indices change while translated buttons are replaced.
            // Only user actions should change the saved selection.
            Qt.callLater(root.syncCurrentIndex);
        }

        implicitHeight: Math.max(56 * Tokens.scale, labelMetrics.height + 2 * Tokens.padding.medium)
        FontMetrics { id: labelMetrics; font: Tokens.font.label.large }
        background: null
        contentItem: ListView {
            model: bar.contentModel
            currentIndex: bar.currentIndex
            orientation: ListView.Horizontal
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            clip: true
        }

        Repeater {
            model: ScriptModel {
                values: root.tabs
            }

            delegate: Tab {
                required property var modelData
                required property int index
                objectName: "dashboardTab_" + index

                iconName: modelData.iconName
                text: modelData.text
            }
        }
    }

    component Tab: TabButton {
        id: tab

        required property string iconName
        readonly property bool current: TabBar.tabBar.currentItem === this

        width: bar.availableWidth / Math.max(1, bar.count)
        implicitWidth: width
        implicitHeight: bar.implicitHeight
        background: null
        onClicked: root.screenState.dashboardTab = TabBar.index
        Keys.onLeftPressed: root.screenState.dashboardTab = Math.max(0, root.screenState.dashboardTab - 1)
        Keys.onRightPressed: root.screenState.dashboardTab = Math.min(bar.count - 1, root.screenState.dashboardTab + 1)

        contentItem: CustomMouseArea {
            id: mouse

            function onWheel(event: WheelEvent): void {
                if (event.angleDelta.y < 0)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, bar.count - 1);
                else if (event.angleDelta.y > 0)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
            }

            implicitWidth: tab.width
            implicitHeight: bar.implicitHeight

            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onPressed: root.screenState.dashboardTab = tab.TabBar.index

            transform: ButtonPress { input: stateLayer; down: stateLayer.motionPressed || mouse.pressed }
            StateLayer {
                id: stateLayer
                Accessible.name: tab.text
                Accessible.role: Accessible.PageTab

                anchors.fill: parent
                anchors.margins: Tokens.spacing.extraSmall
                radius: height / 2
                hintText: tab.text
                color: tab.current ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                onClicked: root.screenState.dashboardTab = tab.TabBar.index
            }
            RowLayout {
                anchors.centerIn: parent
                width: Math.max(1, Math.min(implicitWidth, parent.width - 2 * Tokens.padding.medium))
                spacing: Tokens.spacing.small
                MaterialIcon {
                    text: tab.iconName
                    color: tab.current ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                    fill: tab.current ? 1 : 0
                    fontStyle: Tokens.font.icon.medium
                    Behavior on fill { Anim { type: Anim.DefaultEffects } }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: tab.width > 150 * Tokens.scale
                    text: tab.text
                    font: Tokens.font.label.medium
                    elide: Text.ElideRight
                    color: tab.current ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
