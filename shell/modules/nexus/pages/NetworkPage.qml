pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "wifi"

    title: Tr.tr("Network")
    property bool externalVpnExpanded: false
    property bool hotspotExpanded: false

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        ConnectionHero {
            objectName: "internetPath"
            heading: Nmcli.activeConnection || Tr.tr("Internet access")
            hint: CaptivePortal.requiresSignIn ? Tr.tr("Sign in to this network to access the Internet")
                : connected ? Tr.tr("Internet available") : Tr.tr("Internet access is limited or not yet checked")
            connected: CaptivePortal.status === "online"
            symbol: "public"
        }
        SettingsCard {
            title:Tr.tr("Connectivity and sign-in")
            icon:"public"
            RowButton {visible:CaptivePortal.requiresSignIn;text:Tr.tr("Sign in to network");icon:"login";onClicked:CaptivePortal.signIn()}
            RowButton {text:Tr.tr("Check Internet access");icon:"refresh";onClicked:CaptivePortal.check()}
            ToggleRow {first:true;last:true;text:Tr.tr("Automatically open network sign-in");checked:GlobalConfig.general.network.captivePortalAutoOpen;onToggled:GlobalConfig.general.network.captivePortalAutoOpen=checked}
            InfoRow {visible:!NetworkService.state.connectivityCheckAvailable;first:true;last:true;label:Tr.tr("Connectivity checks");value:Tr.tr("No connectivity check endpoint is configured in NetworkManager")}
            FeatureError {error:DesktopConveniences.error}
        }
        Timer {
            running: root.visible && Nmcli.wifiEnabled
            repeat: true
            triggeredOnStart: true
            interval: GlobalConfig.nexus.networkRescanInterval
            onTriggered: Nmcli.rescanWifi()
        }

        Timer {
            id: wifiScanDelay

            interval: 100
            onTriggered: Nmcli.rescanWifi()
        }

        Connections {
            function onWifiEnabledChanged(): void {
                if (Nmcli.wifiEnabled)
                    wifiScanDelay.start();
            }

            target: Nmcli
        }

        Loader {
            Layout.fillWidth: true
            active: Nmcli.hasAvailableEthernet
            visible: active
            asynchronous: true

            sourceComponent: EthernetSection {
                nState: root.nState
                cappedWidth: root.cappedWidth
            }
        }

        SettingsCard {
            title: Tr.tr("Wireless networks")
            icon: "wifi"
            ToggleRow {
                first: true
                text: Tr.tr("Wi-Fi")
                font: Tokens.font.body.medium
                horizontalPadding: Tokens.padding.largeIncreased
                checked: Nmcli.wifiEnabled
                onToggled: Nmcli.enableWifi(checked)
            }

            NetworkList {
                Layout.bottomMargin: Nmcli.wifiEnabled && Nmcli.networks.length > GlobalConfig.nexus.maxNetworksShown ? 0 : -parent.spacing
                nState: root.nState
                limit: GlobalConfig.nexus.maxNetworksShown

                Behavior on Layout.bottomMargin {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            // All networks button, only when > max networks
            RowButton {
                Layout.preferredHeight: Nmcli.wifiEnabled && Nmcli.networks.length > GlobalConfig.nexus.maxNetworksShown ? implicitHeight : 0
                clip: true

                icon: "expand_content"
                // TRANSLATORS: %1 = number of networks found
                text: Tr.tr("Show all networks (%1)").arg(Nmcli.networks.length)
                trailingIcon: "chevron_right"
                onClicked: root.nState.openSubPage(5) // All networks sub-page

                Behavior on Layout.preferredHeight {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            // Saved networks button
            RowButton {
                icon: "bookmark"
                text: Tr.tr("Saved networks")
                trailingIcon: "chevron_right"
                onClicked: root.nState.openSubPage(6) // Saved networks sub-page
            }

            RowButton {
                last: true
                icon: "add"
                text: Tr.tr("Add network")
                disabled: !Nmcli.wifiEnabled
                onClicked: root.nState.openSubPage(2) // Add network sub-page
            }
        }
        FeatureError {
            error: Nmcli.lastError
        }
        SettingsCard {
            title: Tr.tr("VPN")
            icon: "vpn_key"
            VpnSection {
                nState: root.nState
                showHeader: false
            }
        }

        SettingsForm {
            title: Tr.tr("External VPN applications")
            icon: "vpn_key"
            visible: VPN.providers.length > 0

            expanded: root.externalVpnExpanded
            expansionHandler: value => root.externalVpnExpanded = value

            // ---- External VPN applications -------------------------------------------------------------
            ToggleRow {
                Layout.topMargin: Tokens.spacing.large
                Layout.fillWidth: true
                first: true
                text: Tr.tr("External VPN applications")
                font: Tokens.font.body.medium
                horizontalPadding: Tokens.padding.largeIncreased
                checked: VPN.connected
                // Connectable as long as there's a provider and we're not mid-switch.
                disabled: VPN.connecting || VPN.disconnecting || VPN.providers.length === 0
                onToggled: VPN.toggle()

                Timer {
                    running: root.visible
                    repeat: true
                    triggeredOnStart: true
                    interval: 5000
                    onTriggered: {
                        VPN.checkStatus();
                        if (VPN.connected)
                            VPN.refreshStats();
                    }
                }
            }

            ItemList {
                id: providerList

                showList: true
                placeholderIcon: "add_circle"
                placeholderText: Tr.tr("No VPN providers configured")

                model: ScriptModel {
                    values: [...VPN.providers]
                }

                delegate: Item {
                    id: provider

                    required property var modelData // QML types are annoying (causes null errors on destruction if typed correctly)
                    required property int index
                    readonly property bool isSelected: modelData.id === VPN.selectedProvider
                    readonly property bool isConnected: isSelected && VPN.connected

                    anchors.left: providerList.list.contentItem.left
                    anchors.right: providerList.list.contentItem.right
                    implicitHeight: providerLayout.implicitHeight + providerLayout.anchors.margins * 2

                    transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                    StateLayer {
                        id: pressArea1
                        disabled: provider.isSelected
                        radius: Tokens.rounding.extraSmall
                        onClicked: {
                            if (!provider.isSelected)
                                VPN.setActiveProvider(provider.index);
                        }
                    }

                    RowLayout {
                        id: providerLayout

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        StyledRect {
                            implicitWidth: implicitHeight
                            implicitHeight: providerIcon.implicitHeight + Tokens.padding.small * 2
                            radius: Tokens.rounding.full
                            color: provider.isConnected ? Colours.palette.m3primaryContainer : provider.isSelected ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHighest

                            MaterialIcon {
                                id: providerIcon

                                anchors.centerIn: parent
                                text: provider.isConnected || provider.isSelected ? "vpn_key" : "vpn_key_off"
                                fill: provider.isConnected ? 1 : 0
                                color: provider.isConnected ? Colours.palette.m3onPrimaryContainer : provider.isSelected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                fontStyle: Tokens.font.icon.medium
                                animate: true
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: provider.modelData.displayName || provider.modelData.name
                                font: Tokens.font.body.medium
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: {
                                    if (!provider.isSelected)
                                        return Tr.tr("Tap to select");
                                    if (VPN.connecting)
                                        return Tr.tr("Connecting...");
                                    if (VPN.disconnecting)
                                        return Tr.tr("Disconnecting...");
                                    switch (VPN.status.state) {
                                    case "connected":
                                        return Tr.trCtx("Connected", "vpn state");
                                    case "needs-auth":
                                        return VPN.status.reason ? Tr.trMarked(VPN.status.reason) : Tr.tr("Authentication required");
                                    case "error":
                                        return VPN.status.reason ? Tr.trMarked(VPN.status.reason) : Tr.tr("An error occurred");
                                    default:
                                        return Tr.tr("Selected");
                                    }
                                }
                                color: {
                                    if (!provider.isSelected)
                                        return Colours.palette.m3onSurfaceVariant;
                                    switch (VPN.status.state) {
                                    case "connected":
                                        return Colours.palette.m3primary;
                                    case "needs-auth":
                                    case "error":
                                        return Colours.palette.m3error;
                                    default:
                                        return Colours.palette.m3secondary;
                                    }
                                }
                                font: Tokens.font.label.small
                                elide: Text.ElideRight
                                animate: true
                            }
                        }

                        Item {
                            Layout.rightMargin: Tokens.spacing.small
                            opacity: provider.isConnected && root?.cappedWidth > Tokens.sizes.nexus.networkShowVpnDetailWidth ? 1 : 0
                            visible: opacity > 0

                            implicitWidth: provider.isConnected && root?.cappedWidth > Tokens.sizes.nexus.networkShowVpnDetailWidth ? providerDetailRow.implicitWidth : 0
                            implicitHeight: providerDetailRow.implicitHeight

                            Behavior on opacity {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            RowLayout {
                                id: providerDetailRow

                                anchors.right: parent.right
                                spacing: Tokens.spacing.large

                                ColumnLayout {
                                    spacing: 0

                                    StyledText {
                                        Layout.alignment: Qt.AlignRight
                                        text: Tr.trCtx("Interface", "network interface")
                                        color: Colours.palette.m3onSurfaceVariant
                                        font: Tokens.font.label.small
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignRight
                                    }

                                    StyledText {
                                        Layout.alignment: Qt.AlignRight
                                        text: provider.modelData.interface
                                        color: Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                ColumnLayout {
                                    spacing: 0

                                    StyledText {
                                        Layout.alignment: Qt.AlignRight
                                        text: Tr.trCtx("Current ping", "round-trip latency to the VPN endpoint")
                                        color: Colours.palette.m3onSurfaceVariant
                                        font: Tokens.font.label.small
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignRight
                                    }

                                    RowLayout {
                                        Layout.alignment: Qt.AlignRight
                                        spacing: Tokens.spacing.small

                                        StyledRect {
                                            Layout.alignment: Qt.AlignVCenter
                                            implicitWidth: Math.round(Tokens.font.body.small.pointSize * 0.7)
                                            implicitHeight: implicitWidth
                                            radius: Tokens.rounding.full
                                            color: VPN.pingMs <= 80 ? Colours.palette.m3primary : VPN.pingMs <= 150 ? Colours.palette.m3tertiary : Colours.palette.m3error
                                        }

                                        StyledText {
                                            text: Tr.tr("%1 ms").arg(VPN.pingMs)
                                            color: Colours.palette.m3outline
                                            font: Tokens.font.label.small
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignRight
                                        }
                                    }
                                }
                            }
                        }

                        IconButton {
                            implicitWidth: implicitHeight + (Tokens.padding.large - padding) * 2
                            type: IconButton.Tonal
                            isRound: true
                            icon: "edit"
                            onClicked: {
                                root.nState.editingVpnIndex = provider.index;
                                root.nState.openSubPage(4); // Add/edit provider sub-page
                            }
                        }
                    }
                }
            }

            // Add provider
            RowButton {
                last: true
                icon: "add"
                text: Tr.tr("Add provider")
                onClicked: {
                    root.nState.editingVpnIndex = -1;
                    root.nState.openSubPage(4); // Add/edit provider sub-page
                }
            }
        }
        SettingsForm {
            title: Tr.tr("Wi-Fi hotspot")
            icon: "wifi_tethering"

            expanded: root.hotspotExpanded
            expansionHandler: value => root.hotspotExpanded = value
            HotspotSettings {
                visible: root.hotspotExpanded
            }
        }

        SettingsForm {
            title: Tr.tr("Advanced settings")
            icon: "settings"

            expanded: false

            StepperRow {
                first: true
                last: true
                label: Tr.tr("Wi-Fi rescan")
                subtext: Tr.tr("How often available networks are rescanned (seconds)")
                value: GlobalConfig.nexus.networkRescanInterval / 1000
                from: 5
                to: 120
                stepSize: 5
                onMoved: v => GlobalConfig.nexus.networkRescanInterval = Math.round(v * 1000)
            }
        }
    }
}
