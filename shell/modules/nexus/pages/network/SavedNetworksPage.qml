pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    pageIcon: "bookmark"
    id: root

    title: Tr.tr("Saved networks")
    isSubPage: true

    Component.onCompleted: Nmcli.loadSavedConnections(() => {})

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        SearchBar {
            id: networkSearch
            visible: Nmcli.savedConnectionSsids.length > 0 || !!text
            objectName: "networkSearch"
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search by network name")
            readonly property string query: text.trim().toLowerCase()
        }

        ToggleRow {
            id: nearby
            text: Tr.tr("Only networks in range")
            visible: Nmcli.wifiEnabled && Nmcli.savedConnectionSsids.length > 0
        }

        ItemList {
            id: savedList

            showList: true
            first: true
            last: true
            placeholderIcon: "wifi_find"
            placeholderText: networkSearch.query || (nearby.visible && nearby.checked) ? Tr.tr("No networks found") : Tr.tr("No saved networks")

            model: ScriptModel {
                values: {
                    const known = nearby.visible && nearby.checked ? new Set(Nmcli.networks.map(ap => ap.ssid)) : null;
                    return [...new Set(Nmcli.savedConnectionSsids)].filter(name => (!known || known.has(name)) && name.toLowerCase().includes(networkSearch.query))
                    .sort((a, b) => Number(b === Nmcli.active?.ssid) - Number(a === Nmcli.active?.ssid) || a.localeCompare(b));
                }
            }

            delegate: StateLayer {
                id: saved
                transform: ButtonPress { input: saved; surface: saved; down: saved.motionPressed }

                required property int index
                required property var modelData
                readonly property var ap: Nmcli.findNetwork(modelData)
                readonly property bool isActive: !!Nmcli.active && Nmcli.active.ssid === modelData

                anchors.left: savedList.list.contentItem.left
                anchors.right: savedList.list.contentItem.right
                implicitHeight: savedLayout.implicitHeight + savedLayout.anchors.margins * 2
                radius: Tokens.rounding.extraSmall
                topLeftRadius: index === 0 ? Tokens.rounding.extraLarge : radius
                topRightRadius: index === 0 ? Tokens.rounding.extraLarge : radius
                bottomLeftRadius: index === savedList?.list.count - 1 ? Tokens.rounding.extraLarge : radius
                bottomRightRadius: index === savedList?.list.count - 1 ? Tokens.rounding.extraLarge : radius
                anchors.fill: undefined

                keyboardFocusable: true
                Accessible.name: saved.modelData
                Accessible.role: Accessible.Button
                onClicked: {
                    root.nState.selectedNetworkSsid = saved.modelData;
                    root.nState.networkDetailsFromSaved = true;
                    root.nState.openSubPage(3); // Shared network detail/edit sub-page
                }

                RowLayout {
                    id: savedLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    anchors.leftMargin: Tokens.padding.extraLarge
                    anchors.rightMargin: Tokens.padding.extraLarge
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        text: saved.ap ? Icons.getNetworkIcon(saved.ap.strength, !["", "none"].includes(Nmcli.savedSecurityFor(saved.modelData))) : "signal_wifi_off"
                        color: saved.isActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: saved.modelData
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                let security;
                                if (saved.ap)
                                    security = saved.ap.security || Tr.trCtx("Open", "wifi security type");
                                else
                                    security = Nmcli.savedSecurityFor(saved.modelData) || Tr.trCtx("Unknown", "unknown wifi security");
                                if (saved.isActive)
                                    // TRANSLATORS: %1 = security type
                                    return Tr.trCtx("Connected • %1", "network connected with security").arg(security);
                                return security;
                            }
                            color: saved.isActive ? Colours.palette.m3primary : Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    MaterialIcon {
                        text: "chevron_right"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                    }
                }
            }
        }
    }
}
