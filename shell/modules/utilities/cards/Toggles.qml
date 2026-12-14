pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Hyprstack.Components
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.bar.popouts as BarPopouts

ShellSurface {
    id: root

    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts

    property var allowed: null
    readonly property var quickToggles: {
        const seenIds = new Set();

        const entries=root.allowed ? ControlLayout.parts.switches.map(id=>({id,enabled:true})) : Config.utilities.quickToggles.values;
        return entries.filter(item => {
            if (item.id==="ethernet" && !Nmcli.ethernetDevices.length) return false;
            if (!item.enabled || (root.allowed && !root.allowed(item.id)))
                return false;

            if (seenIds.has(item.id)) {
                return false;
            }

            if (item.id === "wifi" && !Nmcli.hasWirelessHardware)
                return false;

            if (item.id === "vpn") {
                return GlobalConfig.utilities.vpn.selectedProvider.length > 0;
            }

            seenIds.add(item.id);
            return true;
        });
    }
    readonly property int capacity: Math.max(1, Math.min(6, Math.floor((width - 2 * inset + Tokens.spacing.small) / (48 * Tokens.scale + Tokens.spacing.small))))
    readonly property int rows: Math.ceil(quickToggles.length/capacity)
    readonly property int perRow: Math.ceil(quickToggles.length/Math.max(1,rows))
    visible:quickToggles.length>0

    implicitHeight: layout.implicitHeight + 2 * root.inset


    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: root.inset
        spacing: root.gap

        StyledText {
            text: Tr.tr("Quick toggles")
            font: Tokens.font.title.small
        }

        Repeater {
            model:root.rows
            QuickToggleRow {
                required property int index
                model:root.quickToggles.slice(index*root.perRow,(index+1)*root.perRow)
            }
        }
    }

    component QuickToggleRow: ButtonRow {
        property alias model: repeater.model

        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Repeater {
            id: repeater

            delegate: DelegateChooser {
                role: "id"

                DelegateChoice {
                    roleValue: "wifi"
                    delegate: Toggle {
                        icon: "wifi"
                        Accessible.name: Tr.tr("Wi-Fi")
                        checked: Nmcli.wifiEnabled
                        onClicked: Nmcli.toggleWifi()
                    }
                }
                DelegateChoice {
                    roleValue: "bluetooth"
                    delegate: Toggle {
                        icon: "bluetooth"
                        Accessible.name: Tr.tr("Bluetooth")
                        checked: Bluetooth.defaultAdapter?.enabled ?? false
                        onClicked: {
                            const adapter = Bluetooth.defaultAdapter;
                            if (adapter)
                                adapter.enabled = !adapter.enabled;
                        }
                    }
                }
                DelegateChoice {
                    roleValue:"homeFolder"
                    delegate:Toggle {
                        icon:"home"
                        isToggle:false
                        Accessible.name:Tr.tr("Home folder")
                        onClicked:{
                            root.screenState.session=false;
                            DesktopJobs.request("integration.open",{target:"home"});
                        }
                    }
                }
                DelegateChoice {
                    roleValue:"screenshot"
                    delegate:Toggle {
                        icon:"screenshot"
                        isToggle:false
                        Accessible.name:Tr.tr("Take a screenshot")
                        onClicked:{
                            root.screenState.session=false;
                            Quickshell.execDetached(["hics","screenshot","--region","slurp"]);
                        }
                    }
                }
                DelegateChoice {
                    roleValue:"nightLight"
                    delegate:Toggle {
                        icon:"nightlight"
                        Accessible.name:Tr.tr("Night light")
                        checked:DesktopFeedback.night.enabled && !DesktopFeedback.night.paused
                        onClicked: DesktopFeedback.update("night",{enabled:!checked,paused:false})
                    }
                }
                DelegateChoice {
                    roleValue:"keepAwake"
                    delegate:Toggle {
                        icon:"bedtime_off"
                        Accessible.name:Tr.tr("Keep awake")
                        checked:IdleInhibitor.enabled
                        onClicked:IdleInhibitor.enabled=!IdleInhibitor.enabled
                    }
                }
                DelegateChoice {
                    roleValue:"ethernet"
                    delegate:Toggle {
                        icon:"lan"
                        isToggle:false
                        Accessible.name:Tr.tr("Ethernet")
                        onClicked:{root.screenState.session=false; WindowFactory.openPage("network");}
                    }
                }
                DelegateChoice {
                    roleValue: "mic"
                    delegate: Toggle {
                        icon: "mic"
                        Accessible.name: Tr.tr("Microphone")
                        enabled:!!Audio.source?.audio && !Audio.privacyMuted
                        checked: !Audio.sourceMuted
                        onClicked: {
                            Audio.setStreamMuted(Audio.source,!Audio.sourceMuted);
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "settings"
                    delegate: Toggle {
                        icon: "settings"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            if (root.allowed) {root.screenState.session=false;WindowFactory.openPage("panel-options");}
                            else WindowFactory.create();
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "gameMode"
                    delegate: Toggle {
                        icon: "gamepad"
                        Accessible.name: Tr.tr("Game mode")
                        checked: GameMode.enabled
                        onClicked: GameMode.enabled = !GameMode.enabled
                    }
                }
                DelegateChoice {
                    roleValue: "dnd"
                    delegate: Toggle {
                        icon: "notifications_off"
                        Accessible.name: Tr.tr("Do not disturb")
                        checked: Notifs.dnd
                        onClicked: Notifs.dnd = !Notifs.dnd
                    }
                }
                DelegateChoice {
                    roleValue: "presentation"
                    delegate: Toggle {
                        icon: "present_to_all"
                        Accessible.name: Tr.tr("Presentation mode")
                        checked: Presentation.active
                        onClicked: { if (Presentation.active) Presentation.end(); else Presentation.begin(root.screenState.modelData.name); }
                    }
                }
                DelegateChoice {
                    roleValue: "camera"
                    delegate: Toggle {
                        icon: "videocam_off"
                        Accessible.name: Tr.tr("Block camera")
                        checked: DesktopConveniences.cameraBlocked
                        enabled: !DesktopConveniences.busy
                        onClicked: DesktopConveniences.setCameraBlocked(!DesktopConveniences.cameraBlocked)
                    }
                }
                DelegateChoice {
                    roleValue: "vpn"
                    delegate: Toggle {
                        icon: "vpn_key"
                        Accessible.name: Tr.tr("VPN")
                        checked: VPN.connected && VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        enabled: !VPN.connecting && !VPN.disconnecting
                        isToggle: VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: VPN.toggle()
                    }
                }
            }
        }
    }

    component Toggle: IconButton {
        hintText: Accessible.name
        inactiveOnColour: Colours.palette.m3onSurfaceVariant
        inactiveColour: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
        fillWidth: true
        isToggle: true
        isRound: true
        shapeMorph: true
    }
}
