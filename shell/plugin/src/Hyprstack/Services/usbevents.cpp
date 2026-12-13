#include "usbevents.hpp"
#include <QSocketNotifier>
#include <libudev.h>
#include <string_view>

namespace hyprstack::services {
UsbEvents::UsbEvents(QObject* parent) : QObject(parent), context(udev_new()) {
    if (!context) return;
    monitor = udev_monitor_new_from_netlink(context, "udev");
    if (!monitor || udev_monitor_filter_add_match_subsystem_devtype(monitor, "usb", "usb_device") < 0 ||
        udev_monitor_enable_receiving(monitor) < 0) return;
    const int fd = udev_monitor_get_fd(monitor);
    if (fd < 0) return;
    notifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    connect(notifier, &QSocketNotifier::activated, this, [this] {
        auto* device = udev_monitor_receive_device(monitor);
        if (!device) return;
        const char* action = udev_device_get_action(device);
        const std::string_view name(action ? action : "");
        const bool added = name == "add";
        const bool removed = name == "remove";
        udev_device_unref(device);
        if (added || removed) emit changed(added);
    });
}

UsbEvents::~UsbEvents() {
    delete notifier;
    if (monitor) udev_monitor_unref(monitor);
    if (context) udev_unref(context);
}
} // namespace hyprstack::services
