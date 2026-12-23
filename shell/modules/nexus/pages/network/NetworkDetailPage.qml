pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

// Detail / settings sub-page for the active Wi-Fi network. Reached by tapping
// the active network row (settings icon) on NetworkPage.
PageBase {
    id: root
    pageIcon: "wifi"

    property bool pending: false
    property string operationError
    function finish(result: var): void {
        pending = false;
        operationError = result.success ? "" : result.error || Tr.tr("Network operation failed");
    }
    readonly property string ssid: nState.selectedNetworkSsid
    readonly property var ap: Nmcli.findNetwork(root.ssid)
    readonly property var details: Nmcli.wirelessDeviceDetails
    readonly property bool isActive: !!Nmcli.active && Nmcli.active.ssid === root.ssid

    // Locally-edited IPv4 form state.
    property string ipMethod: "auto" // "auto" | "auto-dns" | "manual"
    property bool ipLoaded: false
    property bool savingIp: false
    property bool autoconnect: true

    // Snapshot of the saved IPv4 config, so the Apply button only shows up once
    // something actually changed.
    property string origMethod: "auto"
    property string origAddress: ""
    property string origGateway: ""
    property string origDns: ""

    readonly property bool hasChanges: root.ipLoaded && (root.ipMethod !== root.origMethod || (root.ipMethod === "manual" && (addressField.text.trim() !== root.origAddress || gatewayField.text.trim() !== root.origGateway)) || ((root.ipMethod === "manual" || root.ipMethod === "auto-dns") && dnsField.text.trim() !== root.origDns))
    readonly property bool showDnsSettings: root.ipMethod === "manual" || root.ipMethod === "auto-dns"

    function loadIpConfig(): void {
        if (!root.ssid)
            return;
        Nmcli.getIpv4Config(root.ssid, cfg => {
            if (!cfg)
                return;
            root.ipMethod = cfg.method; // "auto" | "auto-dns" | "manual"
            methodSelect.active = cfg.method === "manual" ? manualItem : (cfg.method === "auto-dns" ? autoDnsItem : autoItem);
            addressField.text = cfg.address;
            gatewayField.text = cfg.gateway;
            dnsField.text = cfg.dns;
            root.autoconnect = cfg.autoconnect;
            root.origMethod = cfg.method;
            root.origAddress = cfg.address;
            root.origGateway = cfg.gateway;
            root.origDns = cfg.dns;
            root.ipLoaded = true;
        });
    }

    function saveIpConfig(): void {
        if (!root.ssid)
            return;
        root.savingIp = true;
        Nmcli.setIpv4Config(root.ssid, {
            method: root.ipMethod,
            address: addressField.text.trim(),
            gateway: gatewayField.text.trim(),
            dns: dnsField.text.trim()
        }, result => {
            root.savingIp = false;
            if (!(result && result.success)) {
                if (root.ipMethod === "manual")
                    addressField.isError = true;
                else
                    dnsField.isError = true;
            } else {
                root.origMethod = root.ipMethod;
                root.origAddress = addressField.text.trim();
                root.origGateway = gatewayField.text.trim();
                root.origDns = dnsField.text.trim();
            }
        });
    }

    // Keep a saved network editable when the access point goes out of range.
    onApChanged: {
        if (!nState.networkDetailsFromSaved && !root.pending && root.ipLoaded && !root.ap && !Nmcli.hasSavedProfile(root.ssid))
            nState.closeSubPage();
    }

    title: root.ssid || Tr.tr("Network")
    isSubPage: true

    Component.onCompleted: {
        Nmcli.getWirelessDeviceDetails("", () => {});
        loadIpConfig();
    }

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        ConnectionHero {
            objectName: "wifiConnection"
            connected: root.isActive
            pending: root.pending
            strength: root.ap?.strength ?? -1
            symbol: "wifi"
            heading: root.pending ? Tr.tr("Updating connection…") : root.isActive ? Tr.trCtx("Connected", "network connected") : Tr.tr("Disconnected")
            hint: root.ap ? [root.ap.security || Tr.trCtx("Open", "wifi security type"), Strings.percent(root.ap.strength),
                root.ap.frequency > 0 ? Tr.tr("%1 MHz").arg(root.ap.frequency) : ""].filter(Boolean).join("  ·  ") : Tr.tr("Not in range")
        }
        FeatureError { error: root.operationError }
        RowButton {
            visible: root.isActive || (!!root.ap && Nmcli.hasSavedProfile(root.ssid))
            text: root.isActive ? Tr.tr("Disconnect") : Tr.tr("Connect")
            icon: root.isActive ? "link_off" : "wifi"
            disabled: root.pending || root.savingIp || !!Nmcli.connectingSsid()
            onClicked: {
                root.pending = true;
                const done = result => { if (root) root.finish(result); };
                if (root.isActive) Nmcli.disconnectFromNetwork(root.ssid, done);
                else Nmcli.connectToNetwork(root.ssid, "", "", done);
            }
        }

        // ---- Connection info (only shows when active) ---------------------------------
        SettingsCard {
            title: Tr.tr("Connection")
            icon: "wifi"
            visible: root.isActive

            InfoRow {
                icon: "lan"
                label: Tr.tr("IP address")
                value: root.details?.ipAddress || "—"
                visible: root.isActive
            }

            InfoRow {
                icon: "router"
                label: Tr.tr("Gateway")
                value: root.details?.gateway || "—"
                visible: root.isActive
            }

            InfoRow {
                last: true
                icon: "memory"
                label: Tr.tr("MAC address")
                value: root.details?.macAddress || "—"
                visible: root.isActive
            }

            // ---- Behaviour -------------------------------------------------------
        }
        SettingsCard {
            title: Tr.tr("Behaviour")
            icon: "settings"

            ToggleRow {
                Layout.fillWidth: true
                first: true
                last: true
                text: Tr.tr("Connect automatically")
                subtext: Tr.tr("Join this network when it's in range")
                checked: root.autoconnect
                enabled: root.ipLoaded
                onToggled: {
                    root.autoconnect = checked;
                    Nmcli.setAutoconnect(root.ssid, checked, () => {});
                }
            }

            // ---- IPv4 ------------------------------------------------------------
        }
        SettingsCard {
            title: Tr.tr("IPv4")
            icon: "router"

            SelectRow {
                id: methodSelect

                first: true
                last: root.ipMethod === "auto"
                label: Tr.tr("IP assignment")
                // TRANSLATORS: DHCP and DNS are protocol names, leave them untranslated
                fallbackText: Tr.tr("Automatic (DHCP)")
                fallbackIcon: "lan"

                onSelected: item => root.ipMethod = item === manualItem ? "manual" : (item === autoDnsItem ? "auto-dns" : "auto")

                menuItems: [
                    MenuItem {
                        id: autoItem

                        icon: "lan"
                        text: Tr.tr("Automatic (DHCP)")
                    },
                    MenuItem {
                        id: autoDnsItem

                        icon: "dns"
                        text: Tr.tr("Automatic, DNS only")
                    },
                    MenuItem {
                        id: manualItem

                        icon: "edit"
                        text: Tr.trCtx("Manual", "ip configuration method")
                    }
                ]

                Behavior on bottomLeftRadius {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on bottomRightRadius {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            // Address + gateway: manual only. DNS: manual and DNS-only.
            Item {
                Layout.fillWidth: true
                Layout.topMargin: root.showDnsSettings ? Tokens.spacing.large : -parent.spacing
                implicitHeight: root.showDnsSettings ? dnsColumn.implicitHeight : 0
                opacity: root.showDnsSettings ? 1 : 0

                Behavior on Layout.topMargin {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on implicitHeight {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                ColumnLayout {
                    id: dnsColumn

                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: root.ipMethod === "manual" ? Tokens.spacing.large : 0

                    Behavior on spacing {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: root.ipMethod === "manual" ? manualDnsColumn.implicitHeight : 0
                        opacity: root.ipMethod === "manual" ? 1 : 0

                        Behavior on implicitHeight {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }

                        Behavior on opacity {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }

                        ColumnLayout {
                            id: manualDnsColumn

                            anchors.left: parent.left
                            anchors.right: parent.right
                            spacing: Tokens.spacing.large

                            StyledTextField {
                                id: addressField

                                Layout.fillWidth: true
                                // TRANSLATORS: CIDR is a networking term, leave it untranslated
                                placeholderText: Tr.tr("Address (CIDR)")
                                leadingIcon: "router"
                                supportingText: Tr.tr("IP and prefix, e.g. 192.168.1.50/24")
                                errorText: Tr.tr("Enter a valid address in CIDR notation")
                                inputMethodHints: Qt.ImhNoPredictiveText
                                validate: /^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\/(?:3[0-2]|[12]?\d)$/
                            }

                            StyledTextField {
                                id: gatewayField

                                Layout.fillWidth: true
                                placeholderText: Tr.tr("Gateway")
                                leadingIcon: "exit_to_app"
                                errorText: Tr.tr("Enter a valid gateway address")
                                inputMethodHints: Qt.ImhNoPredictiveText
                                validate: /^$|^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)$/
                            }
                        }
                    }

                    StyledTextField {
                        id: dnsField

                        Layout.fillWidth: true
                        placeholderText: Tr.tr("DNS servers")
                        leadingIcon: "dns"
                        // TRANSLATORS: describes the DNS servers field above: several addresses separated by commas
                        supportingText: Tr.tr("Comma-separated")
                        errorText: Tr.tr("Enter valid DNS server addresses")
                        inputMethodHints: Qt.ImhNoPredictiveText
                        validate: /^$|^\s*(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\s*,\s*(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d))*\s*$/
                    }
                }
            }

            // Apply button — swaps to a loading spinner while applying, matching the
            // connect animation used in the Wi-Fi list. Only shown once the form
            // actually diverges from the saved config.
            Item {
                Layout.alignment: Qt.AlignRight
                implicitWidth: applyBtn.implicitWidth
                implicitHeight: root.hasChanges || root.savingIp ? applyBtn.implicitHeight : 0
                opacity: root.hasChanges || root.savingIp ? 1 : 0

                Behavior on implicitHeight {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                ButtonBase {
                    id: applyBtn

                    shapeMorph: true
                    isRound: true
                    inactiveColour: Colours.palette.m3primary
                    inactiveOnColour: Colours.palette.m3onPrimary
                    stateLayer.disabled: !root.ipLoaded || root.savingIp

                    implicitWidth: applyMetrics.width + Tokens.padding.extraLarge * 2
                    implicitHeight: applyMetrics.height + Tokens.padding.medium * 2

                    onClicked: {
                        if (root.ipLoaded && !root.savingIp)
                            root.saveIpConfig();
                    }

                    TextMetrics {
                        id: applyMetrics

                        text: Tr.tr("Apply")
                        font: applyBtn.font
                    }

                    AnimLoader {
                        id: applyContent

                        anchors.centerIn: parent
                        sourceComp: root.savingIp ? applyLoadingComp : applyTextComp
                        outAnimType: Anim.SlowEffects
                        inAnimType: Anim.SlowEffects
                    }

                    Component {
                        id: applyLoadingComp

                        LoadingIndicator {
                            implicitSize: Math.round(Tokens.font.body.medium.pointSize * 1.4)
                            color: applyBtn.onColour
                        }
                    }

                    Component {
                        id: applyTextComp

                        StyledText {
                            text: applyMetrics.text
                            font: applyBtn.font
                            color: applyBtn.onColour
                        }
                    }
                }
            }
        }
        ConfirmRow {
            objectName: "forgetNetwork"
            visible: Nmcli.hasSavedProfile(root.ssid)
            text: Tr.tr("Forget")
            icon: "delete"
            disabled: root.pending || root.savingIp
            confirmText: Tr.tr("Forget %1").arg(root.ssid)
            subtext: Tr.tr("Remove the saved connection and its credentials.")
            onConfirmed: {
                root.pending = true;
                Nmcli.forgetNetwork(root.ssid, result => {
                    if (!root) return;
                    root.finish(result);
                    if (result.success && root.visible) root.nState.closeSubPage();
                });
            }
        }
    }
}
