pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

StackView {
    id: root

    required property PopoutState popouts
    required property QsMenuHandle trayItem

    implicitWidth: (currentItem as SubMenu)?.hasChildren ? currentItem.implicitWidth : -Tokens.padding.large * 2
    implicitHeight: (currentItem as SubMenu)?.hasChildren ? currentItem.implicitHeight : -Tokens.padding.large * 2

    initialItem: SubMenu {
        handle: root.trayItem
    }

    pushEnter: NoAnim {}
    pushExit: NoAnim {}
    popEnter: NoAnim {}
    popExit: NoAnim {}

    Component {
        id: subMenuComp

        SubMenu {}
    }

    component NoAnim: Transition {
        NumberAnimation {
            duration: 0
        }
    }

    component SubMenu: Column {
        id: menuObject

        required property QsMenuHandle handle
        readonly property bool hasChildren: menuOpener.children.values.some(e => e && !e.isSeparator)
        property bool isSubMenu
        property bool shown

        padding: Tokens.padding.small
        spacing: Tokens.spacing.small

        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.8

        Component.onCompleted: shown = true
        StackView.onActivating: shown = true
        StackView.onDeactivating: shown = false
        StackView.onRemoved: destroy()

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }

        QsMenuOpener {
            id: menuOpener

            menu: menuObject.handle
        }

        Repeater {
            model: menuOpener.children

            StyledRect {
                id: itemObject

                required property QsMenuEntry modelData

                implicitWidth: Tokens.sizes.bar.trayMenuWidth
                implicitHeight: modelData?.isSeparator ? 1 : childrenObject.implicitHeight

                radius: Tokens.rounding.full
                color: modelData?.isSeparator ? Colours.palette.m3outlineVariant : "transparent"

                Loader {
                    id: childrenObject

                    asynchronous: true
                    anchors.left: parent.left
                    anchors.right: parent.right

                    active: !!itemObject.modelData && !itemObject.modelData.isSeparator

                    sourceComponent: Item {
                        implicitHeight: Math.max(36 * Tokens.scale, label.implicitHeight + Tokens.padding.small)

                        transform: ButtonPress { input: pressArea2; down: pressArea2.motionPressed }
                        StateLayer {
                            id: pressArea2
                            keyboardFocusable: true
                            Accessible.name: label.text
                            anchors.margins: -Tokens.padding.extraSmall / 2
                            anchors.leftMargin: -Tokens.padding.small
                            anchors.rightMargin: -Tokens.padding.small

                            radius: itemObject.radius
                            disabled: !itemObject.modelData?.enabled

                            onClicked: {
                                const entry = itemObject.modelData;
                                if (!entry)
                                    return;
                                if (entry.hasChildren)
                                    root.push(subMenuComp.createObject(null, {
                                        handle: entry,
                                        isSubMenu: true
                                    }));
                                else {
                                    entry.triggered();
                                    root.popouts.hasCurrent = false;
                                }
                            }
                        }

                        Loader {
                            id: icon
                            anchors.verticalCenter: parent.verticalCenter

                            asynchronous: true
                            anchors.left: parent.left

                            active: !!itemObject.modelData?.icon

                            sourceComponent: IconImage {
                                asynchronous: true
                                implicitSize: label.implicitHeight

                                source: itemObject.modelData ? itemObject.modelData.icon : ""
                            }
                        }

                        StyledText {
                            id: label
                            anchors.verticalCenter: parent.verticalCenter

                            anchors.left: icon.right
                            anchors.leftMargin: icon.active ? Tokens.spacing.medium : 0

                            textFormat: Text.PlainText; text: labelMetrics.elidedText
                            color: itemObject.modelData?.enabled ? Colours.palette.m3onSurface : Colours.palette.m3outline
                        }

                        TextMetrics {
                            id: labelMetrics

                            text: itemObject.modelData?.text ?? ""
                            font: label.font

                            elide: Text.ElideRight
                            elideWidth: root.Tokens.sizes.bar.trayMenuWidth - (icon.active ? icon.implicitWidth + label.anchors.leftMargin : 0) - (expand.active ? expand.implicitWidth + root.Tokens.spacing.medium : 0)
                        }

                        Loader {
                            id: expand

                            asynchronous: true
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right

                            active: !!itemObject.modelData?.hasChildren

                            sourceComponent: MaterialIcon {
                                text: "chevron_right"
                                color: itemObject.modelData?.enabled ? Colours.palette.m3onSurface : Colours.palette.m3outline
                            }
                        }
                    }
                }
            }
        }

        Loader {
            asynchronous: true
            active: menuObject.isSubMenu

            sourceComponent: Item {
                implicitWidth: back.implicitWidth
                implicitHeight: back.implicitHeight + Tokens.spacing.extraSmall

                Item {
                    anchors.bottom: parent.bottom
                    implicitWidth: back.implicitWidth
                    implicitHeight: back.implicitHeight

                    StyledRect {
                        anchors.fill: parent
                        anchors.margins: -Tokens.padding.extraSmall / 2
                        anchors.leftMargin: -Tokens.padding.small
                        anchors.rightMargin: -Tokens.padding.large

                        radius: Tokens.rounding.full
                        color: Colours.palette.m3secondaryContainer

                        transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                        StateLayer {
                            id: pressArea1
                            radius: parent.radius
                            color: Colours.palette.m3onSecondaryContainer
                            onClicked: root.pop()
                        }
                    }

                    Row {
                        id: back

                        anchors.verticalCenter: parent.verticalCenter

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "chevron_left"
                            color: Colours.palette.m3onSecondaryContainer
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tr.trCtx("Back", "button")
                            color: Colours.palette.m3onSecondaryContainer
                        }
                    }
                }
            }
        }
    }
}
