pragma ComponentBehavior: Bound
import qs.components
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    // GPU types, ordered to match config::GpuType (Auto, Nvidia, Generic, None)
    readonly property list<MenuItem> gpuItems: [
        MenuItem {
            text: Tr.trCtx("Auto", "gpu type")
        },
        MenuItem {
            text: "NVIDIA"
        },
        MenuItem {
            text: Tr.trCtx("Generic", "gpu type")
        },
        MenuItem {
            text: Tr.trCtx("None", "gpu type")
        }
    ]

    pageIcon: "build"
    title: Tr.tr("Services")

    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter

        SettingsCard {
            title: Tr.tr("Session")
            description: Tr.tr("Choose what runs at sign-in or inspect a running service.")
            icon: "account_circle"

            ActionGrid {
                NavRow {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    first: true
                    last: true
                    text: Tr.tr("Autostart")
                    icon: "play_circle"
                    onClicked: root.nState.openPage("autostart")
                }
                NavRow {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    first: true
                    last: true
                    text: Tr.tr("User services and timers")
                    icon: "settings_applications"
                    subtext: Tr.tr("Manage background services for your session")
                    onClicked: root.nState.openSubPage(2)
                }
            }
        }

        SettingsHero {
            id: cadence
            objectName: "monitoringInterval"
            visible: !root.compactHeader
            readonly property real seconds: GlobalConfig.dashboard.resourceUpdateInterval / 1000
            heading: Tr.tr("Refresh every %1 s").arg(seconds.toLocaleString(Qt.locale(Tr.language), "f", 1))
            hint: Gpu.name ? Tr.tr("Monitoring: %1").arg(Gpu.name) : Tr.tr("CPU, memory and GPU update interval (seconds)")
            illustration: Item {
                Row {
                    anchors.centerIn: parent
                    spacing: 3 * Tokens.scale
                    Repeater {
                        model: 20
                        Rectangle {
                            required property int index
                            width: 4 * Tokens.scale
                            height: (index % Math.max(1, Math.round(2 * cadence.seconds)) === 0 ? 50 : 12) * Tokens.scale
                            anchors.verticalCenter: parent.verticalCenter
                            radius: width / 2
                            color: cadence.ink
                        }
                    }
                }
            }
        }
        SettingsCard {
            title: Tr.tr("Polling")
            icon: "monitor_heart"

            StepperRow {
                first: true
                label: Tr.tr("System stats refresh")
                // TRANSLATORS: CPU and GPU are hardware abbreviations, leave them untranslated
                subtext: Tr.tr("CPU, memory and GPU update interval (seconds)")
                value: GlobalConfig.dashboard.resourceUpdateInterval / 1000
                from: 0.5
                to: 10
                stepSize: 0.5
                onMoved: v => {
                    return GlobalConfig.dashboard.resourceUpdateInterval = Math.round(v * 1000);
                }
            }

        }
        SettingsCard {
            title: Tr.tr("GPU")
            icon: "monitor"
            badge: root.gpuItems[GlobalConfig.services.gpuType]?.text ?? ""
            collapsible: true
            expanded: false
            SelectRow {
                last: true
                label: Tr.tr("GPU")
                subtext: Gpu.name ? Tr.tr("Monitoring: %1").arg(Gpu.name) : Tr.tr("Override for GPU type")
                menuOnTop: true
                menuItems: root.gpuItems
                active: root.gpuItems[GlobalConfig.services.gpuType]
                onSelected: item => {
                    return GlobalConfig.services.gpuType = root.gpuItems.indexOf(item);
                }
            }
        }
    }
}
