pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus

ColumnLayout {
    id: root

    required property string title
    required property NexusState nState
    readonly property var pageInfo: nState.showingSection ? PageRegistry.section(nState.sectionId) : PageRegistry.pages.find(p => p.label === title) ?? PageRegistry.pages[nState.currentPageIdx] ?? ({})
    property string pageIcon: pageInfo.icon ?? "tune"
    property string pageDescription: isSubPage ? (pageInfo.label ?? "") : (pageInfo.description ?? "")
    property bool isSubPage: nState.subPageIdxStack.length > 0
    readonly property int cappedWidth: Math.min(Tokens.sizes.nexus.maxContentWidth, width)
    readonly property alias flickable: flickable
    readonly property bool narrowHeader: width < 440 * Tokens.scale
    readonly property bool compactHeader: height < 420 * Tokens.scale

    default property Item contentChild
    property bool explicitWheelScrolling: Onboarding.running
    property Item searchHighlight
    property int searchAttempts
    property real settledContentHeight: 0
    property real preferredContentY: -flickable.topMargin

    property bool pageDisposing: false
    Component.onDestruction: pageDisposing = true
    property var layoutAnimations: []
    property real animatedLayoutBase: 0

    function syncLayoutAnimationFrame(): void {
        let height = animatedLayoutBase;
        for (const entry of layoutAnimations) {
            // A parent card already includes the motion of nested cards.
            let nested = false;
            for (let parent = entry.item?.parent; parent; parent = parent.parent)
                if (layoutAnimations.some(other => other.item === parent)) {
                    nested = true;
                    break;
                }
            if (!nested && entry.item)
                height += entry.item.expansionExtent - entry.start;
        }
        settledContentHeight = Math.max(0, height);
        const maximum = Math.max(-flickable.topMargin, settledContentHeight - flickable.height + flickable.bottomMargin);
        if (!flickable.dragging && flickable.contentY > maximum)
            flickable.contentY = maximum;
    }
    function layoutAnimationChanged(item: Item, running: bool, destroying: bool): void {
        const wasRunning = layoutAnimations.length > 0;
        if (wasRunning && !destroying)
            syncLayoutAnimationFrame();
        animatedLayoutBase = wasRunning ? settledContentHeight : (contentChild?.implicitHeight ?? 0);
        const next = layoutAnimations.filter(entry => entry.item && entry.item !== item);
        if (running)
            next.push({item: item, start: item.expansionExtent});
        for (const entry of next)
            entry.start = entry.item.expansionExtent;
        layoutAnimations = next;
        if (next.length > 0)
            contentLayoutSettled.stop();
        else if (wasRunning)
            contentLayoutSettled.restart();
    }
    readonly property FrameAnimation layoutMotionFrames: FrameAnimation {
        running: root.layoutAnimations.length > 0
        onTriggered: root.syncLayoutAnimationFrame()
    }

    // Repeaters briefly remove their delegates when a refreshed model arrives.
    // Keep that intermediate layout from clamping the current scroll position.
    readonly property FrameAnimation contentLayoutSettled: FrameAnimation {
        property real sampledHeight: -1
        property int stableFrames: 0
        onTriggered: {
            const height = root.contentChild?.implicitHeight ?? 0;
            if (currentFrame === 1 || height !== sampledHeight) {
                sampledHeight = height;
                stableFrames = 0;
            } else {
                stableFrames++;
            }
            // Wait for layout polish as well as a quiet update interval.
            if (elapsedTime >= 0.064 && stableFrames >= 2) {
                root.settledContentHeight = height;
                const maximum = Math.max(-flickable.topMargin, height - flickable.height + flickable.bottomMargin);
                flickable.contentY = Math.max(-flickable.topMargin, Math.min(maximum, root.preferredContentY));
                stop();
            }
        }
    }

    onContentChildChanged: contentLayoutSettled.restart()

    Connections {
        target: root.contentChild
        function onImplicitHeightChanged(): void {
            if (root.layoutAnimations.length === 0)
                root.contentLayoutSettled.restart();
        }
    }

    function revealSearchTarget(): bool {
        if (!nState.searchTarget && !nState.searchTargetText)
            return true;
        if (contentLayoutSettled.running || layoutAnimations.length > 0)
            return false;
        const sheets = [];
        function find(item) {
            if (item.dialog instanceof SettingsSheet) {
                const child = find(item.dialog.body);
                if (child) {
                    sheets.unshift(item);
                    return child;
                }
            }
            if (root.nState.searchTarget ? item.objectName === root.nState.searchTarget : item.text === root.nState.searchTargetText || item.label === root.nState.searchTargetText || item.label?.text === root.nState.searchTargetText || item.title === root.nState.searchTargetText)
                return item;
            for (const child of item.children ?? []) {
                const result = find(child);
                if (result)
                    return result;
            }
            return null;
        }
        const item = find(contentChild);
        if (!item)
            return false;
        if (sheets.length) {
            for (const form of sheets)
                if (form.expandForSearch()) return false;
            const dialog = sheets[sheets.length - 1].dialog;
            if (!dialog.opened || item.height <= 0) return false;
            dialog.reveal(item);
            return true;
        }
        let expanded = false;
        for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent)
            if (typeof ancestor.expandForSearch === "function")
                expanded = ancestor.expandForSearch() || expanded;
        if (expanded || item.height <= 0 || flickable.height <= 0)
            return false;
        // A translated description can make a row taller than the viewport.
        // In that case reveal its actual control instead of clipping its end.
        const focusItem = item.height > flickable.height && item.searchFocusItem ? item.searchFocusItem : item;
        const point = focusItem.mapToItem(flickable.contentItem, 0, 0);
        flickable.cancelFlick();
        flickable.contentY = Math.max(-flickable.topMargin, Math.min(Math.max(-flickable.topMargin, flickable.contentHeight - flickable.height + flickable.bottomMargin), point.y - (flickable.height - focusItem.height) / 2));
        searchHighlight = item;
        highlightExpiry.restart();
        return true;
    }

    Component.onCompleted: {
        contentLayoutSettled.restart();
        if (nState.searchTarget || nState.searchTargetText)
            searchRetry.start();
    }

    readonly property Timer searchRetry: Timer {
        interval: 50
        repeat: true
        onTriggered: {
            if (root.revealSearchTarget() || ++root.searchAttempts >= 20)
                stop();
        }
    }

    readonly property Timer highlightExpiry: Timer {
        interval: 2500
        onTriggered: root.searchHighlight = null
    }

    spacing: Tokens.spacing.large

    SettingsBreadcrumbs {
        visible: !root.compactHeader && (root.nState.sectionId !== "home" || !root.nState.showingSection)
        Layout.fillWidth: true
        nState: root.nState
        title: root.title
        detail: root.isSubPage
    }

    StyledRect {
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + (root.compactHeader ? Tokens.padding.small : Tokens.padding.large) * 2
        radius: Tokens.rounding.extraLarge
        color: GlobalConfig.appearance.highContrast ? Colours.palette.m3surfaceContainer : Qt.alpha(Colours.palette.m3primaryContainer, 0.34)
        RowLayout {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.compactHeader ? Tokens.padding.small : Tokens.padding.large
            spacing: Tokens.spacing.medium
            IconButton {
                visible: root.isSubPage || root.nState.canGoBack
                icon: "arrow_back"
                SettingsHint { message: Tr.tr("Back") + "  ·  Alt + ←"; showing: parent.hovered && !parent.pressed }
                type: IconButton.Tonal
                isRound: true
                Accessible.name: Tr.tr("Back")
                onClicked: root.nState.goBack()
            }
            SettingsEmblem {
                visible: !root.compactHeader && !root.narrowHeader
                symbol: root.pageIcon
                extent: 56 * Tokens.scale
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4 * Tokens.scale
                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    font: root.compactHeader || root.narrowHeader ? Tokens.font.title.medium : Tokens.font.headline.small
                    wrapMode: root.compactHeader ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                    elide: root.compactHeader ? Text.ElideRight : Text.ElideNone
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: !root.compactHeader && !!root.pageDescription
                    text: root.pageDescription
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
            }
            IconButton {
                objectName:"settingsPinButton"
                SettingsHint { message: parent.Accessible.name; showing: parent.hovered && !parent.pressed }
                visible: !root.nState.showingSection && !root.isSubPage
                readonly property string pageId: PageRegistry.pages[root.nState.currentPageIdx]?.id ?? ""
                readonly property bool pinned: GlobalConfig.utilities.comfort.settingsPins.includes(pageId)
                enabled: pinned || GlobalConfig.utilities.comfort.settingsPins.length < 12
                icon: pinned ? "keep" : "keep_off"
                type: IconButton.Text
                Accessible.name: pinned ? Tr.tr("Unpin from settings home") : Tr.tr("Pin to settings home")
                onClicked: {
                    const values = GlobalConfig.utilities.comfort.settingsPins.filter(id=>id!==pageId);
                    if(!pinned && values.length<12)values.push(pageId);
                    GlobalConfig.utilities.comfort.settingsPins=values;
                }
            }
        }
    }

    VerticalFadeFlickable {
        id: flickable
        fadeAmount:Math.min(0.1,24*Tokens.scale/Math.max(1,height))

        Layout.fillWidth: true
        Layout.fillHeight: true

        Layout.topMargin: -topMargin
        topMargin: Tokens.padding.large
        bottomMargin: Tokens.padding.extraLarge

        onContentYChanged: {
            if (!root.contentLayoutSettled.running || dragging)
                root.preferredContentY = contentY;
        }
        StyledScrollBar.vertical: StyledScrollBar {flickable:root.flickable;visible:root.explicitWheelScrolling;shouldBeActive:root.explicitWheelScrolling}
        contentHeight: root.settledContentHeight
        contentItem.children: [root.contentChild, searchOutline]

        Rectangle {
            id: searchOutline
            visible: root.searchHighlight !== null
            x: root.searchHighlight?.mapToItem(flickable.contentItem, 0, 0).x ?? 0
            y: root.searchHighlight?.mapToItem(flickable.contentItem, 0, 0).y ?? 0
            width: root.searchHighlight?.width ?? 0
            height: root.searchHighlight?.height ?? 0
            radius: Tokens.rounding.medium
            color: "transparent"
            border.width: 2 * Tokens.scale
            border.color: Colours.palette.m3primary
            z: 10
        }

        WheelHandler {
            enabled: root.explicitWheelScrolling
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            acceptedModifiers: Qt.NoModifier
            onWheel: event => {
                const delta = event.pixelDelta.y || event.angleDelta.y / 120 * 64 * Tokens.scale;
                const minimum = -flickable.topMargin;
                const maximum = Math.max(minimum, flickable.contentHeight - flickable.height + flickable.bottomMargin);
                if (!delta || maximum <= minimum) { event.accepted = false; return; }
                flickable.cancelFlick();
                flickable.contentY = Math.max(minimum, Math.min(maximum, flickable.contentY - delta));
                root.preferredContentY = flickable.contentY;
                event.accepted = true;
            }
        }
        TapHandler {
            onTapped: flickable.focus = true
        }
    }
}
