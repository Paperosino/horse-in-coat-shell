pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    pageIcon: "wifi_find"
    id: root

    title: Tr.tr("All networks")
    isSubPage: true
    flickable.bottomMargin: Tokens.padding.extraExtraLarge * 2 // Extra scrolling space at the bottom

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        ToggleRow {
            visible: !Nmcli.wifiEnabled && Nmcli.hasWirelessHardware
            text: Tr.tr("Wi-Fi")
            checked: Nmcli.wifiEnabled
            onToggled: Nmcli.enableWifi(checked)
        }
        SearchBar {
            visible: Nmcli.wifiEnabled
            id: networkSearch
            objectName: "networkSearch"
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search by network name")
            readonly property string query: text.trim().toLowerCase()
        }

        Timer {
            running: root.visible && Nmcli.wifiEnabled
            repeat: true
            triggeredOnStart: true
            interval: GlobalConfig.nexus.networkRescanInterval
            onTriggered: Nmcli.rescanWifi()
        }

        ConnectedRect {
            visible: Nmcli.wifiEnabled
            Layout.fillWidth: true
            implicitHeight: headerLayout.implicitHeight + Tokens.padding.medium * 2
            first: true

            ColumnLayout {
                id: headerLayout

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.large
                anchors.verticalCenterOffset: 1

                spacing: Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.trCtx("Filters", "network filter heading")
                    font: Tokens.font.title.small
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }

                Flow {
                    id: filters
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    FilterButton {
                        id: savedFilter

                        function internalFilter(ap: Nmcli.AccessPoint): bool {
                            return Nmcli.hasSavedProfile(ap.ssid);
                        }

                        text: Tr.trCtx("Saved", "network filter")
                        topLeftRadius: pressed ? pressedRadius : implicitHeight / 2
                        bottomLeftRadius: pressed ? pressedRadius : implicitHeight / 2

                        Behavior on topLeftRadius {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }

                        Behavior on bottomLeftRadius {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }
                    }

                    FilterButton {
                        id: secureFilter

                        function internalFilter(ap: Nmcli.AccessPoint): bool {
                            return ap.security !== "none";
                        }

                        text: Tr.trCtx("Secured", "network filter")
                    }

                    FilterButton {
                        id: highFreqFilter

                        function internalFilter(ap: Nmcli.AccessPoint): bool {
                            return ap.frequency >= 4900 && ap.frequency <= 5900;
                        }

                        text: Tr.trCtx("5 GHz", "network filter")
                    }

                    FilterButton {
                        id: lowFreqFilter

                        function internalFilter(ap: Nmcli.AccessPoint): bool {
                            return ap.frequency >= 2400 && ap.frequency <= 2500;
                        }

                        text: Tr.trCtx("2.4 GHz", "network filter")
                        topRightRadius: pressed ? pressedRadius : implicitHeight / 2
                        bottomRightRadius: pressed ? pressedRadius : implicitHeight / 2

                        Behavior on topRightRadius {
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
                }
                RowButton {
                    visible: !!(savedFilter.filterState || secureFilter.filterState || highFreqFilter.filterState || lowFreqFilter.filterState)
                    text: Tr.tr("Reset network filters")
                    icon: "restart_alt"
                    onClicked: {
                        savedFilter.filterState = secureFilter.filterState = 0;
                        highFreqFilter.filterState = lowFreqFilter.filterState = 0;
                    }
                }
            }
        }

        NetworkList {
            id: networkList

            function networkFilter(ap: Nmcli.AccessPoint): bool {
                return ap.ssid.toLowerCase().includes(networkSearch.query) && savedFilter.filter(ap) && secureFilter.filter(ap) && (highFreqFilter.filterState === 1 && lowFreqFilter.filterState === 1
                    ? highFreqFilter.filter(ap) || lowFreqFilter.filter(ap)
                    : highFreqFilter.filter(ap) && lowFreqFilter.filter(ap));
            }

            nState: root.nState
            enableFilter: true
            last: true
        }
    }

    component FilterButton: IconTextButton {
        id: filter

        property int filterState // 0 = default, 1 = on, 2 = negate
        width: Math.min(implicitWidth, filters.width)

        function filter(ap: Nmcli.AccessPoint): bool {
            if (filterState === 0)
                return true;
            if (filterState === 1)
                return internalFilter(ap);
            return !internalFilter(ap);
        }

        function internalFilter(ap: Nmcli.AccessPoint): bool {
            return true;
        }

        onClicked: filterState = (filterState + 1) % 3

        defaultRadius: filterState > 0 ? implicitHeight / 2 : Tokens.rounding.small
        pressedRadius: Tokens.rounding.extraSmall
        spacing: Tokens.spacing.extraSmall

        icon: ["check_indeterminate_small", "check", "close"][filterState]
        inactiveColour: [Colours.palette.m3secondaryContainer, Colours.palette.m3secondary, Colours.palette.m3tertiary][filterState]
        inactiveOnColour: [Colours.palette.m3onSecondaryContainer, Colours.palette.m3onSecondary, Colours.palette.m3onTertiary][filterState]
    }
}
