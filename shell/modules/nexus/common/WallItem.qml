pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    property bool folder: false
    property bool current: false
    property alias source: img.source
    property alias text: label.text
    property alias radius: imgWrapper.radius
    property alias imgHeight: imgWrapper.implicitHeight
    property bool fillLabel: true

    signal clicked

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredWidth: 1
    implicitHeight: layout.implicitHeight

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.small

        StyledClippingRect {
            id: imgWrapper

            Layout.fillWidth: true
            implicitHeight: Math.min(width, 220 * Tokens.scale)
            radius: Tokens.rounding.largeIncreased
            // A mid-tone backing keeps transparent artwork visible in either scheme.
            color: img.status === Image.Ready ? Colours.palette.m3outline : Colours.tPalette.m3surfaceContainer

            Loader {
                anchors.centerIn: parent

                opacity: img.status === Image.Ready ? 0 : 1
                active: img.status === Image.Loading

                sourceComponent: StyledRect {
                    implicitWidth: loadingIndicator.implicitSize + Tokens.padding.large * 2
                    implicitHeight: loadingIndicator.implicitSize + Tokens.padding.large * 2

                    color: Colours.palette.m3primaryContainer
                    radius: Tokens.rounding.full

                    LoadingIndicator {
                        id: loadingIndicator

                        anchors.centerIn: parent
                        containsIcon: true
                        implicitSize: Math.min(imgWrapper.width, imgWrapper.height) * 0.3
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            MaterialIcon {
                visible: img.status === Image.Error
                anchors.centerIn: parent
                text: "image"
                color: Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.large
            }
            Image {
                id: img

                anchors.fill: parent
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize: {
                    const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
                    return Qt.size(width * dpr, height * dpr);
                }
                retainWhileLoading: false
                opacity: status === Image.Ready ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
            Rectangle {
                visible: root.folder || root.current
                anchors { top: parent.top; left: parent.left; margins: Tokens.padding.small }
                width: 34 * Tokens.scale
                height: width
                radius: width / 2
                color: root.current ? Colours.palette.m3primary : Colours.palette.m3surface
                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.folder ? "folder" : "check"
                    color: root.current ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    fontStyle: Tokens.font.icon.medium
                }
            }
        }

        StyledText {
            id: label
            textFormat: Text.PlainText

            Layout.bottomMargin: Tokens.padding.small
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.builders.small.weight(Font.Medium).build()
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }

    SettingsHint { showing: pressTarget.containsMouse && label.truncated; message: root.text }
    transform: ButtonPress { input: pressTarget; down: pressTarget.motionPressed }
    StateLayer {
        id: pressTarget
        keyboardFocusable: true
        Accessible.name: root.text
        Accessible.role: Accessible.Button
        Accessible.selected: root.current
        anchors.bottomMargin: root.fillLabel ? 0 : layout.implicitHeight - imgWrapper.implicitHeight
        onClicked: root.clicked()
    }
}
