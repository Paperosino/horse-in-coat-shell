pragma ComponentBehavior: Bound
import "dash"
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.components.filedialog
import qs.components.controls
import qs.services

Flickable {
    id: root
    required property ScreenState screenState
    required property FileDialog facePicker
    required property var tabs
    required property bool inspecting
    signal inspect(string key, Item source, Item content)
    function tabIndex(icon: string): int {
        return tabs.findIndex(tab => tab.iconName === icon);
    }
    readonly property real gap: Tokens.spacing.medium
    readonly property real available: Math.max(1, screenState.modelData.width - 2 * Tokens.padding.extraLarge)
    readonly property real calendarWidth: Math.max(340 * Tokens.scale, Tokens.sizes.dashboard.userWidth)
    readonly property real infoWidth: Math.max(272 * Tokens.scale, Tokens.sizes.dashboard.weatherWidth)
    readonly property bool stacked: available < calendarWidth + infoWidth + gap
    readonly property bool wrapPlayer: available < calendarWidth + infoWidth + player.implicitWidth + 2 * gap
    implicitWidth: Math.min(available, stacked ? calendarWidth :
        calendarWidth + infoWidth + gap + (wrapPlayer ? 0 : player.implicitWidth + gap))
    implicitHeight: Math.min(contentHeight, Math.max(1, screenState.modelData.height * 0.68))
    contentHeight: layout.implicitHeight
    contentWidth: width
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    StyledScrollBar.vertical: StyledScrollBar {
        flickable: root
        shouldBeActive: root.contentHeight > root.height
    }

    GridLayout {
        id: layout
        width: root.width - (root.wrapPlayer ? Tokens.spacing.small : 0)
        rowSpacing: root.gap
        columnSpacing: root.gap
        ColumnLayout {
            Layout.row: 0
            Layout.column: 0
            Layout.preferredWidth: root.calendarWidth
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.gap
            Card {
                detailKey: "person"
                implicitHeight: Math.max(124 * Tokens.scale, weather.implicitHeight)
                User {
                    screenState: root.screenState
                    facePicker: root.facePicker
                }
            }
            Card {
                detailKey: "calendar"
                Layout.fillHeight: true
                implicitHeight: calendar.implicitHeight
                Calendar {
                    id: calendar
                    scrollPage: root.contentHeight > root.height
                    anchors.verticalCenter: parent.verticalCenter
                    screenState: root.screenState
                }
            }
        }
        ColumnLayout {
            Layout.row: root.stacked ? 1 : 0
            Layout.column: root.stacked ? 0 : 1
            Layout.preferredWidth: root.infoWidth
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.gap
            Card {
                detailKey: "clock"
                Layout.fillHeight: true
                color: Colours.palette.m3primaryContainer
                implicitHeight: clock.implicitHeight + 2 * Tokens.padding.large
                sharedFace: clock
                DateTime { id: clock }
            }
            Card {
                detailKey: "cloud"
                Layout.fillHeight: true
                implicitHeight: weather.implicitHeight
                color: Colours.palette.m3secondaryContainer
                sharedFace: weather
                SmallWeather { id: weather }
                OpenTab { targetIcon: "cloud" }
            }
            Card {
                detailKey: "speed"
                implicitHeight: gauges.implicitHeight + 2 * Tokens.padding.large
                Resources { id: gauges }
                OpenTab { targetIcon: "speed" }
            }
        }
        Card {
            detailKey: "queue_music"
            Layout.row: root.stacked ? 2 : root.wrapPlayer ? 1 : 0
            Layout.column: root.wrapPlayer ? 0 : 2
            Layout.columnSpan: root.wrapPlayer && !root.stacked ? 2 : 1
            Layout.fillHeight: true
            Layout.preferredWidth: player.implicitWidth
            implicitHeight: 430 * Tokens.scale
            color: Colours.palette.m3surfaceContainerHigh
            Media {
                id: player
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }
    component OpenTab: StateLayer {
        required property string targetIcon
        readonly property int position: root.tabIndex(targetIcon)
        visible: position >= 0 && !root.inspecting
        keyboardFocusable: true
        radius: Tokens.rounding.extraLarge
        Accessible.name: root.tabs[position]?.text ?? ""
        hintText: enabled ? Accessible.name : ""
        onClicked: if (position >= 0) root.screenState.dashboardTab = position
    }
    component Card: StyledRect {
        id: card
        default property alias face: innerFace.data
        property Item faceItem: Item {
            id: innerFace
            parent: card
            anchors.fill: parent
        }
        property Item sharedFace: faceItem
        required property string detailKey
        objectName: "dashboardCard_" + detailKey
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: root.inspect(card.detailKey, card, card.sharedFace)
        }
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerHigh
    }
}
