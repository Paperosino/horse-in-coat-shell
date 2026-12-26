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

    pageIcon: "window"
    title: Tr.tr("Windows & workspaces")
    objectName: "windowBehaviorPage"

    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter

        SettingsHero {
            id: layoutPreview
            objectName: "windowArrangement"
            visible: !root.compactHeader
            heading: LayoutModes.modes.find(item => item.id === LayoutModes.mode)?.label ?? Tr.tr("Window layout")
            hint: ({
                tiling: Tr.tr("Windows share the available space without overlapping."),
                scrolling: Tr.tr("Scroll sideways between columns of windows."),
                stacking: Tr.tr("Move and overlap windows freely."),
                canvas: Tr.tr("Pan and zoom across an infinite desktop.")
            })[LayoutModes.mode] ?? ""
            illustration: Item {
                Repeater {
                    model: ({
                        tiling: [[8,6,44,88],[54,6,38,42],[54,52,38,42]],
                        scrolling: [[0,6,25,88],[27,6,46,88],[75,6,25,88]],
                        stacking: [[12,3,53,65],[24,18,53,65],[36,33,53,65]],
                        canvas: [[8,5,27,36],[43,16,44,52],[19,57,19,26]]
                    })[LayoutModes.mode] ?? []
                    Rectangle {
                        required property var modelData
                        required property int index
                        x: parent.width * modelData[0] / 100
                        y: parent.height * modelData[1] / 100
                        width: parent.width * modelData[2] / 100
                        height: parent.height * modelData[3] / 100
                        radius: Tokens.rounding.small
                        color: index === 1 ? Colours.palette.m3primary : Colours.palette.m3surface
                        border.color: layoutPreview.ink
                        border.width: Tokens.scale
                    }
                }
            }
        }

        FeatureError {
            error: LayoutModes.error
        }

        SettingsCard {
            title: Tr.tr("Window layout")
            icon: "view_quilt"

            ActionGrid {
                objectName: "layoutChoices"
                Repeater {
                    model: LayoutModes.modes
                    RowButton {
                        required property var modelData
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        text: modelData.label
                        icon: modelData.icon
                        trailingIcon: LayoutModes.mode === modelData.id ? "check_circle" : ""
                        disabled: LayoutModes.busy
                        first: true
                        last: true
                        onClicked: if (LayoutModes.mode !== modelData.id) LayoutModes.select(modelData.id)
                    }
                }
            }

            NavRow {
                first: true
                last: true
                text: Tr.tr("Configure canvas zoom and grid")
                icon: "tune"
                onClicked: root.nState.openSubPage(1)
            }
        }

        SettingsCard {
            title: Tr.tr("Workspace navigation")
            icon: "grid_view"

            ToggleRow {
                objectName: "followWorkspaceMove"
                text: Tr.tr("Follow windows moved to an adjacent workspace")
                subtext: Tr.tr("Turn off to send a window with a shortcut and keep working here.")
                checked: LayoutModes.config.followWorkspaceMove !== false
                onToggled: LayoutModes.save("followWorkspaceMove", checked)
            }

            ToggleRow {
                objectName: "switcherCurrentWorkspace"
                text: Tr.tr("Limit Alt+Tab to the current workspace")
                subtext: Tr.tr("In stacking mode, include minimized windows here and pinned windows on this display.")
                checked: LayoutModes.config.switcherCurrentWorkspace === true
                onToggled: LayoutModes.save("switcherCurrentWorkspace", checked)
            }

            SystemSettingsSection {
                keys: ["misc.close_special_on_empty", "binds.allow_workspace_cycles", "binds.workspace_back_and_forth"]
            }
        }
        SettingsCard {
            title: Tr.tr("Window focus")
            icon: "center_focus_strong"

            ToggleRow {
                text: Tr.tr("Switch windows on hover in tiling mode")
                checked: Tiling.focusOnHover
                onToggled: Tiling.set("focusOnHover", checked)
            }

            SystemSettingsSection {
                keys: ["input.float_switch_override_focus", "misc.focus_on_activate", "misc.mouse_move_focuses_monitor", "misc.new_window_takes_over_fullscreen"]
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Window resizing")
            icon: "aspect_ratio"

            ToggleRow {
                objectName: "stackSnapAssist"
                text: Tr.tr("Suggest other windows after snapping in stacking mode")
                checked: LayoutModes.config.stackSnapAssist !== false
                onToggled: LayoutModes.save("stackSnapAssist", checked)
            }

            ToggleRow {
                objectName: "pipRemember"
                text: Tr.tr("Remember Picture-in-Picture size and position")
                subtext: Tr.tr("Turn off to let the app place new video windows.")
                checked: LayoutModes.config.pipRemember !== false
                onToggled: LayoutModes.save("pipRemember", checked)
            }

            SystemSettingsSection {
                keys: ["general.resize_on_border", "general.extend_border_grab_area", "general.hover_icon_on_border"]
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Overview motion")
            icon: "animation"

            GenericSettingRow {
                spec: ({
                        "label": "Drag smoothing (ms)",
                        "type": "int",
                        "min": 0,
                        "max": 120,
                        "step": 5
                    })
                value: LayoutModes.config.overviewDragMs
                onEdited: v => {
                    return LayoutModes.save("overviewDragMs", v);
                }
            }

            GenericSettingRow {
                spec: ({
                        "label": "Overview animation duration (ms)",
                        "type": "int",
                        "min": 120,
                        "max": 700,
                        "step": 20
                    })
                value: LayoutModes.config.overviewMotionMs
                onEdited: v => {
                    return LayoutModes.save("overviewMotionMs", v);
                }
            }
        }

    }
}
