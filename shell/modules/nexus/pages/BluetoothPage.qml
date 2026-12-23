pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Bluetooth
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    pageIcon: "bluetooth"
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: adapter?.enabled ?? false

    readonly property var audioProfile: FeatureBackend {
        helper: "bluetooth_audio.py"
        property bool applied: false
        function change(action: string): void {
            call([action], null, result => {
                if (!result.error) applied = result.enabled;
            });
        }
        Component.onCompleted: change("config")
    }
    property DesktopBackend transfers:DesktopBackend{}
    property string sendAddress:""
    readonly property var savedDevices: Bluetooth.devices.values.filter(d => d.bonded)
        .sort((a, b) => Number(b.connected) - Number(a.connected) || (a.name || a.address).localeCompare(b.name || b.address))
    property FileDialog sender:FileDialog {fileMode:FileDialog.OpenFile;onAccepted:root.transfers.call("transfer.send",{address:root.sendAddress,path:Paths.toLocalFile(selectedFile)})}
    title: Tr.tr("Connected devices")

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        ConnectionHero {
            objectName: "bluetoothPath"
            readonly property var devices: Bluetooth.devices.values.filter(d => d.bonded && d.connected)
            visible: root.btEnabled && devices.length > 0 && !root.compactHeader
            connected: devices.length > 0
            symbol: "bluetooth"
            heading: devices[0]?.name || Tr.tr("Bluetooth")
            hint: Tr.tr("Connected devices") + "  ·  " + devices.length
        }
        SettingsCard {
            title: Tr.tr("Connection")
            icon: "bluetooth"

            ToggleRow {
                objectName: "bluetoothPowerToggle"
                first: true
                text: Tr.tr("Bluetooth")
                font: Tokens.font.body.medium
                horizontalPadding: Tokens.padding.largeIncreased
                checked: root.btEnabled
                disabled: !root.adapter
                subtext: !root.adapter ? Tr.tr("Check that a Bluetooth adapter is connected and the Bluetooth service is running.") : ""
                onToggled: {
                    if (root.adapter)
                        root.adapter.enabled = checked;
                }
            }
            RowButton {
                last: true
                icon: "add"
                visible: !!root.adapter
                text: Tr.tr("Pair new device")
                disabled: !root.btEnabled
                onClicked: root.nState.openSubPage(2)
            }
        }
        SearchBar {
            id: deviceQuery
            objectName: "savedDeviceQuery"
            Layout.fillWidth: true
            visible: root.btEnabled && (root.savedDevices.length > 3 || !!text)
            placeholderText: Tr.tr("Find a device")
            readonly property string query: visible ? text.trim().toLowerCase() : ""
        }
        ItemList {
            id: savedList
            visible: root.btEnabled

            showList: root.btEnabled
            placeholderIcon: root.btEnabled ? "devices_other" : "bluetooth_disabled"
            placeholderText: deviceQuery.query ? Tr.tr("No results") : !root.adapter ? Tr.tr("No Bluetooth adapter available") : root.btEnabled ? Tr.tr("No saved devices") : Tr.tr("Bluetooth disabled")

            model: ScriptModel {
                values: root.savedDevices.filter(d => !deviceQuery.query || [d.name, d.address].join(" ").toLowerCase().includes(deviceQuery.query))
            }

            delegate: StyledRect {
                id: device

                required property BluetoothDevice modelData
                readonly property bool connected: modelData && modelData.state === BluetoothDeviceState.Connected
                readonly property bool loading: modelData && (modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting)
                property real textOpacity: loading ? 0.5 : 1

                anchors.left: savedList.list.contentItem.left
                anchors.right: savedList.list.contentItem.right
                implicitHeight: deviceLayout.implicitHeight + deviceLayout.anchors.margins * 2
                radius: Tokens.rounding.extraSmall
                color: "transparent"

                Behavior on textOpacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                StateLayer {
                    id: pressArea1
                    disabled: device.loading
                    onClicked: {
                        if (!device.modelData || device.loading)
                            return;
                        device.modelData.connected = !device.connected;
                    }
                }

                RowLayout {
                    id: deviceLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    StyledRect {
                        implicitWidth: implicitHeight
                        implicitHeight: deviceIcon.implicitHeight + Tokens.padding.small * 2
                        radius: Tokens.rounding.full
                        color: device.connected ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer

                        MaterialIcon {
                            id: deviceIcon

                            anchors.centerIn: parent
                            text: Icons.getBluetoothIcon(device.modelData?.icon ?? "")
                            color: device.connected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                            fontStyle: Tokens.font.icon.medium
                            fill: device.connected ? 1 : 0
                            opacity: device.textOpacity

                            Behavior on fill {
                                Anim {}
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        opacity: device.textOpacity

                        StyledText {
                            Layout.fillWidth: true
                            text: device.modelData?.name ?? Tr.trCtx("Unknown", "unknown bluetooth device")
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                if (!device.connected)
                                    return Tr.trCtx("Saved", "bluetooth device state");
                                if (device.modelData?.batteryAvailable)
                                    // TRANSLATORS: %1 = battery level, already formatted as a percentage
                                    return Tr.trCtx("Connected • %1", "bluetooth device state with battery").arg(Strings.percentOne(device.modelData.battery));
                                return Tr.trCtx("Connected", "bluetooth device state");
                            }
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                            animate: true
                        }
                    }

                    Item {
                        Layout.fillHeight: true
                        implicitWidth: height

                        AnimLoader {
                            anchors.centerIn: parent
                            sourceComp: device.loading ? loadingComp : btnComp

                            Component {
                                id: btnComp

                                IconButton {
                                    icon: "settings"
                                    type: IconButton.Text
                                    padding: Tokens.padding.small
                                    inactiveOnColour: device.connected ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                    label.fill: 0

                                    onClicked: {
                                        root.nState.selectedBtDevice = device.modelData;
                                        root.nState.openSubPage(1); // Per device info page
                                    }
                                }
                            }

                            Component {
                                id: loadingComp

                                LoadingIndicator {
                                    implicitSize: Math.round(Tokens.font.icon.medium.pointSize * 1.3)
                                }
                            }
                        }
                    }
                }
            }
        }
        SettingsCard {
            objectName: "bluetoothTransfers"
            visible: root.btEnabled
            title: Tr.tr("Send & receive files")
            icon: "send"
            ActionGrid {
                RowButton {Layout.preferredWidth:1;Layout.fillHeight:true;first:true;text:Tr.tr("Send files over Bluetooth");icon:"bluetooth";disabled:!root.btEnabled;onClicked:DesktopConveniences.launch("bluetooth")}
                RowButton {Layout.preferredWidth:1;Layout.fillHeight:true;text:Tr.tr("Receive files over Bluetooth");subtext:Tr.tr("Opens the Bluetooth transfer assistant; approve incoming transfers in notifications");icon:"download";disabled:!root.btEnabled;onClicked:DesktopConveniences.launch("bluetooth-receive")}
            }
            SettingsForm {
                title: Tr.tr("Choose a paired recipient")
                icon: "devices"
                disabled: !root.btEnabled || !recipients.count
                description: Tr.tr("Bluetooth") + "  ·  " + recipients.count
                Repeater {
                    id: recipients
                    model: root.adapter?.devices.values.filter(device => device.paired) ?? []
                    RowButton {
                        required property var modelData
                        text: modelData.name || modelData.address
                        subtext: modelData.address
                        icon: "send"
                        disabled: root.transfers.busy || !root.btEnabled
                        onClicked: {
                            root.sendAddress = modelData.address;
                            root.sender.open();
                        }
                    }
                }
                FeatureError { error: root.transfers.error }
            }
            FeatureError { error: root.transfers.error }
            FeatureError { error: DesktopConveniences.error }
        }
        SettingsCard {
            visible: root.btEnabled
            title: Tr.tr("Visibility and pairing")
            icon: "bluetooth"
            collapsible: true
            expanded: false
            ToggleRow {

                first: true
                // TRANSLATORS: adjective: other devices can find this computer
                text: Tr.trCtx("Discoverable", "bluetooth setting")
                subtext: Tr.tr("Allow nearby devices to find this one")
                disabled: !root.btEnabled
                checked: root.adapter?.discoverable ?? false
                onToggled: {
                    if (root.adapter)
                        root.adapter.discoverable = checked;
                }

                Behavior on opacity {
                    Anim {}
                }
            }

            ToggleRow {
                last: true
                // TRANSLATORS: adjective: other devices are allowed to pair with this computer
                text: Tr.trCtx("Pairable", "bluetooth setting")
                subtext: Tr.tr("Allow nearby devices to pair with this one")
                disabled: !root.btEnabled
                checked: root.adapter?.pairable ?? false
                onToggled: {
                    if (root.adapter)
                        root.adapter.pairable = checked;
                }

                Behavior on opacity {
                    Anim {}
                }
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title:Tr.tr("Device battery reminders");icon:"battery_alert"
            ToggleRow {text:Tr.tr("Warn when Bluetooth devices need charging");checked:GlobalConfig.utilities.comfort.bluetoothBatteryAlerts;onToggled:GlobalConfig.utilities.comfort.bluetoothBatteryAlerts=checked}
            StepperRow {label:Tr.tr("Low battery threshold (%)");from:5;to:50;stepSize:5;value:GlobalConfig.utilities.comfort.bluetoothBatteryThreshold;onMoved:value=>GlobalConfig.utilities.comfort.bluetoothBatteryThreshold=value}
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Bluetooth audio")
            icon: "headphones"
            ToggleRow {
                first: true
                last: true
                enabled: !root.audioProfile.busy
                objectName: "bluetoothCodecs"
                text: Tr.tr("Prefer high quality codecs")
                subtext: "LDAC · aptX HD · aptX · SBC XQ · AAC · SBC · mSBC — " + Tr.tr("Apply on next sign-in")
                checked: root.audioProfile.applied
                onToggled: root.audioProfile.change(checked ? "enable" : "disable")
            }
            FeatureError { error: root.audioProfile.error }
        }
        SettingsCard {
            title: Tr.tr("Other ways to share")
            icon: "share"
            ActionGrid {
                RowButton {Layout.preferredWidth:1;Layout.fillHeight:true;text:Tr.tr("LocalSend");subtext:Tr.tr("Share with phones and computers on the same network");icon:"devices";onClicked:DesktopConveniences.launch("localsend")}
                RowButton {Layout.preferredWidth:1;Layout.fillHeight:true;last:true;text:Tr.tr("KDE Connect");subtext:Tr.tr("Pair a phone for file transfers and device integration");icon:"smartphone";onClicked:DesktopConveniences.launch("kdeconnect")}
            }
        }
    }
}
