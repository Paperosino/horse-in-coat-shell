pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

Loader {
    id: root

    required property var props
    required property matrix4x4 deformMatrix

    asynchronous: true
    anchors.fill: parent

    opacity: root.props.recordingConfirmDelete ? 1 : 0
    active: opacity > 0
    enabled: !!root.props.recordingConfirmDelete

    sourceComponent: MouseArea {
        id: deleteConfirmation

        property string path

        Component.onCompleted: {
            path = root.props.recordingConfirmDelete;
            cancelAction.stateLayer.forceActiveFocus(Qt.PopupFocusReason);
        }

        hoverEnabled: true
        onClicked: root.props.recordingConfirmDelete = ""

        Item {
            anchors.fill: parent
            anchors.margins: -Tokens.padding.large
            anchors.rightMargin: -Tokens.padding.large - (Config.border.thickness * Tokens.scale)
            anchors.bottomMargin: -Tokens.padding.large - (Config.border.thickness * Tokens.scale)
            opacity: 0.5

            StyledRect {
                anchors.fill: parent
                anchors.rightMargin: -parent.width * (1 - root.deformMatrix.m11) / 2 // Additional bit to account for deform
                anchors.bottomMargin: -parent.height * 0.1 // Additional bit to account for overshoot
                topLeftRadius: Tokens.rounding.extraLarge
                color: Colours.palette.m3scrim
            }

            Shape {
                id: shape

                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                asynchronous: true

                // Bottom left
                ShapePath {
                    startX: -(root.Config.border.smoothing * root.Tokens.scale) * 2
                    startY: shape.height - (root.Config.border.thickness * root.Tokens.scale)
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        orientation: LinearGradient.Horizontal
                        x1: -(root.Config.border.smoothing * root.Tokens.scale) * 2

                        GradientStop {
                            position: 0
                            color: Qt.alpha(Colours.palette.m3scrim, 0)
                        }
                        GradientStop {
                            position: 1
                            color: Colours.palette.m3scrim
                        }
                    }

                    PathLine {
                        relativeX: (root.Config.border.smoothing * root.Tokens.scale)
                        relativeY: 0
                    }
                    PathCubic {
                        relativeX: (root.Config.border.smoothing * root.Tokens.scale)
                        relativeY: -(root.Config.border.smoothing * root.Tokens.scale)
                        relativeControl1X: (root.Config.border.smoothing * root.Tokens.scale) * 0.93
                        relativeControl1Y: -(root.Config.border.smoothing * root.Tokens.scale) * 0.07
                        relativeControl2X: (root.Config.border.smoothing * root.Tokens.scale) * 0.93
                        relativeControl2Y: -(root.Config.border.smoothing * root.Tokens.scale) * 0.07
                    }
                    PathLine {
                        relativeX: 0
                        relativeY: (root.Config.border.smoothing * root.Tokens.scale) + (root.Config.border.thickness * root.Tokens.scale)
                    }
                    PathLine {
                        relativeX: -(root.Config.border.smoothing * root.Tokens.scale) * 2
                        relativeY: 0
                    }
                }

                // Top right curve
                ShapePath {
                    startX: shape.width - (root.Config.border.smoothing * root.Tokens.scale) - (root.Config.border.thickness * root.Tokens.scale) + (1 - root.deformMatrix.m11) * shape.width / 2
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        orientation: LinearGradient.Vertical
                        y1: -(root.Config.border.smoothing * root.Tokens.scale) * 2

                        GradientStop {
                            position: 0
                            color: Qt.alpha(Colours.palette.m3scrim, 0)
                        }
                        GradientStop {
                            position: 1
                            color: Colours.palette.m3scrim
                        }
                    }

                    PathCubic {
                        relativeX: (root.Config.border.smoothing * root.Tokens.scale)
                        relativeY: -(root.Config.border.smoothing * root.Tokens.scale)
                        relativeControl1X: (root.Config.border.smoothing * root.Tokens.scale) * 0.93
                        relativeControl1Y: -(root.Config.border.smoothing * root.Tokens.scale) * 0.07
                        relativeControl2X: (root.Config.border.smoothing * root.Tokens.scale) * 0.93
                        relativeControl2Y: -(root.Config.border.smoothing * root.Tokens.scale) * 0.07
                    }
                    PathLine {
                        relativeX: 0
                        relativeY: -(root.Config.border.smoothing * root.Tokens.scale)
                    }
                    PathLine {
                        relativeX: (root.Config.border.thickness * root.Tokens.scale)
                        relativeY: 0
                    }
                    PathLine {
                        relativeX: 0
                    }
                }
            }
        }

        ShellSurface {
            id: confirmation
            dialog: true
            anchors.centerIn: parent
            focus: true
            Keys.onEscapePressed: root.props.recordingConfirmDelete = ""

            scale: 0
            Component.onCompleted: scale = Qt.binding(() => root.props.recordingConfirmDelete ? 1 : 0)

            width: Math.min(parent.width - Tokens.padding.extraLargeIncreased, implicitWidth)
            implicitWidth: deleteConfirmationLayout.implicitWidth + 2 * inset
            implicitHeight: deleteConfirmationLayout.implicitHeight + 2 * inset

            MouseArea {
                anchors.fill: parent
            }

            Elevation {
                anchors.fill: parent
                radius: parent.radius
                z: -1
                level: 3
            }

            ColumnLayout {
                id: deleteConfirmationLayout

                anchors.fill: parent
                anchors.margins: confirmation.inset
                spacing: Tokens.spacing.medium

                StyledText {
                    text: Tr.tr("Delete recording?")
                    color: Colours.palette.m3error
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
                }

                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    maximumLineCount: 4
                    elide: Text.ElideMiddle
                    text: Tr.tr("Recording '%1' will be permanently deleted.").arg(deleteConfirmation.path.split("/").pop())
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }

                AdaptiveActions {
                    Layout.topMargin: Tokens.spacing.small

                    TextButton {
                        id: cancelAction
                        text: Tr.trCtx("Cancel", "button")
                        Layout.fillWidth: true
                        type: TextButton.Tonal
                        onClicked: root.props.recordingConfirmDelete = ""
                    }

                    TextButton {
                        text: Tr.trCtx("Delete", "button")
                        Layout.fillWidth: true
                        type: TextButton.Tonal
                        inactiveColour: Colours.palette.m3errorContainer
                        inactiveOnColour: Colours.palette.m3onErrorContainer
                        onClicked: {
                            if (!deleteConfirmation.path || deleteConfirmation.path !== root.props.recordingConfirmDelete) return;
                            CUtils.deleteFile(Qt.resolvedUrl(deleteConfirmation.path));
                            root.props.recordingConfirmDelete = "";
                        }
                    }
                }
            }

            Behavior on scale {
                Anim {}
            }
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
