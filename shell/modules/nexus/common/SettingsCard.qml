pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

ConnectedRect {
    id: root
    property string title
    property string description
    property string icon: "tune"
    property Component headerAction
    property string badge
    property bool collapsible: false
    property bool expanded: true
    property var expansionHandler: null
    function changeExpansion(value: bool): void {
        if (expansionHandler) expansionHandler(value);
        else expanded=value;
    }
    readonly property bool settingsCard: true
    readonly property real expansionExtent: viewport.animatedHeight
    property var motionPage: null
    property bool motionReady: false
    property bool segmentSyncQueued: false
    property var trackedSegmentChildren: []
    function disconnectSegmentChildren(): void {
        for (let i = 0; i < trackedSegmentChildren.length; ++i) {
            const c = trackedSegmentChildren[i];
            if (c && typeof c.visibleChanged?.disconnect === "function")
                c.visibleChanged.disconnect(root.queueSegmentSync);
        }
        trackedSegmentChildren = [];
    }
    function syncSegmentListeners(): void {
        disconnectSegmentChildren();
        const kids = body.children;
        const next = [];
        for (let i = 0; i < kids.length; ++i) {
            const c = kids[i];
            if (c && typeof c.visibleChanged?.connect === "function") {
                c.visibleChanged.connect(root.queueSegmentSync);
                next.push(c);
            }
        }
        trackedSegmentChildren = next;
    }
    function queueSegmentSync(): void {
        if (segmentSyncQueued) return;
        segmentSyncQueued = true;
        Qt.callLater(() => {
            segmentSyncQueued = false;
            if (!root || (motionPage && motionPage.pageDisposing)) return;
            const kids = body.children;
            let run = [];
            function flushRun() {
                const len = run.length;
                for (let j = 0; j < len; ++j) {
                    const row = run[j];
                    row.grouped = true;
                    row.autoFirst = (j === 0);
                    row.autoLast = (j === len - 1);
                }
                run = [];
            }
            for (let i = 0; i < kids.length; ++i) {
                const c = kids[i];
                if (!c || !c.visible) continue;
                if (c.settingsRow === true && !c.settingsCard) {
                    run.push(c);
                } else {
                    flushRun();
                }
            }
            flushRun();
        });
    }
    Component.onCompleted: Qt.callLater(() => {
        if (root) {
            root.motionReady = true;
            root.syncSegmentListeners();
            root.queueSegmentSync();
        }
    })
    function notifyLayoutMotion(running: bool): void {
        if (running) {
            for (let item = root.parent; item; item = item.parent) {
                if ("layoutAnimationChanged" in item) {
                    motionPage = item;
                    break;
                }
            }
        }
        if (motionPage && !motionPage.pageDisposing)
            motionPage.layoutAnimationChanged(root, running, false);
        if (!running)
            motionPage = null;
    }
    Component.onDestruction: {
        disconnectSegmentChildren();
        if (motionPage && !motionPage.pageDisposing)
            motionPage.layoutAnimationChanged(root, false, true);
    }
    default property alias contents: body.data
    readonly property alias spacing: body.spacing
    function expandForSearch(): bool {
        if (!collapsible || expanded)
            return false;
        changeExpansion(true);
        return true;
    }
    Layout.fillWidth: true
    first: true
    last: true
    implicitHeight: frame.implicitHeight
    color: "transparent"
    border.width: 0
    Layout.topMargin: parent instanceof SettingsColumn ? (parent as SettingsColumn).beforeSection(root) : 0
    readonly property ColumnLayout frame: ColumnLayout {
        parent: root
        width: root.width
        spacing: 0
        Item {
            Layout.fillWidth: true
            implicitHeight: root.collapsible ? Math.max(44 * Tokens.scale, heading.implicitHeight) : heading.implicitHeight
            visible: !!root.title || !!root.description || !!root.headerAction || root.collapsible
            transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
            StateLayer {
                id: pressArea1
                enabled: root.collapsible
                keyboardFocusable: true
                radius: Tokens.rounding.large
                Accessible.name: root.title
                Accessible.role: Accessible.Button
                Accessible.expanded: root.expanded
                onClicked: root.changeExpansion(!root.expanded)
            }
            RowLayout {
                id: heading
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Tokens.spacing.medium
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Tokens.spacing.extraSmall
                    StyledText {
                        Layout.fillWidth: true
                        text: root.title
                        Accessible.role: Accessible.Heading
                        textFormat: Text.PlainText
                        font: Tokens.font.title.medium
                        color: Colours.palette.m3onSurface
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: !!root.description
                        text: root.description
                        textFormat: Text.PlainText
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }
                }
                StyledRect {
                    visible: !!root.badge
                    implicitWidth: Math.min(root.width * 0.35, badgeText.implicitWidth + Tokens.padding.medium * 2)
                    implicitHeight: badgeText.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3surfaceContainerHighest
                    StyledText {
                        id: badgeText
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - Tokens.padding.medium * 2)
                        elide: Text.ElideRight
                        text: root.badge
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }
                Loader {
                    visible: active
                    active: !!root.headerAction
                    sourceComponent: root.headerAction
                }
                MaterialIcon {
                    visible: root.collapsible
                    text: "expand_more"
                    color: Colours.palette.m3onSurfaceVariant
                    rotation: root.expanded ? 180 : 0
                    Behavior on rotation {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }
            }
        }
        Item {
            id: viewport
            Layout.fillWidth: true
            // Animate a pixel extent so content updates retarget from the
            // current height instead of multiplying by a changing natural size.
            readonly property real fullHeight: body.implicitHeight + (heading.visible ? Tokens.spacing.small : 0)
            property real animatedHeight: !root.collapsible || root.expanded ? fullHeight : 0
            readonly property real reveal: root.collapsible ? Math.max(0, Math.min(1, animatedHeight / Math.max(1, fullHeight))) : 1
            implicitHeight: animatedHeight
            visible: !root.collapsible || animatedHeight > 0
            enabled: !root.collapsible || root.expanded
            clip: root.collapsible
            Behavior on animatedHeight {
                enabled: root.collapsible && root.motionReady
                Anim {
                    id: heightMotion
                    type: Anim.Emphasized
                    duration: GlobalConfig.appearance.reducedMotion ? 0 : Tokens.anim.durations.expressiveDefaultSpatial
                    onRunningChanged: root.notifyLayoutMotion(running)
                }
            }
            ColumnLayout {
                id: body
                anchors.left: parent.left
                anchors.right: parent.right
                y: heading.visible ? viewport.reveal * Tokens.spacing.small : 0
                spacing: Tokens.spacing.small
                onChildrenChanged: { root.syncSegmentListeners(); root.queueSegmentSync(); }
                opacity: !root.collapsible || root.expanded ? 1 : 0
                Behavior on opacity {
                    enabled: root.collapsible
                    Anim { type: Anim.DefaultEffects }
                }
            }
        }
    }
}
