pragma ComponentBehavior: Bound
import Hyprstack.Config
import Hyprstack.I18n
import QtQuick
import QtQuick.Layouts
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    pageIcon: "view_quilt"
    title: Tr.tr("Infinite canvas")

    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter

        FeatureError {
            error: LayoutModes.error
        }

        SettingsHero {
            id: canvasExample
            objectName: "canvasPreview"
            visible: !root.compactHeader
            heading: Tr.tr("Camera") + " · " + Math.round((LayoutModes.config.canvasZoom ?? 1) * 100) + "%"
            hint: Tr.tr("Super+O: overview; Super+middle-drag: pan; Ctrl+wheel: zoom")
            illustration: Rectangle {
                id: world
                color: Colours.palette.m3surfaceContainer
                radius: Tokens.rounding.large
                Grid {
                    visible: LayoutModes.config.canvasGrid ?? true
                    anchors.centerIn: parent
                    columns: 10
                    spacing: Tokens.spacing.medium
                    Repeater {
                        model: 50
                        Rectangle { width: 2 * Tokens.scale; height: width; radius: width; color: Colours.palette.m3outline }
                    }
                }
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        readonly property real zoom: Math.max(0.5, Math.min(1.3, LayoutModes.config.canvasZoom ?? 1))
                        width: world.width * 0.24 * zoom
                        height: world.height * 0.38 * zoom
                        radius: Tokens.rounding.small
                        color: [Colours.palette.m3primary, Colours.palette.m3secondary, Colours.palette.m3tertiary][index]
                        x: world.width * (0.22 + index * 0.27) - width / 2
                        y: world.height * (index === 1 ? 0.64 : 0.39) - height / 2
                    }
                }
                Rectangle {
                    visible: LayoutModes.config.canvasMinimap ?? true
                    anchors { right:parent.right; bottom:parent.bottom; margins: Tokens.spacing.small }
                    width: world.width * 0.2
                    height: world.height * 0.26
                    radius: Tokens.rounding.extraSmall
                    color: Colours.palette.m3surfaceContainerHighest
                    border.color: Colours.palette.m3outline
                    Rectangle { anchors.centerIn:parent; width:parent.width*0.55; height:parent.height*0.6; color:Colours.palette.m3primary }
                }
            }
        }
        InfoRow {
            visible: root.compactHeader
            label: Tr.tr("Controls")
            value: canvasExample.hint
        }

        RowButton {
            visible: LayoutModes.mode !== "canvas"
            text: Tr.tr("Activate canvas")
            icon: "gesture"
            disabled: LayoutModes.busy || !LayoutModes.config.canvasAvailable
            onClicked: LayoutModes.select("canvas")
        }

        SettingsCard {
            title: Tr.tr("Keyboard shortcuts")
            icon: "keyboard"
            collapsible: true
            expanded: false
            InfoRow {
                first: true
                last: true
                label: Tr.tr("Keyboard")
                value: Tr.tr("Super+arrows: focus; Super+Ctrl+arrows: pan; Super+Ctrl + / - / 0: zoom")
            }

            InfoRow {
                first: true
                last: true
                label: Tr.tr("Keyboard shortcuts")
                value: Tr.tr("Super+F1: shortcut help and window modes")
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Camera")
            icon: "videocam"

            ToggleRow {
                text: Tr.tr("Animate camera transitions")
                subtext: LayoutModes.reducedMotion ? Tr.tr("Disabled while reduced motion is on") : ""
                enabled: !LayoutModes.reducedMotion
                checked: !LayoutModes.reducedMotion && LayoutModes.config.canvasAnimate !== false
                onToggled: LayoutModes.save("canvasAnimate", checked)
            }

            GenericSettingRow {
                spec: ({
                        "label": "Overview zoom",
                        "type": "number",
                        "min": LayoutModes.config.canvasMinZoom ?? 0.1,
                        "max": Math.min(2, LayoutModes.config.canvasMaxZoom ?? 2.5)
                    })
                value: LayoutModes.config.canvasZoom
                onEdited: v => {
                    return LayoutModes.save("canvasZoom", v);
                }
            }

            GenericSettingRow {
                spec: ({
                        "label": "Minimum zoom",
                        "type": "number",
                        "min": 0.05,
                        "max": 1
                    })
                value: LayoutModes.config.canvasMinZoom
                onEdited: v => {
                    return LayoutModes.save("canvasMinZoom", v);
                }
            }

            GenericSettingRow {
                spec: ({
                        "label": "Maximum zoom",
                        "type": "number",
                        "min": 1,
                        "max": 5
                    })
                value: LayoutModes.config.canvasMaxZoom
                onEdited: v => {
                    return LayoutModes.save("canvasMaxZoom", v);
                }
            }

            GenericSettingRow {
                spec: ({
                        "label": "Zoom step",
                        "type": "number",
                        "min": 0.01,
                        "max": 0.5
                    })
                value: LayoutModes.config.canvasZoomStep
                onEdited: v => {
                    return LayoutModes.save("canvasZoomStep", v);
                }
            }

            GenericSettingRow {
                spec: ({
                        "label": "Pan sensitivity",
                        "type": "number",
                        "min": 0.1,
                        "max": 5
                    })
                value: LayoutModes.config.canvasPanSpeed
                onEdited: v => {
                    return LayoutModes.save("canvasPanSpeed", v);
                }
            }
        }

        SettingsCard {
            title: Tr.tr("Placement")
            icon: "dashboard"

            GenericSettingRow {
                spec: ({
                        "label": "New window spacing",
                        "type": "int",
                        "min": 0,
                        "max": 300
                    })
                value: LayoutModes.config.canvasGap
                onEdited: v => {
                    return LayoutModes.save("canvasGap", v);
                }
            }

            ToggleRow {
                text: Tr.tr("Show canvas grid")
                checked: LayoutModes.config.canvasGrid ?? true
                onToggled: LayoutModes.save("canvasGrid", checked)
            }

            ToggleRow {
                text: Tr.tr("Sticky windows")
                subtext: Tr.tr("Keep the window spacing at neighbouring edges. Drag further to detach and overlap.")
                checked: !!LayoutModes.config.canvasSticky
                onToggled: LayoutModes.save("canvasSticky", checked)
            }

            ToggleRow {
                text: Tr.tr("Snap windows to grid")
                checked: !!LayoutModes.config.canvasSnap
                onToggled: LayoutModes.save("canvasSnap", checked)
            }

            GenericSettingRow {
                visible: !!LayoutModes.config.canvasSnap
                spec: ({
                        "label": "Grid step",
                        "type": "int",
                        "min": 24,
                        "max": 300
                    })
                value: LayoutModes.config.canvasSnapSize
                onEdited: v => {
                    return LayoutModes.save("canvasSnapSize", v);
                }
            }

            ToggleRow {
                text: Tr.tr("Focus canvas windows on hover")
                checked: !!LayoutModes.config.canvasHoverFocus
                onToggled: LayoutModes.save("canvasHoverFocus", checked)
            }

            ToggleRow {
                text: Tr.tr("Show canvas minimap")
                checked: LayoutModes.config.canvasMinimap ?? true
                onToggled: LayoutModes.save("canvasMinimap", checked)
            }

            ToggleRow {
                text: Tr.tr("Remember canvas positions")
                checked: LayoutModes.config.canvasRemember ?? true
                onToggled: LayoutModes.save("canvasRemember", checked)
            }
        }

        SettingsCard {
            title: Tr.tr("Canvas actions")
            icon: "open_with"

            RowButton {
                text: Tr.tr("Zoom in")
                icon: "zoom_in"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("zoom in")
            }

            RowButton {
                text: Tr.tr("Zoom out")
                icon: "zoom_out"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("zoom out")
            }

            RowButton {
                text: Tr.tr("Reset zoom")
                icon: "center_focus_strong"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("zoom reset")
            }

            RowButton {
                text: Tr.tr("Fit all windows")
                icon: "zoom_out_map"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("fit")
            }

            RowButton {
                text: Tr.tr("Arrange canvas windows")
                icon: "grid_view"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("arrange")
            }

            RowButton {
                text: Tr.tr("Undo canvas action")
                icon: "undo"
                disabled: LayoutModes.mode !== "canvas" || LayoutModes.busy
                onClicked: LayoutModes.action("undo")
            }
        }
    }
}
