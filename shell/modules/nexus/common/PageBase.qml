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
    property string pageDescription: isSubPage ? "" : (pageInfo.description ?? "")
    property bool isSubPage: nState.subPageIdxStack.length > 0
    readonly property int cappedWidth: Math.max(0, Math.min(Tokens.sizes.nexus.maxContentWidth, width - 2 * Tokens.spacing.small))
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
                if (root.searchHighlight?.visible)
                    root.positionSearchHighlight();
                else
                    flickable.contentY = Math.max(-flickable.topMargin, Math.min(maximum, root.preferredContentY));
                stop();
            }
        }
    }

    onContentChildChanged: contentLayoutSettled.restart()

    Connections {
        target: root.contentChild
        function onWidthChanged(): void {
            if (root.searchHighlight && root.layoutAnimations.length === 0)
                root.contentLayoutSettled.restart();
        }
        function onImplicitHeightChanged(): void {
            if (root.layoutAnimations.length === 0)
                root.contentLayoutSettled.restart();
        }
    }

    // Index only visible groups, not their controls, popup contents or list
    // delegates. Keep references to the actual rows so jumping preserves edits.
    readonly property var outline: {
        const entries = [];
        function collect(container, depth) {
            for (const child of container?.children ?? []) {
                if (!child.visible) continue;
                if (child instanceof SettingsCard || child instanceof SettingsForm || child instanceof FeedbackSettings) {
                    const caption = child instanceof FeedbackSettings ? child.label : child.title;
                    if (caption) entries.push({item:child, caption, icon:child.icon || "tune"});
                } else if (depth && child instanceof GridLayout) {
                    collect(child, depth - 1);
                }
            }
        }
        if (!root.nState.showingSection) collect(root.contentChild, 1);
        return entries;
    }
    function jumpTo(section: var): void {
        if (!section?.visible) return;
        searchHighlight = null;
        const top = section.mapToItem(flickable.contentItem, 0, 0).y - flickable.topMargin;
        flickable.cancelFlick();
        root.preferredContentY = Math.max(-flickable.topMargin, Math.min(top,
            flickable.contentHeight - flickable.height + flickable.bottomMargin));
        flickable.contentY = root.preferredContentY;
        if (section instanceof SettingsForm) section.changeExpansion(true);
        else if (section instanceof SettingsCard && section.collapsible && !section.expanded)
            section.changeExpansion(true);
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
        flickable.cancelFlick();
        searchHighlight = item;
        positionSearchHighlight();
        highlightExpiry.restart();
        return true;
    }

    // mapToItem does not track movement of ancestors. A section above a
    // search result can populate asynchronously and displace the whole row.
    function positionSearchHighlight(): void {
        const item = searchHighlight;
        const origin = item.mapToItem(flickable.contentItem, 0, 0);
        searchOutline.x = origin.x;
        searchOutline.y = origin.y;
        // A translated description can make a row taller than the viewport.
        // In that case reveal its actual control instead of clipping its end.
        const focusItem = item.height > flickable.height && item.searchFocusItem ? item.searchFocusItem : item;
        const point = focusItem === item ? origin : focusItem.mapToItem(flickable.contentItem, 0, 0);
        const maximum = flickable.contentHeight - flickable.height + flickable.bottomMargin;
        preferredContentY = Math.max(-flickable.topMargin, Math.min(maximum, point.y - (flickable.height - focusItem.height) / 2));
        flickable.contentY = preferredContentY;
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

    spacing: root.compactHeader ? Tokens.spacing.small : Tokens.spacing.large

    SettingsBreadcrumbs {
        visible: !root.compactHeader && !root.nState.showingSection && (root.isSubPage || !root.nState.categoriesVisible)
        Layout.fillWidth: true
        Layout.maximumWidth: root.cappedWidth
        Layout.alignment: Qt.AlignHCenter
        nState: root.nState
        title: root.title
        detail: root.isSubPage
    }

    Item {
        visible: !root.nState.showingSection || root.nState.sectionId !== "home"
        Layout.fillWidth: true
        Layout.maximumWidth: root.cappedWidth
        Layout.alignment: Qt.AlignHCenter
        implicitHeight: header.implicitHeight
        RowLayout {
            id: header
            anchors.fill: parent
            spacing: Tokens.spacing.medium
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4 * Tokens.scale
                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    font: root.compactHeader ? Tokens.font.title.medium : root.narrowHeader ? Tokens.font.title.large : Tokens.font.headline.medium
                    wrapMode: root.compactHeader ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                    elide: root.compactHeader ? Text.ElideRight : Text.ElideNone
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: !root.compactHeader && !!root.pageDescription && root.pageDescription !== root.title && root.pageDescription !== root.pageInfo.description && !root.nState.showingSection
                    text: root.pageDescription
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
            }
            IconButton {
                id: sections
                objectName: "settingsContents"
                readonly property var related: root.nState.showingSection || root.isSubPage ? []
                    : PageRegistry.entries(PageRegistry.relatedPages[root.pageInfo.id] ?? [])
                readonly property bool hasOutline: root.outline.length >= 2
                visible: (hasOutline || related.length > 0) && root.width >= 320 * Tokens.scale
                property bool browsing: false
                icon: "list"
                type: IconButton.Text
                Accessible.name: hasOutline ? Tr.tr("On this page") : Tr.tr("Related settings")
                SettingsHint { showing: sections.hovered && !sections.pressed; message: sections.Accessible.name }
                onClicked: browsing = true
                SettingsSheet {
                    title: sections.Accessible.name
                    requested: sections.browsing
                    onDismissed: sections.browsing = false
                    Repeater {
                        model: sections.browsing && sections.hasOutline ? root.outline : []
                        NavRow {
                            required property var modelData
                            required property int index
                            objectName: "jump-" + (modelData.item.objectName || index)
                            text: modelData.caption
                            icon: modelData.icon
                            onClicked: {
                                const destination = modelData.item;
                                sections.browsing = false;
                                root.jumpTo(destination);
                            }
                        }
                    }
                    StyledText {
                        visible: sections.hasOutline && sections.related.length > 0
                        Layout.topMargin: Tokens.spacing.medium
                        text: Tr.tr("Related settings")
                        font: Tokens.font.title.medium
                    }
                    Repeater {
                        model: sections.browsing ? sections.related : []
                        NavRow {
                            required property var modelData
                            objectName: "related-" + modelData.id
                            text: modelData.label
                            icon: modelData.icon
                            onClicked: {
                                const page = modelData.id;
                                sections.browsing = false;
                                root.nState.openPage(page);
                            }
                        }
                    }
                }
            }
            Loader {
                active: !root.isSubPage && !root.nState.showingSection && !!topic
                visible: active
                readonly property string topic: ({display:"displays", keyboard:"keyboard", storage:"storage",
                    windows:"windows", appearance:"themes"})[root.pageInfo.id] ?? ""
                id: demo
                sourceComponent: SettingsDemoButton { topic: demo.topic; heading: root.title }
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
            if (!root.contentLayoutSettled.running || dragging || (moving && root.searchHighlight)) {
                if (root.searchHighlight && Math.abs(root.preferredContentY - contentY) > 1)
                    root.searchHighlight = null;
                root.preferredContentY = contentY;
            }
        }
        StyledScrollBar.vertical: StyledScrollBar {
            flickable: root.flickable
            shouldBeActive: root.explicitWheelScrolling || root.flickable.moving
        }
        contentHeight: root.settledContentHeight
        contentItem.children: [root.contentChild, searchOutline]

        Rectangle {
            id: searchOutline
            objectName: "settingsSearchOutline"
            visible: root.searchHighlight?.visible ?? false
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
