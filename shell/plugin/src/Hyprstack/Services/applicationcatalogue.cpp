#include "applicationcatalogue.hpp"
#include "util/applicationenv.hpp"
#include "util/applicationlaunch.hpp"
#include <QDirIterator>
#include <QFileInfo>
#include <QDateTime>
#include <QFile>
#include <QIcon>
#include <QGuiApplication>
#include <QCryptographicHash>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#pragma push_macro("signals")
#undef signals
#include <gio/gdesktopappinfo.h>
#pragma pop_macro("signals")

namespace hyprstack::services {
namespace {
QString take(gchar *s) {
  const auto result = QString::fromUtf8(s);
  g_free(s);
  return result;
}
QStringList strings(const gchar *const *values) {
  QStringList result;
  if (values)
    for (; *values; ++values)
      result.append(QString::fromUtf8(*values));
  return result;
}
QStringList dataRoots() {
  auto result = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
  const auto userExport = QDir::homePath() + "/.local/share/flatpak/exports/share";
  if (!result.contains(userExport)) result.append(userExport);
  const auto xdgUserExport = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/flatpak/exports/share";
  if (!result.contains(xdgUserExport)) result.append(xdgUserExport);
  // Honor deliberately isolated XDG_DATA_DIRS used by tests and sandboxes.
  if ((result.contains(QStringLiteral("/usr/share")) || qEnvironmentVariableIsEmpty("XDG_DATA_DIRS")) &&
      !result.contains(QStringLiteral("/var/lib/flatpak/exports/share")))
    result.append(QStringLiteral("/var/lib/flatpak/exports/share"));
  return result;
}
QStringList roots() {
  auto result = dataRoots();
  // Flatpak's export directories may be absent from the user manager's
  // environment when Flatpak was installed after login.
  for (auto &path : result)
    path += "/applications";
  return result;
}
} // namespace
DesktopApplicationAction::DesktopApplicationAction(QString path, QString id,
                                                   QString name,
                                                   QObject *parent)
    : QObject(parent), m_path(std::move(path)), m_id(std::move(id)),
      m_name(std::move(name)) {}
QStringList DesktopApplicationAction::launchCommand() const {
  const auto helper = QStandardPaths::findExecutable("hics-launch");
  if (helper.isEmpty()) return {};
  return {helper, "--desktop-action", m_path, m_id};
}
void DesktopApplicationAction::execute() {
  auto command = launchCommand();
  auto *entry = qobject_cast<DesktopApplication *>(parent());
  if (command.isEmpty()) {
    if (entry) emit entry->launchFailed(QStringLiteral("hics-launch not found"));
    return;
  }
  QProcess launch;
  launch.setProcessEnvironment(hics::util::applicationEnvironment());
  launch.setProgram(command.takeFirst());
  launch.setArguments(command);
  hics::util::isolateApplication(launch);
  if (!launch.startDetached() && entry) emit entry->launchFailed(launch.errorString());
}
QStringList DesktopApplication::launchCommand() const {
  // GIO handles DBusActivatable, quoting, field codes and the current desktop
  // file for both ordinary launches and compositor-routed overview requests.
  return {"gio", "launch", m_path};
}
void DesktopApplication::execute() {
  auto *process = new QProcess(this);
  process->setUnixProcessParameters(QProcess::UnixProcessFlag::CreateNewSession);
  auto environment = hics::util::applicationEnvironment();
  if (auto *info = g_desktop_app_info_new_from_filename(m_path.toUtf8().constData())) {
    environment = hics::util::applicationEnvironmentForExecutable(QString::fromUtf8(g_app_info_get_executable(G_APP_INFO(info))), environment);
    g_object_unref(info);
  }
  process->setProcessEnvironment(environment);
  auto command = launchCommand();
  process->setProgram(command.takeFirst());
  process->setArguments(command);
  // gio exits before the application finishes starting. Pipes owned by this
  // QProcess disappear on deleteLater(), giving the application SIGPIPE on
  // its next log write. A regular file remains valid in the spawned process.
  const auto logDirectory = QStandardPaths::writableLocation(
      QStandardPaths::GenericStateLocation) + "/hics/applications";
  QDir().mkpath(logDirectory);
  QFile::setPermissions(logDirectory, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
  const auto logPath = logDirectory + "/" + id() + ".log";
  if (QFileInfo(logPath).size() > 1024 * 1024) {
    QFile::remove(logPath + ".old");
    QFile::rename(logPath, logPath + ".old");
  }
  QFile log(logPath);
  // An unwritable state directory must not prevent a working app from opening.
  const bool logging = log.open(QIODevice::WriteOnly | QIODevice::Append);
  if (logging) log.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
  const auto logOffset = logging ? log.size() : -1;
  log.close();
  process->setProcessChannelMode(QProcess::MergedChannels);
  process->setStandardOutputFile(logging ? logPath : QProcess::nullDevice(), QIODevice::Append);
  connect(process, &QProcess::errorOccurred, this, [this, process] {
    emit launchFailed(process->errorString());
    process->deleteLater();
  });
  connect(process, &QProcess::finished, this, [this, process, logPath, logOffset](int code) {
    if (code) {
      QFile output(logPath);
      QString detail;
      if (logOffset >= 0 && output.open(QIODevice::ReadOnly)) {
        output.seek(logOffset);
        detail = QString::fromUtf8(output.read(16384)).trimmed();
      }
      emit launchFailed(detail.isEmpty() ? tr("Application launcher exited with code %1").arg(code) : detail);
    }
    process->deleteLater();
  });
  process->setProperty("hics.application.log", logPath);
  hics::util::isolateApplication(*process);
  process->start();
}
QString DesktopApplication::animationIcon() {
  const auto theme = QIcon::themeName();
  if (!m_animationIcon.isEmpty() && theme == m_iconTheme) return m_animationIcon;
  m_iconTheme = theme;
  const auto image = QFileInfo(icon()).isAbsolute() ? QIcon(icon()) : QIcon::fromTheme(icon());
  if (image.isNull()) return {};
  const auto directory = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/hics/task-icons";
  if (!QDir().mkpath(directory)) return {};
  const auto key = QCryptographicHash::hash((icon() + "\n" + theme).toUtf8(), QCryptographicHash::Sha256).toHex();
  const auto path = directory + "/" + QString::fromLatin1(key) + ".png";
  if (!image.pixmap(96,96).save(path)) return {};
  m_animationIcon = path;
  return path;
}
bool DesktopApplication::update(const QVariantMap &data, const QString &path, bool fileChanged) {
  if (m_data == data && m_path == path && !fileChanged)
    return false;
  m_data = data;
  m_path = path;
  m_animationIcon.clear();
  for (auto *action : m_actions)
    action->deleteLater();
  m_actions.clear();
  if (auto *app =
          g_desktop_app_info_new_from_filename(path.toUtf8().constData())) {
    const auto actions = g_desktop_app_info_list_actions(app);
    if (actions)
      for (auto action = actions; *action; ++action) {
        const auto title =
            take(g_desktop_app_info_get_action_name(app, *action));
        m_actions.append(new DesktopApplicationAction(
            path, QString::fromUtf8(*action), title, this));
      }
    g_object_unref(app);
  }
  // The catalogue publishes changes once all aliases point to the new entries.
  return true;
}
ApplicationCatalogue::ApplicationCatalogue(QObject *parent) : QObject(parent) {
  m_debounce.setSingleShot(true);
  m_debounce.setInterval(250);
  connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this,
          [this] { m_debounce.start(); });
  connect(&m_watcher, &QFileSystemWatcher::fileChanged, this,
          [this](const QString &path) { m_dirtyFiles.insert(path); m_debounce.start(); });
  const auto iconsDirty = [this] { m_iconsDirty = true; m_debounce.start(); };
  connect(&m_iconWatcher, &QFileSystemWatcher::directoryChanged, this, iconsDirty);
  connect(&m_iconWatcher, &QFileSystemWatcher::fileChanged, this, iconsDirty);
  connect(&m_debounce, &QTimer::timeout, this, [this] {
    const bool iconsChanged = m_iconsDirty;
    m_iconsDirty = false;
    if (iconsChanged) invalidateIcons();
    scan(false);
    if (iconsChanged) watchIcons();
  });
  // Reconcile new XDG roots, nested directories and atomically replaced files.
  m_reconcile.setInterval(15000);
  connect(&m_reconcile, &QTimer::timeout, this, [this] { scan(false); });
  m_reconcile.start();
  refresh();
}
QObject *ApplicationCatalogue::byId(QString id) const {
  // An ID can itself end in .desktop (org.telegram.desktop.desktop).
  // Try the complete ID before treating the input as a desktop file name.
  if (auto *entry = m_entries.value(id, nullptr)) return entry;
  if (!id.endsWith(".desktop")) return nullptr;
  id.chop(8);
  return m_entries.value(id, nullptr);
}
QObject *ApplicationCatalogue::heuristicLookup(QString name) const {
  if (name.isEmpty()) return nullptr;
  // .desktop IDs are case-sensitive. A previous fuzzy lookup must not
  // shadow an exact match, even for applications differing only in case.
  if (auto *exact = byId(name)) return exact;
  name = name.toCaseFolded();
  if (auto *alias = m_aliases.value(name, nullptr)) return alias;
  if (!name.endsWith(".desktop")) return nullptr;
  name.chop(8);
  return m_aliases.value(name, nullptr);
}
void ApplicationCatalogue::refresh(bool force) { scan(force); }
void ApplicationCatalogue::invalidateIcons() {
  if (!qobject_cast<QGuiApplication *>(QCoreApplication::instance())) return;
  // Qt caches misses and the theme directory index. Resetting the same search
  // paths invalidates both without changing the user's selected icon theme.
  QIcon::setThemeSearchPaths(QIcon::themeSearchPaths());
  for (auto *entry : m_entries) entry->invalidateIcon();
  ++m_iconRevision;
  emit iconsChanged();
}

void ApplicationCatalogue::watchIcons() {
  if (!qobject_cast<QGuiApplication *>(QCoreApplication::instance())) return;
  m_watchedIconTheme = QIcon::themeName();
  auto locations = dataRoots();
  locations.prepend(QDir::homePath() + "/.local/share");
  auto searchPaths = QIcon::themeSearchPaths();
  bool pathsChanged = false;
  for (const auto &location : locations) {
    const auto path = location + "/icons";
    if (!searchPaths.contains(path)) { searchPaths.append(path); pathsChanged = true; }
  }
  if (pathsChanged) QIcon::setThemeSearchPaths(searchPaths);
  QSet<QString> wanted;
  for (const auto &location : locations) {
    const QDir iconRoot(location + "/icons");
    if (iconRoot.exists()) wanted.insert(iconRoot.path());
    else if (QDir(location).exists()) wanted.insert(location);
    for (const auto &theme : QSet<QString>{QStringLiteral("hicolor"), QIcon::themeName()}) {
      if (theme.isEmpty() || theme.contains('/') || theme.contains('\\')) continue;
      const auto path = iconRoot.filePath(theme);
      if (!QDir(path).exists()) continue;
      wanted.insert(path);
      QDirIterator dirs(path, QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
      while (dirs.hasNext()) wanted.insert(dirs.next());
      for (const auto &file : {QStringLiteral("index.theme"), QStringLiteral("icon-theme.cache")}) {
        const auto full = QDir(path).filePath(file);
        if (QFileInfo::exists(full)) wanted.insert(full);
      }
    }
  }
  auto current = m_iconWatcher.directories();
  current.append(m_iconWatcher.files());
  const QSet<QString> old(current.begin(), current.end());
  const auto removed = (old - wanted).values(), added = (wanted - old).values();
  if (!removed.isEmpty()) m_iconWatcher.removePaths(removed);
  if (!added.isEmpty()) m_iconWatcher.addPaths(added);
}
void ApplicationCatalogue::scan(bool force) {
  QList<DesktopApplication *> updated;
  QSet<QString> seen, watched, filesSeen;
  bool entriesChanged = false;
  for (const auto &root : roots()) {
    if (QDir(root).exists())
      watched.insert(root);
    // Watch the nearest existing parent so first-time installations are seen.
    auto parent = QFileInfo(root).dir();
    while (!parent.exists() && parent.cdUp()) {
    }
    if (parent.exists())
      watched.insert(parent.path());
    QDirIterator dirs(root, QDir::Dirs | QDir::NoDotAndDotDot,
                      QDirIterator::Subdirectories);
    while (dirs.hasNext())
      watched.insert(dirs.next());
    QDirIterator files(root, {"*.desktop"}, QDir::Files,
                       QDirIterator::Subdirectories);
    while (files.hasNext()) {
      const auto path = files.next();
      auto id = QDir(root).relativeFilePath(path);
      id.replace('/', '-');
      id.chop(8);
      if (seen.contains(id))
        continue;
      seen.insert(id);
      watched.insert(path);
      filesSeen.insert(path);
      const auto info = files.fileInfo();
      const auto stamp = QByteArray::number(info.size()) + ':' +
          QByteArray::number(info.lastModified().toMSecsSinceEpoch()) + ':' +
          QByteArray::number(info.metadataChangeTime().toMSecsSinceEpoch());
      const auto cached = m_cachedFiles.constFind(path);
      auto *existing = m_entries.value(id);
      const bool fileChanged = cached == m_cachedFiles.cend() || cached->stamp != stamp || m_dirtyFiles.contains(path);
      if (!force && !fileChanged && existing && existing->filePath() == path &&
          (cached->tryExec.isEmpty() || cached->executable == QStandardPaths::findExecutable(cached->tryExec))) {
        continue;
      }
      auto *app =
          g_desktop_app_info_new_from_filename(path.toUtf8().constData());
      if (!app) {
        if (auto *old = m_entries.take(id)) {
          entriesChanged = true;
          old->deleteLater();
        }
        continue;
      }
      if (g_desktop_app_info_get_is_hidden(app)) {
        if (auto *old = m_entries.take(id)) {
          entriesChanged = true;
          old->deleteLater();
        }
        g_object_unref(app);
        continue;
      }
      const auto tryExec = take(g_desktop_app_info_get_string(app, "TryExec"));
      m_cachedFiles.insert(path, {stamp, tryExec, tryExec.isEmpty() ? QString{} : QStandardPaths::findExecutable(tryExec)});
      auto *appInfo = G_APP_INFO(app);
      QVariantMap data{
          {"id", id},
          {"name", QString::fromUtf8(g_app_info_get_display_name(appInfo))},
          {"comment", QString::fromUtf8(g_app_info_get_description(appInfo))},
          {"genericName",
           QString::fromUtf8(g_desktop_app_info_get_generic_name(app))},
          {"startupClass",
           QString::fromUtf8(g_desktop_app_info_get_startup_wm_class(app))},
          {"execString", QString::fromUtf8(g_app_info_get_commandline(appInfo))},
          {"icon", take(g_desktop_app_info_get_string(app, "Icon"))},
          {"workingDirectory",
           take(g_desktop_app_info_get_string(app, "Path"))},
          {"runInTerminal",
           bool(g_desktop_app_info_get_boolean(app, "Terminal"))},
          {"noDisplay", !bool(g_app_info_should_show(appInfo))},
          {"categories",
           QString::fromUtf8(g_desktop_app_info_get_categories(app))
               .split(';', Qt::SkipEmptyParts)},
          {"keywords", strings(g_desktop_app_info_get_keywords(app))}};
      gint argc = 0;
      gchar **argv = nullptr;
      const auto exec = data.value("execString").toString().toUtf8();
      QStringList command;
      if (g_shell_parse_argv(exec.constData(), &argc, &argv, nullptr)) {
        for (int i = 0; i < argc; ++i) {
          auto arg = QString::fromUtf8(argv[i]);
          if (arg == "%f" || arg == "%F" || arg == "%u" || arg == "%U" ||
              arg == "%i")
            continue;
          arg.replace("%c", data.value("name").toString());
          arg.replace("%k", path);
          arg.replace("%%", "%");
          command.append(arg);
        }
        g_strfreev(argv);
      }
      data.insert("command", command);
      auto *entry = m_entries.value(id);
      if (!entry) {
        entry = new DesktopApplication(this);
        m_entries.insert(id, entry);
        connect(entry, &DesktopApplication::launchFailed, this,
                [this, entry](const QString &message) {
                  m_error = message;
                  emit launchFailed(entry->id(), message);
                  emit errorChanged();
                });
      }
      if (entry->update(data, path, fileChanged || force)) {
        entriesChanged = true;
        updated.append(entry);
      }
      g_object_unref(app);
    }
  }
  for (auto it = m_entries.begin(); it != m_entries.end();) {
    if (!seen.contains(it.key())) {
      entriesChanged = true;
      it.value()->deleteLater();
      it = m_entries.erase(it);
    } else
      ++it;
  }
  if (entriesChanged) {
    // Deterministic precedence: full ID, startup class, short ID. Within
    // each category use the first ID in catalogue order, never QHash order.
    auto ids = m_entries.keys();
    ids.sort();
    m_visible.clear();
    m_aliases.clear();
    const auto index = [this](const QString &alias, DesktopApplication *entry) {
      if (!alias.isEmpty()) m_aliases.tryEmplace(alias.toCaseFolded(), entry);
    };
    for (const auto &id : ids) {
      auto *entry = m_entries.value(id);
      if (!entry->noDisplay()) m_visible.append(entry);
      index(id, entry);
    }
    for (const auto &id : ids) {
      auto *entry = m_entries.value(id);
      index(entry->startupClass(), entry);
    }
    for (const auto &id : ids) index(id.section('.', -1), m_entries.value(id));
  }
  auto current = m_watcher.directories();
  current.append(m_watcher.files());
  const QSet<QString> old(current.begin(), current.end());
  const auto removed = (old - watched).values(),
             added = (watched - old).values();
  if (!removed.isEmpty())
    m_watcher.removePaths(removed);
  if (!added.isEmpty())
    m_watcher.addPaths(added);
  for (auto it = m_cachedFiles.begin(); it != m_cachedFiles.end();)
    if (!filesSeen.contains(it.key())) it = m_cachedFiles.erase(it);
    else ++it;
  m_dirtyFiles.clear();
  const bool themeChanged = qobject_cast<QGuiApplication *>(QCoreApplication::instance()) && m_watchedIconTheme != QIcon::themeName();
  if (themeChanged && !m_watchedIconTheme.isEmpty()) invalidateIcons();
  if (entriesChanged || force || themeChanged || m_iconWatcher.directories().isEmpty()) watchIcons();
  if (entriesChanged) {
    for (auto *entry : updated) emit entry->changed();
    emit applicationsChanged();
  }
}
} // namespace hyprstack::services
