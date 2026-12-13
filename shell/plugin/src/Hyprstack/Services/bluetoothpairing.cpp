#include "bluetoothpairing.hpp"
#include <QDBusConnection>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QRegularExpression>

namespace hyprstack::services {
namespace {
using namespace Qt::StringLiterals;
const QString Bluez = u"org.bluez"_s;
const QString Device = u"org.bluez.Device1"_s;
QDBusMessage call(const QString &path, const QString &method) {
  return QDBusMessage::createMethodCall(Bluez, path, Device, method);
}
} // namespace
BluetoothPairing::BluetoothPairing(QObject *parent) : QObject(parent) {}
BluetoothPairing::~BluetoothPairing() {
  if (m_busy && (m_phase == u"pairing"_s || m_phase == u"connecting"_s))
    QDBusConnection::systemBus().asyncCall(
        call(m_devicePath,
             m_phase == u"pairing"_s ? u"CancelPairing"_s : u"Disconnect"_s),
        5000);
}
void BluetoothPairing::setPhase(const QString &phase) {
  m_phase = phase;
  emit changed();
}
void BluetoothPairing::prepareAgent() {
  if (!m_agentReady && !m_agentPending)
    startAgent();
}
void BluetoothPairing::start(const QString &path) {
  static const QRegularExpression valid(
      u"^/org/bluez/hci[0-9]+/dev_[0-9A-Fa-f]{2}(_[0-9A-Fa-f]{2}){5}$"_s);
  if (m_busy)
    return;
  if (!valid.match(path).hasMatch()) {
    m_errorPhase = u"pairing"_s;
    m_error = u"Invalid Bluetooth device path"_s;
    m_phase = u"error"_s;
    emit changed();
    return;
  }
  m_devicePath = path;
  m_error.clear();
  m_errorPhase.clear();
  m_busy = true;
  ++m_generation;
  setPhase(u"agent"_s);
  // Re-activate even after a previous success: the applet may have exited
  // or BlueZ may have restarted since the last attempt.
  if (!m_agentPending)
    startAgent();
}
void BluetoothPairing::startAgent() {
  m_agentPending = true;
  auto message = QDBusMessage::createMethodCall(
      u"org.freedesktop.DBus"_s, u"/org/freedesktop/DBus"_s,
      u"org.freedesktop.DBus"_s, u"StartServiceByName"_s);
  message << u"org.blueman.Applet"_s << quint32(0);
  auto *watcher = new QDBusPendingCallWatcher(
      QDBusConnection::sessionBus().asyncCall(message, 15000), this);
  connect(
      watcher, &QDBusPendingCallWatcher::finished, this,
      [this](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<quint32> reply = *w;
        w->deleteLater();
        m_agentPending = false;
        if (reply.isError()) {
          m_agentReady = false;
          if (m_busy)
            fail(m_generation, reply.error().name(), reply.error().message());
          else {
            m_errorPhase = u"agent"_s;
            m_error = reply.error().name() + u": "_s + reply.error().message();
            emit changed();
          }
          return;
        }
        m_agentReady = true;
        if (!m_busy && !m_error.isEmpty()) {
          m_error.clear();
          m_errorPhase.clear();
          emit changed();
        }
        if (m_busy && m_phase == u"agent"_s)
          pair(m_generation);
      });
}
void BluetoothPairing::pair(quint64 generation) {
  if (!current(generation))
    return;
  setPhase(u"pairing"_s);
  auto *watcher =
      new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(
                                      call(m_devicePath, u"Pair"_s), 60000),
                                  this);
  connect(watcher, &QDBusPendingCallWatcher::finished, this,
          [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<> reply = *w;
            w->deleteLater();
            if (!current(generation))
              return;
            if (reply.isError() &&
                reply.error().name() != u"org.bluez.Error.AlreadyExists"_s) {
              fail(generation, reply.error().name(), reply.error().message());
              return;
            }
            trust(generation);
          });
}
void BluetoothPairing::trust(quint64 generation) {
  if (!current(generation))
    return;
  setPhase(u"trusting"_s);
  auto message = QDBusMessage::createMethodCall(
      Bluez, m_devicePath, u"org.freedesktop.DBus.Properties"_s, u"Set"_s);
  message << u"org.bluez.Device1"_s << u"Trusted"_s
          << QVariant::fromValue(QDBusVariant(true));
  auto *watcher = new QDBusPendingCallWatcher(
      QDBusConnection::systemBus().asyncCall(message, 15000), this);
  connect(watcher, &QDBusPendingCallWatcher::finished, this,
          [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<> reply = *w;
            w->deleteLater();
            if (!current(generation))
              return;
            if (reply.isError()) {
              fail(generation, reply.error().name(), reply.error().message());
              return;
            }
            connectDevice(generation);
          });
}
void BluetoothPairing::connectDevice(quint64 generation) {
  if (!current(generation))
    return;
  setPhase(u"connecting"_s);
  auto *watcher =
      new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(
                                      call(m_devicePath, u"Connect"_s), 45000),
                                  this);
  connect(watcher, &QDBusPendingCallWatcher::finished, this,
          [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<> reply = *w;
            w->deleteLater();
            if (!current(generation))
              return;
            if (reply.isError() &&
                reply.error().name() != u"org.bluez.Error.AlreadyConnected"_s) {
              fail(generation, reply.error().name(), reply.error().message());
              return;
            }
            m_busy = false;
            setPhase(u"connected"_s);
          });
}
void BluetoothPairing::fail(quint64 generation, const QString &name,
                            const QString &message) {
  if (!current(generation))
    return;
  m_errorPhase = m_phase;
  m_error = name + u": "_s + message;
  m_busy = false;
  setPhase(u"error"_s);
}
void BluetoothPairing::cancel() {
  if (!m_busy || m_phase == u"cancelling"_s)
    return;
  const auto phase = m_phase;
  const auto path = m_devicePath;
  const auto generation = ++m_generation;
  if (phase != u"pairing"_s && phase != u"connecting"_s) {
    m_busy = false;
    setPhase(u"cancelled"_s);
    return;
  }
  setPhase(u"cancelling"_s);
  auto *watcher = new QDBusPendingCallWatcher(
      QDBusConnection::systemBus().asyncCall(call(path, phase == u"pairing"_s
                                                            ? u"CancelPairing"_s
                                                            : u"Disconnect"_s),
                                             5000),
      this);
  connect(watcher, &QDBusPendingCallWatcher::finished, this,
          [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<> reply = *w;
            w->deleteLater();
            if (!current(generation))
              return;
            if (reply.isError() &&
                reply.error().name() != u"org.bluez.Error.DoesNotExist"_s &&
                reply.error().name() != u"org.bluez.Error.NotConnected"_s) {
              fail(generation, reply.error().name(), reply.error().message());
              return;
            }
            m_busy = false;
            setPhase(u"cancelled"_s);
          });
}
} // namespace hyprstack::services
