pragma ComponentBehavior: Bound
import QtQuick
import qs.components
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: groups[0]==="Touchpad" ? "touchpad_mouse" : groups[0]==="Cursor" ? "arrow_selector_tool" : groups[0]==="Gestures" ? "swipe" : "mouse"
    property list<string> groups: []
    readonly property var sections: ({
            Mouse: [
                {
                    title: "Pointer",
                    keys: ["input.sensitivity", "input.accel_profile", "input.left_handed"]
                },
                {
                    title: "Scrolling",
                    keys: ["input.natural_scroll", "input.scroll_factor", "input.scroll_method", "input.scroll_button", "input.scroll_button_lock"]
                }
            ],
            Touchpad: [
                {
                    title: "Taps and clicks",
                    keys: ["input.touchpad.tap-to-click", "input.touchpad.tap-and-drag", "input.touchpad.drag_lock", "input.touchpad.clickfinger_behavior", "input.touchpad.middle_button_emulation", "input.touchpad.tap_button_map"]
                },
                {
                    title: "Scrolling",
                    keys: ["input.touchpad.natural_scroll", "input.touchpad.scroll_factor"]
                },
                {
                    title: "Pointer movement",
                    keys: ["input.touchpad.disable_while_typing", "input.touchpad.flip_x", "input.touchpad.flip_y"]
                }
            ],
            Cursor: [
                {
                    title: "Cursor visibility",
                    keys: ["cursor.inactive_timeout", "cursor.hide_on_key_press", "cursor.hide_on_touch"]
                },
                {
                    title: "Pointer movement",
                    keys: ["cursor.no_warps", "cursor.warp_on_change_workspace", "cursor.hotspot_padding"]
                },
                {
                    title: "Magnification",
                    keys: ["cursor.zoom_factor", "cursor.zoom_rigid"]
                }
            ],
            Gestures: [
                {
                    title: "Workspace swipes",
                    keys: ["gestures.workspace_swipe_distance", "gestures.workspace_swipe_invert", "gestures.workspace_swipe_forever", "gestures.workspace_swipe_create_new", "gestures.workspace_swipe_cancel_ratio", "gestures.workspace_swipe_min_speed_to_force", "gestures.workspace_swipe_touch"]
                }
            ]
        })[groups[0]] ?? []
    readonly property string deviceKind: groups[0] ?? ""
    function fieldValue(key: string, fallback: var): var {
        return SystemControls.fields.find(field => field.key === key && field.available)?.value ?? fallback;
    }
    readonly property var examples: ({
        Mouse: [Tr.tr("Main mouse button"), Tr.tr("Switch the primary click between left and right.")],
        Touchpad: [Tr.tr("Two-finger scrolling"), Tr.tr("The arrow shows how content moves when you slide your fingers up.")],
        Cursor: [Tr.tr("Pointer magnification"), Tr.tr("The preview shows your current zoom factor.")],
        Gestures: [Tr.tr("Swipe between desktops"), Tr.tr("Reverse the direction if desktops move the wrong way.")]
    })
    ColumnLayout {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Tokens.spacing.large
        SettingsHero {
            objectName: "hero-InputDevicePage"
            visible: !root.compactHeader
            heading: root.examples[root.deviceKind]?.[0] ?? root.title
            hint: root.examples[root.deviceKind]?.[1] ?? ""
            warm: true
            illustration: Item {
                readonly property bool mouse: root.deviceKind === "Mouse"
                readonly property bool pad: root.deviceKind === "Touchpad"
                readonly property bool zoom: root.deviceKind === "Cursor"
                id: diagram
                Rectangle {
                    anchors.centerIn: parent
                    width: (diagram.mouse ? 50 : 116) * Tokens.scale
                    height: 76 * Tokens.scale
                    radius: diagram.mouse ? width / 2 : Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHigh
                    Row {
                        visible: diagram.mouse || diagram.pad
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (diagram.pad ? 23 : 9) * Tokens.scale
                        spacing: 4 * Tokens.scale
                        Repeater {
                            model: 2
                            Rectangle {
                                required property int index
                                width: (diagram.pad ? 12 : 16) * Tokens.scale
                                height: (diagram.pad ? 36 : 26) * Tokens.scale
                                radius: width / 2
                                color: diagram.pad || index === (root.fieldValue("input.left_handed",false) ? 1 : 0)
                                    ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
                            }
                        }
                    }
                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: !diagram.mouse
                        anchors.horizontalCenterOffset: diagram.pad ? 34 * Tokens.scale : 0
                        text: diagram.pad ? (root.fieldValue("input.touchpad.natural_scroll",false) ? "arrow_upward" : "arrow_downward")
                              : diagram.zoom ? "arrow_selector_tool" : (root.fieldValue("gestures.workspace_swipe_invert",false) ? "swipe_left" : "swipe_right")
                        color: Colours.palette.m3onSurface
                        fontStyle: Tokens.font.icon.large
                        scale: diagram.zoom ? Math.max(0.5,Math.min(2,root.fieldValue("cursor.zoom_factor",1))) : 1
                    }
                }
            }
        }
        ToggleRow {
            visible: root.groups[0] === "Mouse"
            objectName: "appearanceAutoscroll"
            text: Tr.tr("Middle-click autoscroll")
            subtext: Tr.tr("Hold the wheel briefly, then move. Short clicks keep tab and link actions; Esc stops.")
            checked: Tiling.autoscroll
            onToggled: Tiling.set("autoscroll", checked)
        }
        Repeater {
            model: root.sections
            delegate: SettingsCard {
                id: deviceSection
                title: Tr.tr(modelData.title)
                icon: modelData.title==="Scrolling" ? "swap_vert" : root.pageIcon
                required property var modelData
                Layout.fillWidth: true
                SystemSettingsSection {
                    keys: deviceSection.modelData.keys
                }
            }
        }
    }
}
