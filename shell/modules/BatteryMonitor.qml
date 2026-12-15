import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services

Scope {
    id: root

    readonly property list<var> warnLevels: [...GlobalConfig.general.battery.warnLevels.values].sort((a, b) => a.level - b.level)
    property real lowestNotified: Infinity
    property int retries: 0
    Timer {
        id: deliveryRetry
        interval: 2000
        onTriggered: if (UPower.displayDevice.ready) root.handleBatteryWarnings()
    }
    function clearRetry(): void {
        deliveryRetry.stop();
        retries = 0;
    }
    function enqueueWarning(level: var, percentage: real): bool {
        try {
            // Toaster prepends synchronously. Confirm queue admission, not display.
            const previous = Toaster.toasts[0];
            Toaster.toast(Tr.trMarked(level.title ?? Tr.tr("Battery warning")),
                Tr.trMarked(level.message ?? Tr.tr("Battery level is low")).replace("%1", String(Math.round(percentage))),
                level.icon ?? "battery_android_alert", level.critical ? Toast.Error : Toast.Warning);
            return !!Toaster.toasts[0] && Toaster.toasts[0] !== previous;
        } catch (error) {
            console.warn("Unable to enqueue battery warning", error);
            return false;
        }
    }
    Component.onCompleted: if (UPower.displayDevice.ready) handleBatteryWarnings()

    Connections {
        target: Notifs
        function onDndChanged(): void {
            if (!Notifs.dnd && UPower.displayDevice.ready) root.handleBatteryWarnings();
        }
    }

    function handleBatteryWarnings(): void {
        const p = UPower.displayDevice.percentage * 100;

        if (!UPower.onBattery) {
            hibernateTimer.stop();
            root.lowestNotified = Infinity;
            root.clearRetry();
            return;
        }

        if (!Notifs.dnd) {
            for (const level of root.warnLevels) {
                if (level.enabled !== false && p <= level.level && level.level < lowestNotified) {
                    if (enqueueWarning(level, p)) {
                        lowestNotified = level.level;
                        ShellState.batteryWarning();
                        clearRetry();
                    } else if (!deliveryRetry.running && retries < 3) {
                        deliveryRetry.interval = 2000 * (1 << retries++);
                        deliveryRetry.start();
                    }
                    break;
                }
            }
        }

        if (p > GlobalConfig.general.battery.criticalLevel)
            hibernateTimer.stop();
        if (!hibernateTimer.running && p <= GlobalConfig.general.battery.criticalLevel) {
            Toaster.toast(Tr.tr("Hibernating in 5 seconds"), Tr.tr("Hibernating to prevent data loss"), "battery_android_alert", Toast.Error);
            hibernateTimer.start();
        }
    }

    Connections {
        function onOnBatteryChanged(): void {
            if (!UPower.onBattery) {
                root.lowestNotified = Infinity;
                root.clearRetry();
                hibernateTimer.stop();
            }
            if (!UPower.displayDevice.ready) return;
            if (UPower.onBattery) {
                if (GlobalConfig.utilities.toasts.chargingChanged)
                    Toaster.toast(Tr.tr("Charger unplugged"), Tr.tr("Battery is discharging"), "power_off");
                root.handleBatteryWarnings();
            } else {
                if (GlobalConfig.utilities.toasts.chargingChanged)
                    Toaster.toast(Tr.tr("Charger plugged in"), Tr.tr("Battery is charging"), "power");
            }
        }

        target: UPower
    }

    Connections {
        function onReadyChanged(): void {
            if (!UPower.displayDevice.ready)
                return;
            root.handleBatteryWarnings();
        }

        target: UPower.displayDevice
    }

    Connections {
        function onPercentageChanged(): void {
            if (!UPower.displayDevice.ready)
                return;
            root.handleBatteryWarnings();
        }

        target: UPower.displayDevice
    }

    Timer {
        id: hibernateTimer

        interval: 5000
        onTriggered: {
            // Charger/battery signals can race with the countdown expiry.
            if (UPower.displayDevice.ready && UPower.onBattery &&
                    UPower.displayDevice.percentage * 100 <= GlobalConfig.general.battery.criticalLevel)
                SessionManager.hibernate();
        }
    }
}
