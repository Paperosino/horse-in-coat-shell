pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

ConnectedRect {
    id: root

    property alias icon: iconLabel.text
    property alias text: label.text
    property alias subtext: subLabel.text
    property Flickable menuView
    readonly property bool menuFocused: stateLayer.activeFocus
    function focusAction(): void {
        if (!menuView || disabled || !visible) return;
        stateLayer.forceActiveFocus(Qt.TabFocusReason);
        revealAction();
    }
    function revealAction(): void {
        if (!menuView || !stateLayer.activeFocus) return;
        menuView.cancelFlick();
        const top = mapToItem(menuView.contentItem, 0, 0).y;
        if (top < menuView.contentY) menuView.contentY = top;
        else if (top + height > menuView.contentY + menuView.height)
            menuView.contentY = top + height - menuView.height;
    }
    Keys.onPressed: event => navigateMenu(event)
    function navigateMenu(event: KeyEvent): void {
        event.accepted = false;
        const key = event.key;
        if (!menuView || ![Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End,
                          Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_PageUp, Qt.Key_PageDown].includes(key)) return;
        const rows = Array.from(parent.children).filter(row => row.visible && row.enabled && row.menuView === menuView && !row.disabled);
        if (!rows.length) return;
        const current = rows.indexOf(root);
        let index = current;
        if (key === Qt.Key_Home) index = 0;
        else if (key === Qt.Key_End) index = rows.length - 1;
        else if (key === Qt.Key_PageUp || key === Qt.Key_PageDown) {
            const step = key === Qt.Key_PageUp ? -1 : 1;
            const distance = Math.max(0, menuView.height - height);
            while (rows[index + step]) {
                if (index !== current && Math.abs(rows[index + step].y - y) > distance) break;
                index += step;
            }
        } else {
            const backwards = key === Qt.Key_Up || key === Qt.Key_Backtab || (key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier));
            index = (current + (backwards ? -1 : 1) + rows.length) % rows.length;
        }
        rows[index].focusAction();
        event.accepted = true;
    }

    property string applicationIcon
    property string trailingIcon
    property alias disabled: stateLayer.disabled

    readonly property alias iconLabel: iconLabel
    readonly property alias label: label
    readonly property alias subLabel: subLabel

    property string hint: subtext
    SettingsHint { showing: stateLayer.containsMouse && !stateLayer.pressed; message: root.hint }

    signal clicked(event: MouseEvent)

    Layout.fillWidth: true
    implicitHeight: menuView ? Math.max(46 * Tokens.scale, row.implicitHeight + Tokens.padding.small * 2)
                             : Math.max(60 * Tokens.scale, row.implicitHeight + Tokens.padding.large * 2)

    pressAmount: feedback.amount
    transform: ButtonPress { id: feedback; input: stateLayer; down: stateLayer.motionPressed }
    StateLayer {
        id: stateLayer
        keyboardFocusable: true
        Keys.onTabPressed: event => root.navigateMenu(event)
        Keys.onBacktabPressed: event => root.navigateMenu(event)
        onActiveFocusChanged: if (activeFocus && root.menuView) Qt.callLater(root.revealAction)
        Accessible.name: root.text
        Accessible.description: root.subtext || root.hint
        Accessible.role: Accessible.Button

        onClicked: e => root.clicked(e)
    }

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.largeIncreased

        spacing: Tokens.spacing.medium
        opacity: root.disabled ? 0.5 : 1

        Behavior on opacity {
            Anim {}
        }

        Loader {
            active: !!root.applicationIcon
            visible: active
            sourceComponent: ApplicationBadge { label: root.text; icon: root.applicationIcon }
        }

        MaterialIcon {
            id: iconLabel

            visible: !!text
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
            fill: 1
        }

        Column {
            id: column

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall

            StyledText {
                id: label

                anchors.left: parent.left
                anchors.right: parent.right

                textFormat: Text.PlainText
                font: Tokens.font.body.medium
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            StyledText {
                id: subLabel

                anchors.left: parent.left
                anchors.right: parent.right

                visible: text
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }

        Loader {
            asynchronous: true
            active: root.trailingIcon
            visible: active

            sourceComponent: MaterialIcon {
                text: root.trailingIcon
                color: Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
            }
        }
    }
}
