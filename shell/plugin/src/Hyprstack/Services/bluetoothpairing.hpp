#pragma once

#include <QObject>
#include <QString>
#include <QtQmlIntegration/qqmlintegration.h>

namespace hyprstack::services {
class BluetoothPairing : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(bool busy READ busy NOTIFY changed)
  Q_PROPERTY(QString phase READ phase NOTIFY changed)
  Q_PROPERTY(QString error READ error NOTIFY changed)
  Q_PROPERTY(QString errorPhase READ errorPhase NOTIFY changed)
  Q_PROPERTY(QString devicePath READ devicePath NOTIFY changed)
public:
  explicit BluetoothPairing(QObject *parent = nullptr);
  ~BluetoothPairing() override;
  bool busy() const { return m_busy; }
  QString phase() const { return m_phase; }
  QString error() const { return m_error; }
  QString errorPhase() const { return m_errorPhase; }
  QString devicePath() const { return m_devicePath; }
  Q_INVOKABLE void prepareAgent();
  Q_INVOKABLE void start(const QString &path);
  Q_INVOKABLE void cancel();
signals:
  void changed();

private:
  void startAgent();
  void pair(quint64 generation);
  void trust(quint64 generation);
  void connectDevice(quint64 generation);
  void fail(quint64 generation, const QString &name, const QString &message);
  void setPhase(const QString &phase);
  bool current(quint64 generation) const {
    return m_busy && generation == m_generation;
  }
  QString m_devicePath, m_phase, m_error, m_errorPhase;
  bool m_busy = false, m_agentReady = false, m_agentPending = false;
  quint64 m_generation = 0;
};
} // namespace hyprstack::services
