pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Flickable {
    id: root
    required property ScreenState screenState
    required property real maxWidth
    required property real maxHeight
    readonly property bool compact: maxHeight < 590 * Tokens.scale
    readonly property int inset: compact ? Tokens.padding.medium : Tokens.padding.large
    StyledScrollBar.vertical: StyledScrollBar { flickable: root; shouldBeActive: root.contentHeight > root.height }
    implicitWidth: Math.min(maxWidth, 382 * Tokens.scale)
    implicitHeight: Math.min(maxHeight, body.implicitHeight + 2 * inset)
    contentHeight: body.implicitHeight + 2 * inset
    contentWidth: width
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    enabled: screenState.session
    function execute(action: string): void {
        if (!enabled) return;
        screenState.session = false;
        if (action === "lock") {
            SessionManager.lockRequested();
            return;
        }
        const command = Config.session.commands[action];
        if (command.length && !SessionManager.exec(command)) CUtils.execDetached(command);
    }
    function reveal(item: Item): void {
        const y = item.mapToItem(body, 0, 0).y;
        contentY = Math.max(0, Math.min(y, Math.max(contentY, y + item.height + 2 * inset - height)));
    }
    Keys.onEscapePressed: screenState.session = false
    Keys.onPressed: event => {
        if (!Config.session.vimKeybinds || event.modifiers !== Qt.ControlModifier) return;
        if (![Qt.Key_J, Qt.Key_N, Qt.Key_K, Qt.Key_P].includes(event.key)) return;
        const forward = event.key === Qt.Key_J || event.key === Qt.Key_N;
        const actions = [lockButton, suspend, hibernate, logout, restart, shutdown];
        const index = actions.findIndex(item => item.activeFocus || item.stateLayer?.activeFocus);
        actions[Math.min(actions.length - 1, Math.max(0, index + (forward ? 1 : -1)))].forceActiveFocus();
        event.accepted = true;
    }
    function focusInitial(): void { if (enabled) lockButton.forceActiveFocus(); }
    onEnabledChanged: if (enabled) Qt.callLater(focusInitial)
    Component.onCompleted: Qt.callLater(focusInitial)

    ColumnLayout {
        id: body
        x: root.inset
        y: root.inset
        width: Math.max(1, root.width - 2 * root.inset)
        spacing: root.compact ? Tokens.spacing.extraSmall : Tokens.spacing.small
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Power")
                font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                wrapMode: Text.Wrap
            }
            IconButton {
                icon: "close"
                type: IconButton.Tonal
                Accessible.name: Tr.tr("Close")
                hintText: Accessible.name
                onClicked: root.screenState.session = false
            }
        }
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: profile.implicitHeight + (root.compact ? Tokens.padding.small : Tokens.padding.medium) * 2
            color: Colours.palette.m3secondaryContainer
            radius: Tokens.rounding.extraLarge
            RowLayout {
                id: profile
                anchors.fill: parent
                anchors.margins: root.compact ? Tokens.padding.small : Tokens.padding.medium
                spacing: Tokens.spacing.medium
                AnimatedImage {
                    Layout.preferredWidth: (root.compact ? 46 : 64) * Tokens.scale
                    Layout.preferredHeight: Layout.preferredWidth
                    sourceSize.width: width * ((QsWindow.window as QsWindow)?.devicePixelRatio ?? 1)
                    visible: status === Image.Ready
                    playing: visible && root.enabled && !GlobalConfig.appearance.reducedMotion
                    asynchronous: true
                    speed: Config.general.sessionGifSpeed
                    source: Paths.absolutePath(Config.paths.sessionGif)
                    fillMode: AnimatedImage.PreserveAspectFit
                }
                ColumnLayout {
                    spacing: Tokens.spacing.extraSmall
                    StyledText {
                        Layout.fillWidth: true
                        text: SysInfo.user
                        textFormat: Text.PlainText
                        color: Colours.palette.m3onSecondaryContainer
                        font: Tokens.font.title.medium
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.trCtx("up %1", "system uptime").arg(SysInfo.uptimeShort)
                        color: Colours.palette.m3onSecondaryContainer
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
        QuickAction {
            id: lockButton
            icon: "lock"
            text: Tr.tr("Lock")
            onClicked: root.execute("lock")
            KeyNavigation.down: suspend
        }
        QuickAction {
            id: suspend
            objectName: "sessionSuspendButton"
            icon: Config.session.icons.suspend
            text: Tr.tr("Suspend")
            onClicked: root.execute("suspend")
            KeyNavigation.down: hibernate
        }
        QuickAction {
            id: hibernate
            icon: Config.session.icons.hibernate
            text: Tr.tr("Hibernate")
            onClicked: root.execute("hibernate")
            KeyNavigation.down: logout
        }
        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            text: Tr.tr("Hold for 0.8 seconds to confirm. Space and Enter also work.")
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
        ConfirmAction {
            id: logout
            icon: Config.session.icons.logout
            label: Tr.tr("Log out")
            onConfirmed: root.execute("logout")
            KeyNavigation.down: restart
        }
        ConfirmAction {
            id: restart
            icon: Config.session.icons.reboot
            label: Tr.tr("Restart")
            onConfirmed: root.execute("reboot")
            KeyNavigation.down: shutdown
        }
        ConfirmAction {
            id: shutdown
            icon: Config.session.icons.shutdown
            label: Tr.tr("Power off")
            ink: Colours.palette.m3onErrorContainer
            color: Colours.palette.m3errorContainer
            onConfirmed: root.execute("shutdown")
        }
    }
    component QuickAction: IconTextButton {
        id: quick
        inactiveColour: activeFocus || stateLayer.activeFocus ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer
        inactiveOnColour: activeFocus || stateLayer.activeFocus ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
        Connections {
            target: quick.stateLayer
            function onActiveFocusChanged(): void {
                if (quick.stateLayer.activeFocus) root.reveal(quick);
            }
        }
        Keys.onPressed: event => {
            if (![Qt.Key_Enter, Qt.Key_Return, Qt.Key_Space].includes(event.key)) return;
            event.accepted = true;
            if (!event.isAutoRepeat) clicked();
        }
        Layout.fillWidth: true
        Layout.minimumHeight: (root.compact ? 40 : 48) * Tokens.scale
        type: IconTextButton.Tonal
        onActiveFocusChanged: if (activeFocus) root.reveal(this)
    }
    component ConfirmAction: HoldAction {
        Layout.minimumHeight: (root.compact ? 40 : 48) * Tokens.scale
        onActiveFocusChanged: if (activeFocus) root.reveal(this)
    }
}
