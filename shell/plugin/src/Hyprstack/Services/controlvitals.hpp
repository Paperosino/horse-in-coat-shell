#pragma once
#include "service.hpp"
#include <QFutureWatcher>
#include <QTimer>
#include <QVariantMap>
#include <qqmlintegration.h>
#include <deque>

namespace hyprstack::services {
class ControlVitals final : public Service {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap values READ values NOTIFY sampled)
public:
    explicit ControlVitals(QObject* parent = nullptr);
    QVariantMap values() const { return m_values; }
signals:
    void sampled();
private:
    struct Reading {
        quint64 total = 0, idle = 0;
        QVariantMap slow;
        bool refresh = false;
        int generation = 0;
    };
    void start() override;
    void stop() override;
    void poll();
    static Reading read(int generation, bool refresh);
    QTimer m_timer;
    QFutureWatcher<Reading> m_job;
    QVariantMap m_values;
    std::deque<Reading> m_recent;
    int m_generation = 0, m_ticks = 0;
    bool m_pending = false;
};
}
