pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import qs.components
import qs.components.effects
import qs.services
import qs.modules.drawers

MouseArea {
    id: root
    function isMenuHost(candidate: var): bool { return !!candidate.settingsMenuHost; }

    enum Side {
        Top,
        Bottom,
        Left,
        Right
    }

    required property Item attachTo
    property int attachSideX: Menu.Right
    property int attachSideY: Menu.Bottom
    property int thisSideX: Menu.Right
    property int thisSideY: Menu.Top
    property real marginX
    property real marginY

    property list<MenuItem> items
    property MenuItem active: items[0] ?? null
    property bool expanded
    property bool updateActiveOnSelection: true

    signal itemSelected(item: MenuItem)

    parent: {
        // Use the owning control: this overlay is detached from that control
        // while its window is being created, so its own attachment can be null.
        // A modal editor blocks pointer events below its overlay. Keep the
        // menu above its fields and outside the scrolling viewport.
        for (let item = attachTo; item; item = item.parent)
            if (isMenuHost(item)) return item;
        const win = attachTo?.QsWindow.window;
        const contentWin = win as ContentWindow; // If inside the drawer content window, put it inside the interaction wrapper so hover works
        return contentWin ? contentWin.interactionWrapper : ((win as QsWindow)?.contentItem ?? null);
    }
    anchors.fill: parent
    z: 1000

    enabled: expanded
    hoverEnabled: expanded
    cursorShape: expanded ? Qt.ArrowCursor : undefined
    onClicked: expanded = false

    visible: expanded && !!attachTo?.visible
    onVisibleChanged: if (!visible && expanded) expanded = false
    Keys.onEscapePressed: expanded = false
    onExpandedChanged: if (expanded) forceActiveFocus()

    TransformWatcher {
        id: watcher

        a: root.parent
        b: root.attachTo
    }

    Elevation {
        id: menu

        x: {
            const observedTransform = watcher.transform; // mapToItem is not reactive so this forces updates
            const item = root.attachTo;
            let off = root.attachSideX === Menu.Left ? 0 : item.width;
            if (root.thisSideX === Menu.Right)
                off -= width;
            return Math.max(0, Math.min((root.parent?.width ?? width) - width,
                item.mapToItem(root.parent, off, 0).x + root.marginX));
        }
        y: {
            const observedTransform = watcher.transform; // mapToItem is not reactive so this forces updates
            const item = root.attachTo;
            let off = root.attachSideY === Menu.Top ? 0 : item.height;
            if (root.thisSideY === Menu.Bottom)
                off -= height;
            return Math.max(0, Math.min((root.parent?.height ?? height) - height,
                item.mapToItem(root.parent, 0, off).y + root.marginY));
        }

        radius: Tokens.rounding.large
        level: 2

        implicitWidth: Math.min(root.parent?.width ?? 200 * Tokens.scale,
            Math.max(200 * Tokens.scale, column.implicitWidth + Tokens.padding.extraSmall * 2))
        implicitHeight: Math.min((root.parent?.height ?? 600) - Tokens.padding.large * 2, column.implicitHeight + Tokens.padding.extraSmall * 2)

        transform: Scale {
            yScale: root.expanded ? 1 : 0.97
            origin.y: root.thisSideY === Menu.Bottom ? menu.height : 0

            Behavior on yScale {
                Anim { type: Anim.FastSpatial }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: e => e.accepted = true
        }

        StyledRect {
            anchors.fill: parent
            radius: parent.radius
            color: Colours.palette.m3surfaceContainerLow

            Flickable {
                id: optionsView
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraSmall
                contentWidth: width
                contentHeight: column.implicitHeight
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                StyledScrollBar.vertical: StyledScrollBar {flickable:optionsView;shouldBeActive:true}
                WheelHandler {
                    target:null
                    acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad
                    onWheel:event=>{
                        const amount=event.pixelDelta.y||event.angleDelta.y/120*48*Tokens.scale;
                        optionsView.contentY=Math.max(0,Math.min(Math.max(0,optionsView.contentHeight-optionsView.height),optionsView.contentY-amount));
                        event.accepted=true;
                    }
                }
            ColumnLayout {
                id: column
                width: optionsView.width
                spacing: 0

                Repeater {
                    id: repeater

                    model: root.items

                    StyledRect {
                        id: itemObject

                        required property int index
                        required property MenuItem modelData
                        readonly property bool active: modelData === root?.active

                        Layout.fillWidth: true
                        implicitWidth: menuOptionRow.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: menuOptionRow.implicitHeight + Tokens.padding.medium * 2

                        radius: active ? Tokens.rounding.medium : Tokens.rounding.extraSmall
                        topLeftRadius: index === 0 ? Tokens.rounding.medium : radius
                        topRightRadius: index === 0 ? Tokens.rounding.medium : radius
                        bottomLeftRadius: index === repeater?.count - 1 ? Tokens.rounding.medium : radius
                        bottomRightRadius: index === repeater?.count - 1 ? Tokens.rounding.medium : radius

                        color: Qt.alpha(Colours.palette.m3tertiaryContainer, active ? 1 : 0)

                        Behavior on radius {
                            Anim {}
                        }

                        transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                        StateLayer {
                            id: pressArea1
                            topLeftRadius: parent.topLeftRadius
                            topRightRadius: parent.topRightRadius
                            bottomLeftRadius: parent.bottomLeftRadius
                            bottomRightRadius: parent.bottomRightRadius

                            color: itemObject.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurface
                            disabled: !root.expanded
                            onClicked: {
                                root.itemSelected(itemObject.modelData);
                                if (root.updateActiveOnSelection)
                                    root.active = itemObject.modelData;
                                itemObject.modelData.clicked();
                                root.expanded = false;
                            }
                        }

                        RowLayout {
                            id: menuOptionRow

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            spacing: Tokens.spacing.small

                            MaterialIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: itemObject.modelData?.icon ?? ""
                                color: itemObject.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: itemObject.modelData?.text ?? ""
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                color: itemObject.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurface
                            }

                            Loader {
                                asynchronous: true
                                Layout.alignment: Qt.AlignVCenter
                                active: itemObject.modelData?.trailingIcon.length > 0
                                visible: active

                                sourceComponent: MaterialIcon {
                                    text: itemObject.modelData.trailingIcon
                                    color: itemObject.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
