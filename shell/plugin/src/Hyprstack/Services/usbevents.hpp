#pragma once
#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

struct udev;
struct udev_monitor;
class QSocketNotifier;

namespace hyprstack::services {
class UsbEvents : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit UsbEvents(QObject* parent = nullptr);
    ~UsbEvents() override;
    bool available() const { return notifier != nullptr; }
signals:
    void changed(bool connected);
private:
    udev* context = nullptr;
    udev_monitor* monitor = nullptr;
    QSocketNotifier* notifier = nullptr;
};
} // namespace hyprstack::services
