#include "startupperformance.hpp"
#include <QGuiApplication>
#include <QQuickWindow>
#include <QEvent>
#include <QDebug>
#include <QPointer>
#include <QTimer>
#include <atomic>
#include <memory>
namespace hyprstack::services {
StartupPerformance::StartupPerformance(QObject *parent):QObject(parent) {
    m_start.start();
    qGuiApp->installEventFilter(this);
    for(auto *window:QGuiApplication::allWindows())if(auto *quick=qobject_cast<QQuickWindow*>(window))watch(quick);
}
StartupPerformance::~StartupPerformance(){if(qGuiApp)qGuiApp->removeEventFilter(this);}
bool StartupPerformance::eventFilter(QObject *object,QEvent *event) {
    if(!m_firstFrame&&(event->type()==QEvent::Show||event->type()==QEvent::Expose))
        if(auto *window=qobject_cast<QQuickWindow*>(object))watch(window);
    return false;
}
void StartupPerformance::watch(QQuickWindow *window) {
    if(m_windows.contains(window))return;
    m_windows.insert(window);
    connect(window,&QObject::destroyed,this,[this,window]{m_windows.remove(window);});
    const QPointer<QQuickWindow> guarded=window;
    connect(window,&QQuickWindow::frameSwapped,this,[this,guarded] {
        auto *observedWindow=guarded.data();
        if(!observedWindow)return;
        if(m_firstFrame||!observedWindow->isVisible()||observedWindow->width()<=0||observedWindow->height()<=0)return;
        m_firstFrameMs=m_start.elapsed();
        m_firstFrame=true;
        qGuiApp->removeEventFilter(this);
        qInfo("hics startup: first visible frame submitted");
        for(auto *observed:m_windows)QObject::disconnect(observed,nullptr,this,nullptr);
        m_windows.clear();
        emit firstFrameChanged();
    },Qt::QueuedConnection);
}

// Subscribe only while the user explicitly measures submitted frames. Never
// schedule a repaint. A timed-out or interrupted CLI cannot leave a probe on.
namespace {
class FrameSample final : public QObject {
public:
    explicit FrameSample(QObject *parent): QObject(parent) {
        elapsed.start();
        qGuiApp->installEventFilter(this);
        for (auto *window : QGuiApplication::allWindows()) attach(window);
        QTimer::singleShot(310000, this, &QObject::deleteLater);
    }
    bool eventFilter(QObject *object, QEvent *event) override {
        if (event->type()==QEvent::Show || event->type()==QEvent::Expose)
            attach(object);
        return false;
    }
    void attach(QObject *object) {
        auto *window=qobject_cast<QQuickWindow*>(object);
        if (!window || windows.contains(window)) return;
        windows.insert(window);
        connect(window,&QObject::destroyed,this,[this,window]{windows.remove(window);});
        connect(window,&QQuickWindow::frameSwapped,this,[counter=frames] {
            counter->fetch_add(1,std::memory_order_relaxed);
        },Qt::DirectConnection);
    }
    QSet<QQuickWindow*> windows;
    QElapsedTimer elapsed;
    std::shared_ptr<std::atomic<quint64>> frames=std::make_shared<std::atomic<quint64>>(0);
};
}

QVariantMap StartupPerformance::metrics(const QString &action) {
    QVariantMap result;
    if (action==QStringLiteral("start")) {
        if (!m_firstFrame || m_sample) return {{QStringLiteral("error"),QStringLiteral("Shell not ready or another measurement active")}};
        m_sample=new FrameSample(this);
    } else if (action==QStringLiteral("finish")) {
        if (!m_sample) return {{QStringLiteral("error"),QStringLiteral("No active measurement")}};
        auto *sample=static_cast<FrameSample*>(m_sample.data());
        result[QStringLiteral("frameIntervalMs")]=sample->elapsed.elapsed();
        result[QStringLiteral("submittedFrames")]=sample->frames->load(std::memory_order_relaxed);
        delete sample;
    } else if (action!=QStringLiteral("snapshot")) return {{QStringLiteral("error"),QStringLiteral("Unknown measurement")}};
    int total=0, visible=0, exposed=0;
    for (auto *window:QGuiApplication::allWindows()) {
        if (!qobject_cast<QQuickWindow*>(window)) continue;
        ++total;
        visible+=window->isVisible();
        exposed+=window->isExposed();
    }
    result[QStringLiteral("quickWindows")]=QVariantMap{{QStringLiteral("total"),total},{QStringLiteral("visible"),visible},{QStringLiteral("exposed"),exposed}};
    result[QStringLiteral("shellObserverToFirstFrameMs")]=m_firstFrameMs;
    return result;
}
}
