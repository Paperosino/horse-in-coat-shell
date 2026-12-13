pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import qs.services

ListView {
    id: root
    required property NexusState nState
    required property var results
    signal chosen(result: var)

    clip: true
    reuseItems: true
    spacing: Tokens.spacing.extraSmall
    boundsBehavior: Flickable.StopAtBounds
    model: visible ? results : []
    currentIndex: count > 0 ? Math.min(count - 1, nState.searchResultIdx) : -1
    highlightMoveDuration: 0
    onResultsChanged: positionViewAtBeginning()
    header: StyledText {
        width: root.width
        height: root.results.length ? 0 : implicitHeight + 2 * Tokens.padding.medium
        visible: !root.results.length
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        text: Tr.tr("No settings found")
        wrapMode: Text.WordWrap
    }
    delegate: NavRow {
        required property var modelData
        required property int index
        width: root.width
        objectName: "settingsSearchResult_" + index
        first: index === 0
        last: index === root.results.length - 1
        icon: PageRegistry.pages[modelData.page].icon
        text: modelData.label
        subtext: modelData.description
        color: index === root.nState.searchResultIdx ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainerHigh
        onClicked: root.chosen(modelData)
    }
}
