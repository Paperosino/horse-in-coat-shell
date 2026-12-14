pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property BluetoothDevice device: nState.selectedBtDevice
    readonly property bool connected: device?.state === BluetoothDeviceState.Connected
    readonly property bool loading: device?.state === BluetoothDeviceState.Connecting || device?.state === BluetoothDeviceState.Disconnecting

    readonly property string statusText: {
        if (!device)
            return "";
        if (connected && device.batteryAvailable)
            // TRANSLATORS: %1 = battery level, already formatted as a percentage
            return Tr.trCtx("Connected • %1", "bluetooth device state with battery").arg(Strings.percentOne(device.battery));
        if (connected)
            return Tr.trCtx("Connected", "bluetooth device state");
        return device.bonded ? Tr.trCtx("Paired", "bluetooth device state") : Tr.trCtx("Not paired", "bluetooth device state");
    }

    property bool hadDevice: false
    Component.onCompleted: hadDevice = !!device
    onDeviceChanged: {
        if (device) hadDevice = true;
        else if (hadDevice) Qt.callLater(() => {
            if (root && root.visible && !root.device) root.nState.closeSubPage();
        });
    }

    title: device?.name ?? Tr.trCtx("Device", "unnamed bluetooth device")
    isSubPage: true

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        ConnectionHero {
            objectName: "deviceConnection"
            connected: root.connected
            pending: root.loading
            symbol: "bluetooth"
            heading: !root.device ? Tr.tr("Device unavailable") : root.loading ? Tr.tr("Updating connection…") : root.statusText
            hint: !root.device ? Tr.tr("Return to Bluetooth and choose a saved device.") : [root.device?.address, !root.device?.batteryAvailable ? Tr.tr("Battery") + " · " + Tr.trCtx("Unavailable", "bluetooth device state") : ""].filter(Boolean).join("  ·  ")
            Layout.bottomMargin: battery.visible ? 0 : Tokens.spacing.small
        }
        StyledProgressBar {
            id: battery
            Layout.fillWidth: true
            visible: root.device?.batteryAvailable ?? false
            value: root.device?.battery ?? 0
            implicitHeight: Tokens.spacing.small
            Accessible.name: Tr.tr("Battery")
        }
        RowButton {
            visible: !!root.device
            text: root.connected ? Tr.trCtx("Disconnect", "button") : Tr.trCtx("Connect", "button")
            icon: root.connected ? "link_off" : "link"
            disabled: !root.device || root.loading || (!root.connected && root.device.blocked)
            onClicked: if (root.device) root.device.connected = !root.connected
        }

        SettingsCard {
            objectName: "devicePolicy"
            visible: !!root.device
            title: Tr.tr("Connection permissions")
            icon: "shield"
            enabled: !!root.device && !root.loading
            ToggleRow {
                verticalPadding: Tokens.padding.large
                first: true
                text: Tr.trCtx("Trusted", "bluetooth device state")
                subtext: Tr.tr("Allow this device to connect automatically")
                checked: root.device?.trusted ?? false
                onToggled: {
                    if (root.device)
                        root.device.trusted = checked;
                }
            }

            ToggleRow {
                verticalPadding: Tokens.padding.large
                text: Tr.trCtx("Blocked", "bluetooth device state")
                subtext: Tr.tr("Prevent this device from connecting")
                checked: root.device?.blocked ?? false
                onToggled: {
                    if (root.device)
                        root.device.blocked = checked;
                }
            }

            ToggleRow {
                verticalPadding: Tokens.padding.large
                last: true
                text: Tr.tr("Wake allowed")
                subtext: Tr.tr("Allow this device to wake the system")
                checked: root.device?.wakeAllowed ?? false
                onToggled: {
                    if (root.device)
                        root.device.wakeAllowed = checked;
                }
            }
        }
        ConfirmRow {
            visible: !!root.device
            text: Tr.trCtx("Forget", "button")
            icon: "delete"
            disabled: !root.device || root.loading
            confirmText: Tr.tr("Forget %1").arg(root.title)
            subtext: Tr.tr("You will need to pair this device again.")
            onConfirmed: {
                if (!root.device) return;
                root.hadDevice = false;
                root.device.forget();
                if (root.visible) root.nState.closeSubPage();
            }
        }
    }
}
