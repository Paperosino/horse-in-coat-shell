pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Hyprstack.Config
import qs.components
import qs.components.containers
import qs.services
import qs.modules.nexus

VerticalFadeFlickable {
    id: root

    required property NexusState nState
    property bool compact: false
    signal chosen()

    function revealCurrent(): void {
        const index=PageRegistry.sections.findIndex(p=>p.id===nState.sectionId);
        const row=list.itemAt(index);
        if(!row || height<=0)return;
        const y=row.mapToItem(contentItem,0,0).y;
        let target=contentY;
        if(y<contentY+topMargin)target=y-topMargin;
        else if(y+row.height>contentY+height-bottomMargin)target=y+row.height-height+bottomMargin;
        cancelFlick();scrollTo.stop();
        scrollTo.to=Math.max(-topMargin,Math.min(Math.max(-topMargin,contentHeight-height+bottomMargin),target));
        scrollTo.restart();
    }
    Component.onCompleted:Qt.callLater(revealCurrent)
    Connections {target:root.nState;function onSectionIdChanged():void {Qt.callLater(root.revealCurrent);}}
    Anim {id:scrollTo;target:root;property:"contentY";type:Anim.FastEffects}

    fadeAmount:Math.min(0.08,16*Tokens.scale/Math.max(1,height))

    topMargin: Tokens.padding.small
    bottomMargin: Tokens.padding.large
    contentHeight: content.implicitHeight

    TapHandler {
        onTapped: root.focus = true
    }

    ColumnLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.extraSmall

        Repeater {
            id: list

            model: PageRegistry.sections

            StyledRect {
                id: item

                required property var modelData
                required property int index

                readonly property bool isCurrentPage: modelData.id === root.nState.sectionId
                Layout.fillWidth: true
                implicitHeight: Math.max(50 * Tokens.scale, layout.implicitHeight + Tokens.padding.small * 2)
                radius: stateLayer.pressed ? Tokens.rounding.medium : Tokens.rounding.extraLarge
                color: isCurrentPage ? Colours.palette.m3secondaryContainer
                    : stateLayer.containsMouse ? Colours.tPalette.m3surfaceContainerHigh : "transparent"
                Behavior on color { CAnim {} }
                RadiusBehavior on radius {}

                transform: ButtonPress { input: stateLayer; down: stateLayer.motionPressed }
                StateLayer {
                    id: stateLayer

                    anchors.fill: parent
                    topLeftRadius: parent.topLeftRadius
                    topRightRadius: parent.topRightRadius
                    bottomLeftRadius: parent.bottomLeftRadius
                    bottomRightRadius: parent.bottomRightRadius

                    keyboardFocusable:true
                    Accessible.name:item.modelData.label
                    Accessible.description:item.modelData.description
                    Accessible.role:Accessible.PageTab
                    Accessible.selected:item.isCurrentPage
                    onClicked: { root.chosen(); root.nState.openSection(item.modelData.id); }
                }

                ToolTip {
                    id: navTip
                    Config.screen: item.Config.screen
                    Tokens.screen: item.Tokens.screen
                    visible: stateLayer.containsMouse && !stateLayer.pressed && (root.compact || !!item.modelData.description)
                    delay: 600
                    text: root.compact ? item.modelData.label : item.modelData.description
                    width: Math.min(300 * Tokens.scale, tipText.implicitWidth + 2 * padding)
                    x: item.width + Tokens.spacing.small
                    y: (item.height - height) / 2
                    padding: Tokens.padding.medium
                    background: StyledRect { Config.screen: navTip.Config.screen; Tokens.screen: navTip.Tokens.screen; radius: Tokens.rounding.medium; color: Colours.palette.m3inverseSurface }
                    contentItem: StyledText { id: tipText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; Config.screen: navTip.Config.screen; Tokens.screen: navTip.Tokens.screen; text: navTip.text; font: Tokens.font.body.small; color: Colours.palette.m3inverseOnSurface }
                }

                RowLayout {
                    id: layout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.small
                    spacing: Tokens.spacing.medium

                    StyledRect {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 32 * Tokens.scale
                        implicitHeight: implicitWidth

                        radius: Tokens.rounding.full
                        color: item.isCurrentPage ? Colours.palette.m3primary : "transparent"

                        MaterialIcon {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 1

                            text: item.modelData.icon
                            color: item.isCurrentPage ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                            fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()
                            grade: 25
                            fill: !item.isCurrentPage || item.modelData.noFill ? 0 : 1
                        }
                        StyledText {
                            visible: SettingsNews.inSection(item.modelData.id)
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: -4 * Tokens.scale
                            text: "★"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.medium
                        }
                    }

                    ColumnLayout {
                        visible: !root.compact
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: item.modelData.label
                            font: Tokens.font.body.small
                            Layout.minimumWidth: 0
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        }

                    }
                }
            }
        }
    }

    component RadiusBehavior: Behavior {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
