pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

ColumnLayout {
    id: root

    required property var client
    property bool moveToWsExpanded
    onMoveToWsExpandedChanged: if (moveToWsExpanded) wsGrid.showCurrent()
    property bool confirming: false
    readonly property bool canMove: !!client && !client.lastIpcObject.pinned && Hypr.layoutMode !== "canvas"
    onClientChanged: confirming = false
    onVisibleChanged: if (!visible) confirming = false
    onCanMoveChanged: if (!canMove) moveToWsExpanded = false

    anchors.fill: parent
    spacing: Tokens.spacing.small

    RowLayout {
        visible: root.canMove
        Layout.topMargin: Tokens.padding.large
        Layout.leftMargin: Tokens.padding.large
        Layout.rightMargin: Tokens.padding.large

        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Move to workspace")
            elide: Text.ElideRight
        }

        StyledRect {
            color: Colours.palette.m3primary
            radius: Tokens.rounding.medium

            implicitWidth: moveToWsIcon.implicitWidth + Tokens.padding.small
            implicitHeight: moveToWsIcon.implicitHeight + Tokens.padding.extraSmall

            transform: ButtonPress { input: pressArea2; down: pressArea2.motionPressed }
            StateLayer {
                id: pressArea2
                objectName: "inspectorWorkspaces"
                color: Colours.palette.m3onPrimary
                keyboardFocusable: true
                Accessible.name: Tr.tr("Move to workspace")
                onClicked: root.moveToWsExpanded = !root.moveToWsExpanded
            }

            MaterialIcon {
                id: moveToWsIcon

                anchors.centerIn: parent

                animate: true
                text: root.moveToWsExpanded ? "expand_more" : "keyboard_arrow_right"
                color: Colours.palette.m3onPrimary
                fontStyle: Tokens.font.icon.large
            }
        }
    }

    GridLayout {
        id: wsGrid
        readonly property var output: root.client?.monitor ?? Hypr.focusedMonitor
        readonly property int currentNumber: Hypr.workspaceNumber(root.client?.workspace?.id ?? 1, output)
        // Keep only one group of delegates alive. Overflow desktops may have
        // sparse physical IDs, so include only real destinations beyond the bank.
        readonly property int bank: Hypr.perMonitorWorkspaces ? Hypr.workspaceCount : Math.max(10, Hypr.workspaceCount)
        readonly property var extra: {
            if (!root.moveToWsExpanded || !output) return [];
            const slots = Hypr.desktopSlots[output.name] ?? {};
            const order = Hypr.desktopOrders[output.name];
            const ids = new Set(Array.isArray(order) ? order : []);
            for (const ws of Hypr.workspaces.values)
                if (ws.id > 0 && ws.monitor === output) ids.add(ws.id);
            const numbers = new Set();
            for (const [key, id] of Object.entries(slots)) {
                if (ids.delete(id) && Number(key) > bank) numbers.add(Number(key));
            }
            if (!Hypr.perMonitorWorkspaces)
                for (const id of ids) if (id > bank) numbers.add(id);
            return Array.from(numbers).sort((a,b) => a - b);
        }
        readonly property int total: bank + extra.length
        readonly property int lastPage: Math.floor((total - 1) / 10)
        property int page: 0
        onLastPageChanged: if (page > lastPage) page = lastPage
        function showCurrent(): void {
            const position = currentNumber <= bank ? currentNumber - 1 : bank + extra.indexOf(currentNumber);
            page = Math.max(0, Math.min(lastPage, Math.floor(position / 10)));
        }
        function numberAt(offset: int): int {
            return offset < bank ? offset + 1 : extra[offset - bank] ?? 0;
        }
        visible: root.canMove && opacity > 0

        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.large
        Layout.rightMargin: Tokens.padding.large
        Layout.bottomMargin: root.moveToWsExpanded ? Tokens.spacing.medium : 0
        Layout.minimumHeight: 0
        Layout.preferredHeight: root.moveToWsExpanded ? implicitHeight : 0
        enabled: root.moveToWsExpanded
        opacity: root.moveToWsExpanded ? 1 : 0
        clip: true

        rowSpacing: Tokens.spacing.small
        columnSpacing: Tokens.spacing.small
        columns: width < 240 * Tokens.scale ? 3 : 5

        Behavior on Layout.bottomMargin {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on Layout.preferredHeight {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        RowLayout {
            visible: wsGrid.lastPage > 0
            Layout.columnSpan: wsGrid.columns
            Layout.fillWidth: true
            Button {
                objectName: "inspectorPrevious"
                text: "‹"
                accessibleLabel: Tr.tr("Previous workspace group")
                disabled: wsGrid.page === 0
                onClicked: if (wsGrid.page > 0) wsGrid.page--
            }
            StyledText {
                text: (wsGrid.page + 1) + " / " + (wsGrid.lastPage + 1)
                font: Tokens.font.label.large
            }
            Button {
                objectName: "inspectorNext"
                text: "›"
                accessibleLabel: Tr.tr("Next workspace group")
                disabled: wsGrid.page >= wsGrid.lastPage
                onClicked: if (wsGrid.page < wsGrid.lastPage) wsGrid.page++
            }
        }

        Repeater {
            model: root.moveToWsExpanded ? Math.min(10, wsGrid.total - wsGrid.page * 10) : 0

            Button {
                required property int index
                readonly property int number: wsGrid.numberAt(wsGrid.page * 10 + index)
                objectName: "inspectorSlot" + number
                readonly property int wsId: Hypr.workspaceTarget(number, wsGrid.output)
                readonly property bool isCurrent: root.client?.workspace?.id === wsId

                onClicked: {
                    if (!root.canMove || number < 1 || isCurrent) return;
                    if (Hypr.usingLua) Hypr.windowAction("move-desktop:" + number, root.client);
                    else Hypr.dispatch(`movetoworkspace ${wsId},address:0x${root.client.address}`);
                }

                color: isCurrent ? Colours.tPalette.m3surfaceContainerHighest : Colours.palette.m3tertiaryContainer
                foregroundColor: isCurrent ? Colours.palette.m3onSurface : Colours.palette.m3onTertiaryContainer
                text: number
                disabled: isCurrent
            }
        }
    }

    GridLayout {
        id: actions
        columns: width < 300 * Tokens.scale ? 1 : 2
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.large
        Layout.rightMargin: Tokens.padding.large
        Layout.bottomMargin: Tokens.padding.large

        rowSpacing: Tokens.spacing.small
        columnSpacing: Tokens.spacing.small

        Button {
            color: Colours.palette.m3secondaryContainer
            foregroundColor: Colours.palette.m3onSecondaryContainer
            text: root.client?.lastIpcObject.floating ? Tr.tr("Tile") : Tr.tr("Float")
            onClicked: {
                if (Hypr.usingLua) Hypr.windowAction("toggle-floating", root.client);
                else Hypr.dispatch(`togglefloating address:0x${root.client?.address}`);
            }
        }

        Loader {
            asynchronous: true
            active: root.client?.lastIpcObject.floating ?? false
            visible: active
            Layout.fillWidth: true

            sourceComponent: Button {
                color: Colours.palette.m3secondaryContainer
                foregroundColor: Colours.palette.m3onSecondaryContainer
                text: root.client?.lastIpcObject.pinned ? Tr.tr("Unpin") : Tr.tr("Pin")
                onClicked: {
                    if (Hypr.usingLua) Hypr.windowAction("toggle-pin", root.client);
                    else Hypr.dispatch(`pin address:0x${root.client?.address}`);
                }
            }
        }

        Button {
            objectName: "inspectorClose"
            text: Tr.tr("Close window")
            color: Colours.palette.m3secondaryContainer
            foregroundColor: Colours.palette.m3onSecondaryContainer
            onClicked: {
                if (Hypr.usingLua) Hypr.windowAction("close", root.client);
                else if (root.client) Hypr.dispatch(`closewindow address:0x${root.client.address}`);
            }
        }

        Button {
            objectName: "inspectorForce"
            visible: Hypr.usingLua && !!root.client && Number(root.client.lastIpcObject.pid) !== Quickshell.processId
            color: Colours.palette.m3errorContainer
            foregroundColor: Colours.palette.m3onErrorContainer
            text: root.confirming ? Tr.tr("Cancel") : Tr.tr("Force quit")
            onClicked: root.confirming = !root.confirming
        }

        StyledText {
            visible: root.confirming
            Layout.fillWidth: true
            Layout.columnSpan: actions.columns
            wrapMode: Text.Wrap
            text: Tr.tr("All windows of this process will close. Unsaved changes may be lost.")
        }

        Button {
            objectName: "inspectorConfirm"
            visible: root.confirming
            Layout.columnSpan: actions.columns
            color: Colours.palette.m3error
            foregroundColor: Colours.palette.m3onError
            text: Tr.tr("Force quit")
            onClicked: {
                if (!root.confirming || !root.client) return;
                root.confirming = false;
                Hypr.windowAction("force-quit", root.client);
            }
        }
    }

    component Button: StyledRect {
        property color foregroundColor: Colours.palette.m3onSurface
        property alias disabled: stateLayer.disabled
        property alias text: label.text
        property string accessibleLabel: label.text

        signal clicked

        radius: Tokens.rounding.medium

        Layout.fillWidth: true
        implicitHeight: Math.max(40 * Tokens.scale, label.implicitHeight + Tokens.padding.small)

        transform: ButtonPress { input: stateLayer; down: stateLayer.motionPressed }
        StateLayer {
            id: stateLayer

            keyboardFocusable: true
            Accessible.name: parent.accessibleLabel
            color: parent.foregroundColor
            onClicked: parent.clicked()
        }

        StyledText {
            id: label

            anchors.centerIn: parent
            width: parent.width - Tokens.padding.small
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter

            animate: true
            color: parent.foregroundColor
            font: Tokens.font.body.medium
        }
    }
}
