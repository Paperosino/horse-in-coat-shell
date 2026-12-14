pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Column {
    id: root

    required property ScreenState screenState

    padding: Tokens.padding.large
    rightPadding: CUtils.clamp(padding - (Config.border.thickness * Tokens.scale), 0, padding)
    spacing: Tokens.spacing.large

    SessionButton {
        id: logout

        Accessible.name: Tr.tr("Log out")
        icon: Config.session.icons.logout
        command: Config.session.commands.logout

        KeyNavigation.down: shutdown

        Component.onCompleted: Qt.callLater(() => logout.forceActiveFocus())

        Connections {
            function onSessionChanged(): void {
                if (root.screenState.session)
                    Qt.callLater(() => logout.forceActiveFocus());
            }

            target: root.screenState
        }
    }

    SessionButton {
        id: shutdown

        Accessible.name: Tr.tr("Power off")
        icon: Config.session.icons.shutdown
        command: Config.session.commands.shutdown

        KeyNavigation.up: logout
        KeyNavigation.down: suspend
    }

    SessionButton {
        id: suspend
        objectName: "sessionSuspendButton"
        Accessible.name: Tr.tr("Suspend")
        icon: Config.session.icons.suspend
        label.fill: 0
        command: Config.session.commands.suspend
        KeyNavigation.up: shutdown
        KeyNavigation.down: hibernate
    }

    AnimatedImage {
        width: Tokens.sizes.session.button
        height: Tokens.sizes.session.button
        sourceSize.width: width * ((QsWindow.window as QsWindow)?.devicePixelRatio ?? 1)

        playing: visible && !GlobalConfig.appearance.reducedMotion
        asynchronous: true
        speed: Config.general.sessionGifSpeed
        source: Paths.absolutePath(Config.paths.sessionGif)
        fillMode: AnimatedImage.PreserveAspectFit
    }

    SessionButton {
        id: hibernate

        Accessible.name: Tr.tr("Hibernate")
        icon: Config.session.icons.hibernate
        command: Config.session.commands.hibernate

        KeyNavigation.up: suspend
        KeyNavigation.down: reboot
    }

    SessionButton {
        id: reboot

        Accessible.name: Tr.tr("Restart")
        icon: Config.session.icons.reboot
        command: Config.session.commands.reboot

        KeyNavigation.up: hibernate
    }

    component SessionButton: IconButton {
        id: button

        required property list<string> command
        hintText: Accessible.name
        ShellHint { message: button.Accessible.name; showing: button.activeFocus && !button.hovered }

        function exec(): void {
            const selectedCommand = command;
            const handled = SessionManager.exec(selectedCommand);
            // The session drawer reserves input while open. Release it before
            // a non-modal logout dialog or an application's warning appears.
            root.screenState.session = false;
            if (!handled)
                CUtils.execDetached(selectedCommand);
        }

        implicitWidth: Tokens.sizes.session.button
        implicitHeight: Tokens.sizes.session.button

        inactiveColour: activeFocus ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainer
        inactiveOnColour: activeFocus ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
        radius: pressed ? Tokens.rounding.medium : activeFocus ? Tokens.rounding.extraLarge : Tokens.rounding.largeIncreased
        font: Tokens.font.icon.builders.large.scale(1.3).build()
        onClicked: exec()

        Keys.onEnterPressed: exec()
        Keys.onReturnPressed: exec()
        Keys.onEscapePressed: root.screenState.session = false
        Keys.onPressed: event => {
            if (!Config.session.vimKeybinds)
                return;

            if (event.modifiers & Qt.ControlModifier) {
                if ((event.key === Qt.Key_J || event.key === Qt.Key_N) && KeyNavigation.down) {
                    KeyNavigation.down.focus = true;
                    event.accepted = true;
                } else if ((event.key === Qt.Key_K || event.key === Qt.Key_P) && KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Tab && KeyNavigation.down) {
                KeyNavigation.down.focus = true;
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                if (KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            }
        }
    }
}
