pragma ComponentBehavior: Bound
import "navpane"
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import "../../utils/scripts/settings-search.js" as Search

Item {
    id: root

    required property NexusState nState
    property real availableHeight: 500 * Tokens.scale
    readonly property bool expanded: searchField.activeFocus && (nState.searchOpen || SettingsUsage.recent.length > 0)
    implicitHeight: searchField.implicitHeight
    function dismiss(): void {
        searchField.clear();
        searchField.focus = false;
    }
    property int recentIndex: -1
    function reuseSearch(index: int): void {
        const query = SettingsUsage.recent[index];
        if (!query) return;
        searchField.text = query;
        searchField.forceActiveFocus();
        searchField.cursorPosition = query.length;
    }
    function focusSearch(): void { searchField.forceActiveFocus(); }
    readonly property var searchIndex: {
        const observedLanguage = Tr.language;
        return Search.createIndex((text, context) => context ? Tr.trCtx(text, context) : Tr.tr(text));
    }
    readonly property var searchResults: nState.searchQuery.trim().length
        ? Search.find(nState.searchQuery, null, searchIndex) : []

    function choose(result: var): void {
        if (!result)
            return;
        SettingsUsage.record(searchField.text);
        searchField.text = "";
        searchField.focus = false;
        nState.openPage(PageRegistry.pages[result.page].id);
        nState.subPageIdxStack = result.subpages;
        nState.searchTarget = result.target;
        nState.searchTargetText = result.match ? (result.context ? Tr.trCtx(result.match, result.context) : Tr.tr(result.match)) : "";
        nState.searchRequested();
    }

    SearchBar {
        id: searchField
        objectName: "settingsSearchField"

        anchors.fill: parent
        placeholderText: Tr.tr("Search settings")
        font: Tokens.font.body.medium

        bg.color: Colours.tPalette.m3surfaceContainerHigh
        bg.border.width: activeFocus ? 2 * Tokens.scale : GlobalConfig.appearance.highContrast ? 1 * Tokens.scale : 0
        bg.border.color: activeFocus ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
        searchIcon.fontStyle: Tokens.font.icon.medium
        searchIcon.anchors.leftMargin: Tokens.padding.largeIncreased
        clearIcon.font: Tokens.font.icon.medium
        clearIcon.padding: Tokens.padding.extraSmall

        Behavior on bg.border.color {
            CAnim {}
        }

        onTextChanged: {
            root.recentIndex = -1;
            root.nState.searchQuery = text;
            root.nState.searchResultIdx = 0;
        }
        onActiveFocusChanged: root.recentIndex = -1
        Keys.onTabPressed: event => {
            if (root.expanded) {
                root.dismiss();
                event.accepted = true;
            }
        }
        onAccepted: {
            if (history.visible) root.reuseSearch(root.recentIndex);
            else root.choose(root.searchResults[root.nState.searchResultIdx]);
        }
        Keys.onDownPressed: event => {
            if (history.visible) {
                const count = SettingsUsage.recent.length;
                root.recentIndex = (root.recentIndex+1)%count;
                event.accepted = true;
                return;
            }
            root.nState.searchResultIdx = Math.max(0, Math.min(root.searchResults.length - 1, root.nState.searchResultIdx + 1));
            event.accepted = true;
        }
        Keys.onUpPressed: event => {
            if (history.visible) {
                const count = SettingsUsage.recent.length;
                root.recentIndex = root.recentIndex<0 ? count-1 : (root.recentIndex+count-1)%count;
                event.accepted = true;
                return;
            }
            root.nState.searchResultIdx = Math.max(0, root.nState.searchResultIdx - 1);
            event.accepted = true;
        }
        Keys.onEscapePressed: event => {
            if (!text.length) focus=false;
            clear();
            event.accepted = true;
        }
    }

    StyledText {
        anchors.right: parent.right
        anchors.rightMargin: Tokens.padding.large
        anchors.verticalCenter: parent.verticalCenter
        visible: !searchField.activeFocus && !searchField.text && root.width > 390 * Tokens.scale
        font: Tokens.font.label.medium
        color: Colours.palette.m3onSurfaceVariant
        text: "Ctrl + F"
    }
    StyledRect {
        id: surface
        visible: root.expanded
        anchors.top: searchField.bottom
        anchors.topMargin: Tokens.spacing.small
        width: root.width
        height: Math.max(1, Math.min(root.availableHeight, 540 * Tokens.scale,
            Math.max(62 * Tokens.scale, history.visible ? history.contentHeight : results.contentHeight) + 2 * Tokens.padding.medium))
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerHigh
        border.width: Tokens.scale
        border.color: Colours.palette.m3outline
        MouseArea { anchors.fill: parent }
        Flickable {
            id: history
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            visible: !root.nState.searchOpen && SettingsUsage.recent.length > 0
            contentHeight: historyRows.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: historyRows
                width: parent.width
                spacing: Tokens.spacing.small
                StyledText { text: Tr.tr("Recent searches"); font: Tokens.font.label.medium }
                Repeater {
                    model: history.visible ? SettingsUsage.recent : []
                    TextButton {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        type: root.recentIndex === index ? TextButton.Filled : TextButton.Tonal
                        text: modelData
                        label.textFormat: Text.PlainText
                        label.elide: Text.ElideRight
                        label.maximumLineCount: 1
                        onClicked: root.reuseSearch(index)
                    }
                }
            }
        }
        SearchResults {
            id: results
            objectName: "settingsSearchResults"
            visible: root.nState.searchOpen
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            nState: root.nState
            results: root.searchResults
            onChosen: result => root.choose(result)
        }
    }
}
