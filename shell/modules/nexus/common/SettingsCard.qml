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
    Component.onCompleted: Qt.callLater(() => { if (root) root.motionReady = true; })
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
    readonly property real inset: Tokens.padding.extraSmall
    implicitHeight: frame.implicitHeight + inset * 2
    color: "transparent"
    border.width: 0
    Layout.topMargin: Tokens.spacing.small
    readonly property ColumnLayout frame: ColumnLayout {
        parent: root
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.inset
        spacing: 0
        Item {
            Layout.fillWidth: true
            implicitHeight: heading.implicitHeight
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
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Tokens.spacing.medium
                SettingsEmblem {
                    visible: root.width > 340 * Tokens.scale
                    symbol: root.icon
                    extent: 36 * Tokens.scale
                    tone: 1
                    emphasized: root.collapsible && pressArea1.containsMouse
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 4 * Tokens.scale
                    StyledText {
                        Layout.fillWidth: true
                        text: root.title
                        Accessible.role: Accessible.Heading
                        textFormat: Text.PlainText
                        font: Tokens.font.title.medium
                        color: Colours.palette.m3primary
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
                    implicitWidth: badgeText.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: badgeText.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3secondaryContainer
                    StyledText {
                        id: badgeText
                        anchors.centerIn: parent
                        text: root.badge
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSecondaryContainer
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
            readonly property real fullHeight: body.implicitHeight + Tokens.spacing.medium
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
                y: Tokens.spacing.medium - (1 - viewport.reveal) * 8 * Tokens.scale
                spacing: 4 * Tokens.scale
                opacity: !root.collapsible || root.expanded ? 1 : 0
                Behavior on opacity {
                    enabled: root.collapsible
                    Anim { type: Anim.DefaultEffects }
                }
            }
        }
    }
}
