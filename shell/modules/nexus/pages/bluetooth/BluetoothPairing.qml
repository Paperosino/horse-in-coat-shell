pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Hyprstack.Services as HicsServices
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    property var selectedDevice: null
    readonly property bool available: adapter?.enabled ?? false

    property HicsServices.BluetoothPairing pairingController: HicsServices.BluetoothPairing { id: pairing }

    function setScan(on: bool): void {
        if (adapter?.enabled)
            adapter.discovering = on;
    }

    title: Tr.tr("Pair new device")
    isSubPage: true

    Component.onCompleted: if (available) { pairing.prepareAgent(); setScan(true); }
    Component.onDestruction: { pairing.cancel(); setScan(false); }
    onVisibleChanged: setScan(visible)

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        SettingsHero {
            objectName: "hero-BluetoothPairing"
            visible: !root.compactHeader && !pairing.busy && !pairing.error && pairing.phase !== "connected"
            heading: !root.adapter ? Tr.tr("No Bluetooth adapter available") : root.available ? Tr.tr("Ready to pair") : Tr.tr("Bluetooth disabled")
            hint: !root.available ? Tr.tr("Check that a Bluetooth adapter is connected and the Bluetooth service is running.") : Tr.tr("Put your accessory in pairing mode, then choose its name below.")
            illustration: WidgetSample {
                symbols: ["computer", "bluetooth", "headphones"]
            }
        }

        Connections {
            function onEnabledChanged(): void {
                if (root.adapter && !root.adapter.enabled) {
                    root.nState.closeSubPage();
                } else if (root.visible && root.available) {
                    pairing.prepareAgent();
                    root.setScan(true);
                }
            }

            target: root.adapter
        }

        SettingsCard {
            objectName: "bluetoothPairingStatus"
            visible: pairing.busy || pairing.phase === "connected" || pairing.error.length > 0
            Layout.fillWidth: true
            title: root.selectedDevice?.name || Tr.tr("Bluetooth pairing")
            icon: "bluetooth"
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: pairing.phase === "agent" ? Tr.tr("Starting Bluetooth authentication…")
                    : pairing.phase === "pairing" ? Tr.tr("Pairing… Confirm any request on your devices.")
                    : pairing.phase === "trusting" ? Tr.tr("Saving the paired device…")
                    : pairing.phase === "connecting" ? Tr.tr("Connecting…")
                    : pairing.phase === "cancelling" ? Tr.tr("Cancelling…")
                    : pairing.phase === "connected" ? Tr.trCtx("Connected", "bluetooth device state")
                    : pairing.errorPhase === "agent" ? Tr.tr("Could not start Bluetooth authentication. Check that Blueman is installed and running.")
                    : pairing.errorPhase === "connecting" ? Tr.tr("The device is paired, but could not connect. Make sure it is on and nearby, then try again.")
                    : Tr.tr("Could not finish pairing or connecting. Make sure the device is on and nearby, then try again.")
            }
            FeatureError { error: pairing.error }
            RowButton {
                first: true; last: true
                visible: pairing.busy || pairing.phase === "connected" || !!root.selectedDevice
                disabled: pairing.phase === "cancelling"
                text: pairing.busy ? Tr.tr("Cancel") : pairing.phase === "connected" ? Tr.tr("Done") : Tr.tr("Try again")
                icon: pairing.busy ? "close" : pairing.phase === "connected" ? "check" : "refresh"
                onClicked: {
                    if (pairing.busy) pairing.cancel();
                    else if (pairing.phase === "connected") root.nState.closeSubPage();
                    else if (root.selectedDevice) pairing.start(root.selectedDevice.dbusPath);
                }
            }
        }

        ConnectedRect {
            visible: root.available
            Layout.fillWidth: true
            implicitHeight: headerText.implicitHeight + Tokens.padding.medium * 2
            first: true

            StyledText {
                id: headerText

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.padding.large
                anchors.verticalCenterOffset: Math.round(fontInfo.pointSize * 0.2)

                text: Tr.tr("Available devices")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        ItemList {
            id: deviceList
            visible: root.available

            Layout.fillWidth: true
            showList: true
            extraHeight: scanIndicator.implicitHeight
            last: true
            placeholderIcon: "bluetooth_searching"
            placeholderText: root.adapter?.discovering ? Tr.tr("Searching for devices…") : Tr.tr("No results")
            list.anchors.top: scanIndicator.bottom

            model: ScriptModel {
                values: Bluetooth.devices.values.filter(d => !d.bonded || d === root.selectedDevice).sort((a, b) => (b.pairing - a.pairing) || a.name.localeCompare(b.name))
            }

            delegate: Item {
                id: newDevice

                required property BluetoothDevice modelData
                required property int index
                property real textOpacity: pairing.busy && root.selectedDevice === modelData ? 0.5 : 1

                anchors.left: deviceList.list.contentItem.left
                anchors.right: deviceList.list.contentItem.right
                implicitHeight: newLayout.implicitHeight + newLayout.anchors.margins * 2

                Behavior on textOpacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                StateLayer {
                    id: pressArea1
                    radius: Tokens.rounding.extraSmall
                    bottomLeftRadius: newDevice.index === deviceList?.list.count - 1 ? Tokens.rounding.extraLarge : radius
                    bottomRightRadius: newDevice.index === deviceList?.list.count - 1 ? Tokens.rounding.extraLarge : radius
                    disabled: pairing.busy

                    onClicked: {
                        root.selectedDevice = newDevice.modelData;
                        if (root.selectedDevice) pairing.start(root.selectedDevice.dbusPath);
                    }
                }

                RowLayout {
                    id: newLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        text: Icons.getBluetoothIcon(newDevice.modelData?.icon ?? "")
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                        opacity: newDevice.textOpacity
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        opacity: newDevice.textOpacity

                        StyledText {
                            Layout.fillWidth: true
                            text: newDevice.modelData?.name || Tr.tr("Unknown device")
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: pairing.busy && root.selectedDevice === newDevice.modelData ? Tr.tr("Working…") : (newDevice.modelData?.address ?? "")
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                            animate: true
                        }
                    }

                    Loader {
                        asynchronous: true
                        active: opacity > 0
                        opacity: pairing.busy && root.selectedDevice === newDevice.modelData ? 1 : 0

                        sourceComponent: LoadingIndicator {
                            implicitSize: Math.round(Tokens.font.icon.medium.pointSize * 1.3)
                        }

                        Behavior on opacity {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }
                    }
                }
            }

            StyledProgressBar {
                id: scanIndicator

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 1 * Tokens.scale
                implicitHeight: Tokens.rounding.extraSmall
                visible: root.adapter?.discovering ?? false
                indeterminate: visible

                Behavior on implicitHeight {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }
}
