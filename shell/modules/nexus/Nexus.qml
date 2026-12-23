pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.I18n
import qs.modules.nexus.common
import qs.modules.nexus.navpane
import Hyprstack.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus

Item {
    id: root

    readonly property NexusState nState: NexusState {
        id: nStateObject
        categoriesVisible: !root.narrowNavigation

        onClose: root.close()
    }
    property bool navigationExpanded: false
    readonly property bool narrowNavigation: width < 900 * Tokens.scale
    readonly property bool compactNavigation: narrowNavigation && !navigationExpanded
    readonly property bool drawer: narrowNavigation && navigationExpanded
    readonly property bool shallow: height < 440 * Tokens.scale
    readonly property bool hideRail: width < 680 * Tokens.scale
    readonly property real gutter: shallow ? Tokens.padding.extraSmall : width < 740 * Tokens.scale ? Tokens.padding.small : Tokens.padding.large
    readonly property real railWidth: hideRail ? 0 : 80 * Tokens.scale
    readonly property real sidebarWidth: Math.min(Tokens.sizes.nexus.maxNavWidth, 312 * Tokens.scale,
        Math.round(width * (narrowNavigation ? 0.8 : 0.28)))
    onNarrowNavigationChanged: navigationExpanded = false

    signal close

    // Layer-shell reservations are logical pixels, just like QScreen geometry.
    // Do not impose a client minimum larger than the remaining work area.
    readonly property var output: Hypr.monitors.values.find(m => m.name === nStateObject.screen?.name)?.lastIpcObject
    readonly property var reserved: output?.reserved ?? [0, 0, 0, 0]
    readonly property real availableWidth: Math.max(1, Math.floor((nStateObject.screen?.width ?? 1280)
        - (reserved[0] ?? 0) - (reserved[2] ?? 0) - Tokens.padding.extraLarge * 2))
    readonly property real availableHeight: Math.max(1, Math.floor((nStateObject.screen?.height ?? 720)
        - (reserved[1] ?? 0) - (reserved[3] ?? 0) - Tokens.padding.extraLarge * 2))
    implicitWidth: Math.min(availableWidth, Math.max(Tokens.sizes.nexus.minWidth, Math.round(implicitHeight * Tokens.sizes.nexus.ratio)))
    implicitHeight: Math.round(Math.min(940 * Tokens.scale, availableHeight,
        Math.max(Tokens.sizes.nexus.minHeight, (nStateObject.screen?.height ?? 720) * Tokens.sizes.nexus.heightMult * 1.13)))

    // The toolbar is outside the page stack. A search never shrinks a form.
    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surface
    }
    RowLayout {
        id: toolbar
        z: 5
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: root.gutter
        spacing: Tokens.spacing.small
        IconButton {
            visible: root.narrowNavigation
            icon: root.drawer ? "menu_open" : "menu"
            type: IconButton.Text
            Accessible.name: root.drawer ? Tr.tr("Collapse navigation") : Tr.tr("Expand navigation")
            onClicked: { search.dismiss(); root.navigationExpanded = !root.navigationExpanded; }
        }
        IconButton {
            visible: !root.narrowNavigation || root.nState.canGoBack
            icon: "arrow_back"
            type: IconButton.Text
            disabled: !root.nState.canGoBack
            onClicked: root.nState.goBack()
            SettingsHint { showing: parent.hovered && !parent.pressed; message: Tr.tr("Back") + "  ·  Alt + ←" }
        }
        StyledText {
            visible: !root.narrowNavigation
            Layout.preferredWidth: Math.max(0, root.sidebarWidth - 64 * Tokens.scale)
            text: Tr.tr("Settings")
            font: Tokens.font.title.large
            elide: Text.ElideRight
        }
        NavPane {
            id: search
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 640 * Tokens.scale
            Layout.maximumWidth: 680 * Tokens.scale
            nState: root.nState
            availableHeight: root.height - toolbar.height - 3 * root.gutter
            onExpandedChanged: if (expanded) root.navigationExpanded = false
        }
        Item { visible: !root.narrowNavigation; Layout.fillWidth: true; Layout.preferredWidth: 150 * Tokens.scale }
        IconButton {
            icon: root.nState.isWindow ? "close" : "pip"
            type: IconButton.Text
            inactiveOnColour: hovered && root.nState.isWindow ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
            onClicked: {
                if (!root.nState.isWindow) WindowFactory.create();
                root.close();
            }
        }
    }
    StyledRect {
        id: canvas
        anchors.top: toolbar.bottom
        anchors.topMargin: root.gutter
        anchors.left: parent.left
        anchors.leftMargin: (root.narrowNavigation ? root.railWidth : root.sidebarWidth) + root.gutter
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: root.gutter
        anchors.bottomMargin: root.gutter
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerLow
        Pages {
            anchors.fill: parent
            anchors.margins: parent.width < 560 * Tokens.scale ? Tokens.padding.medium : Tokens.padding.extraLarge
            anchors.topMargin: root.shallow ? Tokens.padding.extraSmall : anchors.margins
            anchors.bottomMargin: root.shallow ? Tokens.padding.extraSmall : anchors.margins
            nState: root.nState
        }
    }
    Rectangle {
        z: 1
        visible: root.drawer
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3scrim, 0.44)
        MouseArea { anchors.fill: parent; onClicked: root.navigationExpanded = false }
    }
    StyledRect {
        id: sidebar
        z: 2
        anchors.top: canvas.top
        anchors.bottom: canvas.bottom
        anchors.left: parent.left
        visible: !root.hideRail || root.drawer
        width: root.compactNavigation ? root.railWidth : root.sidebarWidth + (root.drawer ? root.gutter : 0)
        color: root.drawer ? Colours.palette.m3surface : "transparent"
        radius: Tokens.rounding.extraLarge
        clip: true
        Behavior on width { enabled: root.narrowNavigation && !GlobalConfig.appearance.reducedMotion; Anim { type: Anim.FastEffects } }
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: root.gutter
            anchors.rightMargin: root.compactNavigation ? 0 : Tokens.padding.small
            anchors.topMargin: Tokens.padding.small
            spacing: Tokens.spacing.small
            AccountLink {
                visible: !root.compactNavigation
                Layout.fillWidth: true
                onClicked: { root.navigationExpanded = false; root.nState.openPage("accounts"); }
            }
            NavLocations {
                Layout.fillWidth: true
                Layout.fillHeight: true
                compact: root.compactNavigation
                nState: root.nState
                onChosen: root.navigationExpanded = false
            }
        }
    }
    MouseArea {
        z: 4
        anchors.fill: parent
        visible: search.expanded
        onClicked: search.dismiss()
    }
    Shortcut {
        sequences: [StandardKey.Find, "Ctrl+E"]
        enabled: root.visible
        onActivated: { root.navigationExpanded = false; search.focusSearch(); }
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.drawer
        onActivated: root.navigationExpanded = false
    }
    Shortcut {
        sequence: "Alt+Left"
        enabled: root.visible && root.nState.canGoBack && !search.expanded
        onActivated: root.nState.goBack()
    }
}
