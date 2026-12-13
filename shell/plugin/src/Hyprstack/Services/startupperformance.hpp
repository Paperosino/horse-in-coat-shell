#pragma once
#include <QObject>
#include <QPointer>
#include <QElapsedTimer>
#include <QVariantMap>
#include <QQmlEngine>
#include <QSet>
class QQuickWindow;
namespace hyprstack::services {
class StartupPerformance final : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool firstFrame READ firstFrame NOTIFY firstFrameChanged)
public:
    explicit StartupPerformance(QObject *parent=nullptr);
    ~StartupPerformance() override;
    bool firstFrame() const {return m_firstFrame;}
    Q_INVOKABLE QVariantMap metrics(const QString &action);
    bool eventFilter(QObject *object,QEvent *event) override;
signals:
    void firstFrameChanged();
private:
    void watch(QQuickWindow *window);
    QPointer<QObject> m_sample;
    QElapsedTimer m_start;
    qint64 m_firstFrameMs=-1;
    bool m_firstFrame=false;
    QSet<QQuickWindow*> m_windows;
};
}
