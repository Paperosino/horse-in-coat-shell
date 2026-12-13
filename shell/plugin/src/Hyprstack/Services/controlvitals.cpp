#include "controlvitals.hpp"
#include "sensorslib.hpp"
#include <QFile>
#include <QtConcurrentRun>
#include <sys/statvfs.h>
#include <cmath>

namespace hyprstack::services {
using namespace Qt::StringLiterals;

ControlVitals::ControlVitals(QObject* parent) : Service(parent) {
    m_timer.setInterval(250);
    connect(&m_timer, &QTimer::timeout, this, &ControlVitals::poll);
    connect(&m_job, &QFutureWatcher<Reading>::finished, this, [this] {
        m_pending = false;
        const auto sample = m_job.result();
        if (!m_timer.isActive() || sample.generation != m_generation) return;
        if (sample.refresh) m_values = sample.slow;
        m_values.remove(u"cpu"_s);
        if (!sample.total) {
            m_recent.clear();
        } else {
            if (!m_recent.empty()) {
                const auto& base = m_recent.front();
                if (sample.total > base.total && sample.idle >= base.idle) {
                    const auto elapsed = sample.total - base.total;
                    const auto idle = sample.idle - base.idle;
                    if (idle <= elapsed) m_values.insert(u"cpu"_s, 1.0 - double(idle) / double(elapsed));
                }
            }
            m_recent.push_back(sample);
            if (m_recent.size() > 4) m_recent.pop_front();
        }
        emit sampled();
    });
}

void ControlVitals::start() {
    m_ticks = 0;
    m_timer.start();
    poll();
}

void ControlVitals::stop() {
    m_timer.stop();
    ++m_generation;
    m_recent.clear();
    m_values.clear();
    emit sampled();
}

void ControlVitals::poll() {
    if (m_pending) return;
    m_pending = true;
    m_job.setFuture(QtConcurrent::run(&ControlVitals::read, m_generation, m_ticks++ % 4 == 0));
}

ControlVitals::Reading ControlVitals::read(int generation, bool refresh) {
    Reading result;
    result.generation = generation;
    result.refresh = refresh;
    QFile stat(u"/proc/stat"_s);
    if (stat.open(QIODevice::ReadOnly)) {
        const auto fields = stat.readLine(1024).simplified().split(' ');
        if (fields.size() >= 9 && fields.first() == "cpu") {
            // Guest time is already accounted for by user and nice.
            for (int i = 1; i <= 8; ++i) result.total += fields.at(i).toULongLong();
            result.idle = fields.at(4).toULongLong() + fields.at(5).toULongLong();
        }
    }
    if (!refresh) return result;
    QFile mem(u"/proc/meminfo"_s);
    if (mem.open(QIODevice::ReadOnly)) {
        qint64 total = -1, available = -1;
        for (const auto& line : mem.read(16384).split('\n')) {
            if (line.startsWith("MemTotal:")) total = line.simplified().split(' ').value(1).toLongLong();
            if (line.startsWith("MemAvailable:")) available = line.simplified().split(' ').value(1).toLongLong();
        }
        if (total > 0 && available >= 0 && available <= total)
            result.slow.insert(u"memory"_s, 1.0 - double(available) / double(total));
    }
    struct statvfs fs {};
    if (::statvfs("/", &fs) == 0 && fs.f_blocks && fs.f_bfree <= fs.f_blocks)
        result.slow.insert(u"disk"_s, 1.0 - double(fs.f_bfree) / double(fs.f_blocks));
    if (const auto temperature = sensorslib::cpuPackageTemp(); temperature && std::isfinite(*temperature))
        result.slow.insert(u"temperature"_s, *temperature);
    return result;
}
}
