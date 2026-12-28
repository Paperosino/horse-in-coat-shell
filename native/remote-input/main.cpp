#include "bridge.h"
#include <QApplication>
#include <QMenu>
#include <QMessageBox>
#include <QPushButton>
#include <QStyle>
#include <QSystemTrayIcon>
#include <QtDBus>

static const QString frontend = "org.freedesktop.portal.Desktop";
static const QString name = "org.freedesktop.impl.portal.desktop.hicsInput";
static auto bus() { return QDBusConnection::sessionBus(); }
static bool trusted(const QDBusMessage &m) {
  return !m.service().isEmpty() &&
         bus().interface()->serviceOwner(frontend).value() == m.service();
}
class Session : public QObject, protected QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Session")
  Q_PROPERTY(uint version READ version CONSTANT)
public:
  uint version() const { return 1; }
public slots:
  void Close() {
    if (trusted(message()))
      emit cancelled();
  }
signals:
  void Closed();
  void cancelled();
};
class Request : public QObject, protected QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public slots:
  void Close() {
    if (trusted(message()))
      emit cancelled();
  }
signals:
  void cancelled();
};
class Portal : public QObject, protected QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.RemoteDesktop")
  Q_PROPERTY(uint version READ version CONSTANT)
  Q_PROPERTY(uint AvailableDeviceTypes READ types CONSTANT)
  Session session;
  Request request;
  QString path, handle;
  QDBusMessage pending;
  bool selected = false, allowed = false;
  std::unique_ptr<Bridge> bridge;
  QTimer timeout, cooldown;
  QMessageBox prompt;
  QMenu menu;
  QSystemTrayIcon tray;

  QDBusServiceWatcher watcher{frontend, bus(),
                              QDBusServiceWatcher::WatchForOwnerChange};
  bool valid(const QDBusObjectPath &p) {
    return !path.isEmpty() && p.path() == path && trusted(message());
  }
  void respond(bool yes) {
    if (handle.isEmpty())
      return;
    bus().unregisterObject(handle);
    handle.clear();
    prompt.hide();
    QVariantMap results;
    if (yes)
      results.insert("devices", 3u);
    bus().send(pending.createReply(QVariantList{yes ? 0u : 1u, results}));
    pending = QDBusMessage();
  }
  void stop() {
    if (path.isEmpty())
      return;
    timeout.stop();
    respond(false);
    tray.hide();
    bridge.reset();
    emit session.Closed();
    bus().unregisterObject(path);
    path.clear();
    selected = allowed = false;
  }

public:
  uint types() const { return 3; }
  uint version() const { return 2; }
  Portal() {
    const bool ru = QLocale().language() == QLocale::Russian;
    prompt.setWindowTitle("KDE Connect");
    prompt.setWindowIcon(QIcon::fromTheme("kdeconnect"));
    prompt.setStyleSheet(
        "QMessageBox {padding: 12px;} QPushButton {border: none; padding: 10px "
        "16px; border-radius: 17px; background: palette(midlight); color: "
        "palette(button-text);} QPushButton:hover, QPushButton:focus "
        "{background: palette(highlight); color: palette(highlighted-text);}");
    prompt.setText(ru ? "Разрешить удалённое управление?"
                      : "Allow remote control?");
    prompt.setInformativeText(
        ru ? "Сопряжённые устройства KDE Connect смогут управлять мышью и "
             "клавиатурой, в том числе запускать программы. Чтобы отключить "
             "доступ, нажмите значок клавиатуры в трее. Через 5 минут "
             "бездействия доступ отключится."
           : "Paired KDE Connect devices can use the keyboard and mouse, "
             "including launching programs. Click the keyboard tray icon to "
             "stop. Access ends after 5 minutes of inactivity.");
    auto deny =
        prompt.addButton(ru ? "Отклонить" : "Deny", QMessageBox::RejectRole);
    auto accept =
        prompt.addButton(ru ? "Разрешить на сеанс" : "Allow for session",
                         QMessageBox::AcceptRole);
    prompt.setDefaultButton(deny);
    prompt.setEscapeButton(deny);
    tray.setIcon(
        QIcon::fromTheme("input-keyboard",
                         qApp->style()->standardIcon(QStyle::SP_ComputerIcon)));
    tray.setToolTip(ru ? "KDE Connect · Отключить удалённый ввод"
                       : "KDE Connect · Stop remote input");
    menu.addAction(tray.toolTip(), this, &Portal::stop);
    tray.setContextMenu(&menu);
    connect(&tray, &QSystemTrayIcon::activated, this, [this](auto reason) {
      if (reason == QSystemTrayIcon::Trigger ||
          reason == QSystemTrayIcon::MiddleClick)
        stop();
    });
    connect(&prompt, &QMessageBox::finished, this, [this, accept] {
      if (handle.isEmpty())
        return;
      if (prompt.clickedButton() != accept) {
        cooldown.start(30000);
        stop();
        return;
      }
      allowed = true;
      respond(true);
      timeout.start(15000);
    });
    timeout.setSingleShot(true);
    cooldown.setSingleShot(true);
    connect(&timeout, &QTimer::timeout, this, [this] {
      if (!handle.isEmpty())
        cooldown.start(30000);
      stop();
    });
    connect(&session, &Session::cancelled, this, &Portal::stop);
    connect(&request, &Request::cancelled, this, &Portal::stop);
    connect(&watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this] { stop(); });
    watcher.addWatchedService("org.kde.kdeconnect");
    bus().connect("", "/org/hics/Session", "org.hics.Session", "Locking", this,
                  SLOT(revoke()));
    auto system = QDBusConnection::systemBus();
    system.connect("org.freedesktop.login1", "",
                   "org.freedesktop.login1.Session", "Lock", this,
                   SLOT(revoke()));
    system.connect("org.freedesktop.login1", "",
                   "org.freedesktop.login1.Manager", "PrepareForSleep", this,
                   SLOT(revoke()));
  }
private slots:
  void revoke() { stop(); }
public slots:
  uint CreateSession(QDBusObjectPath, QDBusObjectPath p, QString, QVariantMap,
                     QVariantMap &) {
    if (!trusted(message()) || !path.isEmpty() || cooldown.isActive())
      return 2;
    // The frontend derives this component from the caller's unique bus name.
    // A desktop ID or a caller-supplied token alone is not proof of identity.
    auto parts = p.path().split('/');
    if (parts.size() < 7 ||
        !p.path().startsWith("/org/freedesktop/portal/desktop/session/"))
      return 2;
    auto client = ":" + QString(parts.at(6)).replace('_', '.');
    auto api = bus().interface();
    auto pid = api->servicePid(client).value();
    if (!pid || pid != api->servicePid("org.kde.kdeconnect").value() ||
        QFile::symLinkTarget("/proc/" + QString::number(pid) + "/exe") !=
            "/usr/bin/kdeconnectd")
      return 2;
    if (!bus().registerObject(p.path(), &session,
                              QDBusConnection::ExportAllContents))
      return 2;
    path = p.path();
    timeout.start(30000);
    return 0;
  }
  uint SelectDevices(QDBusObjectPath, QDBusObjectPath p, QString,
                     QVariantMap opts, QVariantMap &) {
    if (!valid(p) || selected || (opts.value("types").toUInt() & 3) != 3)
      return 2;
    selected = true;
    return 0;
  }
  uint Start(QDBusObjectPath h, QDBusObjectPath p, QString, QString,
             QVariantMap, QVariantMap &) {
    if (!valid(p) || !selected || allowed || !handle.isEmpty())
      return 2;
    if (!bus().registerObject(h.path(), &request,
                              QDBusConnection::ExportAllSlots))
      return 2;
    handle = h.path();
    pending = message();
    setDelayedReply(true);
    timeout.start(30000);
    prompt.open();
    return 0;
  }
  QDBusUnixFileDescriptor ConnectToEIS(QDBusObjectPath p, QString,
                                       QVariantMap) {
    if (!valid(p) || !allowed || bridge) {
      sendErrorReply(QDBusError::AccessDenied, "No approved session");
      return {};
    }
    bridge = std::make_unique<Bridge>();
    connect(bridge.get(), &Bridge::ended, this, &Portal::stop,
            Qt::QueuedConnection);
    connect(bridge.get(), &Bridge::activity, this,
            [this] { timeout.start(300000); });
    auto fd = bridge->start();
    if (!fd.isValid()) {
      sendErrorReply(QDBusError::Failed, "Wayland input unavailable");
      stop();
      return {};
    }
    timeout.start(300000);
    tray.show();
    return fd;
  }
};
int main(int argc, char **argv) {
  QApplication app(argc, argv);
  app.setQuitOnLastWindowClosed(false);
  Portal portal;
  if (!bus().registerObject("/org/freedesktop/portal/desktop", &portal,
                            QDBusConnection::ExportAllContents) ||
      !bus().registerService(name))
    return 1;
  return app.exec();
}
#include "main.moc"
