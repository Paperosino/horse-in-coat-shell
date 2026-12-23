// Observe XKB map changes, never key events. Xlib and xkbcomp run outside the
// UI.
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSocketNotifier>
#include <QTimer>
#include <X11/XKBlib.h>
#include <algorithm>
#include <cstdio>
#include <unistd.h>
#include <xkbcommon/xkbcommon.h>

static void report(const char *event) {
  std::puts(event);
  std::fflush(stdout);
}

static QStringList groups(Display *d) {
  QStringList names;
  auto *kb = XkbGetKeyboard(d, XkbAllComponentsMask, XkbUseCoreKbd);
  if (!kb)
    return names;
  XkbGetControls(d, XkbAllControlsMask, kb);
  if (kb->names && kb->ctrls) {
    for (int i = 0; i < kb->ctrls->num_groups && i < XkbNumKbdGroups; ++i) {
      const auto atom = kb->names->groups[i];
      char *name = atom ? XGetAtomName(d, atom) : nullptr;
      names << QString::fromUtf8(name ? name : "");
      if (name)
        XFree(name);
    }
  }
  XkbFreeKeyboard(kb, XkbAllComponentsMask, True);
  return names;
}

static bool apply(const QJsonObject &spec, const QStringList &current) {
  const auto layout = spec["layout"].toString().toUtf8();
  const auto variant = spec["variant"].toString().toUtf8();
  const auto options = spec["options"].toString().toUtf8();
  const auto model = spec["model"].toString().toUtf8();
  const auto rules = spec["rules"].toString().toUtf8();
  const xkb_rule_names config{rules.constData(), model.constData(),
                              layout.constData(), variant.constData(),
                              options.constData()};
  auto *ctx = xkb_context_new(XKB_CONTEXT_NO_ENVIRONMENT_NAMES);
  if (!ctx)
    return false;
  auto *map =
      xkb_keymap_new_from_names(ctx, &config, XKB_KEYMAP_COMPILE_NO_FLAGS);
  xkb_context_unref(ctx);
  if (!map)
    return false;
  QStringList expected;
  for (unsigned i = 0; i < xkb_keymap_num_layouts(map); ++i)
    expected << QString::fromUtf8(xkb_keymap_layout_get_name(map, i));
  // Do not replace custom X11 maps or intentionally different single layouts.
  if (expected.size() != layout.count(',') + 1 ||
      !expected.contains(spec["active_keymap"].toString()) ||
      !std::all_of(current.begin(), current.end(), [&](const QString &name) {
        return expected.contains(name);
      })) {
    xkb_keymap_unref(map);
    return false;
  }
  xkb_keymap_unref(map);
  // Let the X11 rules compiler resolve keycodes and virtual modifiers.
  QProcess rulesCompiler;
  QStringList args{"-layout",  QString::fromUtf8(layout),
                   "-variant", QString::fromUtf8(variant),
                   "-option",  ""};
  if (!options.isEmpty())
    args << "-option" << QString::fromUtf8(options);
  if (!model.isEmpty())
    args << "-model" << QString::fromUtf8(model);
  if (!rules.isEmpty())
    args << "-rules" << QString::fromUtf8(rules);
  args << "-print";
  rulesCompiler.start("/usr/bin/setxkbmap", args);
  if (!rulesCompiler.waitForFinished(2000) ||
      rulesCompiler.exitStatus() != QProcess::NormalExit ||
      rulesCompiler.exitCode() != 0)
    return false;
  const auto text = rulesCompiler.readAllStandardOutput();
  if (text.isEmpty())
    return false;
  QProcess compiler;
  compiler.setStandardErrorFile(QProcess::nullDevice());
  compiler.start("/usr/bin/xkbcomp",
                 {"-w", "0", "-", qEnvironmentVariable("DISPLAY")});
  compiler.write(text);

  compiler.closeWriteChannel();
  if (!compiler.waitForFinished(3000)) {
    compiler.kill();
    compiler.waitForFinished(1000);
    return false;
  }
  return compiler.exitStatus() == QProcess::NormalExit &&
         compiler.exitCode() == 0;
}

static bool restore(Display *display, const QJsonObject &spec,
                    const QStringList &actual, int index, int count) {
  if (!apply(spec, actual) || groups(display).size() != count)
    return false;
  XkbLockGroup(display, XkbUseCoreKbd, static_cast<unsigned>(index));
  XSync(display, False);
  XkbStateRec state{};
  return XkbGetState(display, XkbUseCoreKbd, &state) == Success &&
         state.group == index;
}

int main(int argc, char **argv) {
  QCoreApplication app(argc, argv);
  int opcode, base, error, major = XkbMajorVersion, minor = XkbMinorVersion;
  auto *display = XOpenDisplay(nullptr);
  if (!display ||
      !XkbQueryExtension(display, &opcode, &base, &error, &major, &minor))
    return 1;
  if (argc == 3) {
    const auto spec = QJsonDocument::fromJson(argv[2]).object();
    const auto count = spec["layout"].toString().count(',') + 1;
    const int index = spec["active_layout_index"].toInt(-1);
    const auto actual = groups(display);
    if (count < 2 || count > 4 || index < 0 || index >= count || actual.isEmpty())
      return 1;
    if (actual.size() >= count)
      report("unchanged");
    else if (QByteArray(argv[1]) == "--check")
      report("missing");
    else if (QByteArray(argv[1]) == "--repair" && restore(display, spec, actual, index, count))
      report("repaired");
    else
      return 1;
    XCloseDisplay(display);
    return 0;
  }
  const unsigned mask =
      XkbNewKeyboardNotifyMask | XkbMapNotifyMask | XkbNamesNotifyMask;
  XkbSelectEvents(display, XkbUseCoreKbd, mask, mask);
  XFlush(display);
  QJsonObject spec;
  QElapsedTimer attempted;
  bool retryScheduled = false;
  bool retryUsed = false;
  QTimer settle;
  settle.setSingleShot(true);
  settle.setInterval(180);
  QObject::connect(&settle, &QTimer::timeout, [&] {
    const auto count = spec["layout"].toString().count(',') + 1;
    const int index = spec["active_layout_index"].toInt(-1);
    if (count < 2 || count > 4 || index < 0 || index >= count)
      return;
    const auto actual = groups(display);
    if (actual.isEmpty() || actual.size() >= count)
      return;
    // Never get into a rewrite loop with a separate input manager.
    if (attempted.isValid() && attempted.elapsed() < 30000) {
      if (!retryScheduled && !retryUsed) {
        retryScheduled = true;
        QTimer::singleShot(30100 - attempted.elapsed(), &settle, [&] {
          retryScheduled = false;
          retryUsed = true;
          settle.start();
        });
      } else if (retryUsed) {
        report("failed");
      }
      return;
    }
    if (attempted.isValid() && attempted.elapsed() > 60000)
      retryUsed = false;
    attempted.start();
    report(restore(display, spec, actual, index, count) ? "repaired" : "failed");
  });
  QSocketNotifier events(ConnectionNumber(display), QSocketNotifier::Read);
  QObject::connect(&events, &QSocketNotifier::activated, [&] {
    while (XPending(display)) {
      XEvent event;
      XNextEvent(display, &event);
      if (event.type == base)
        settle.start();
    }
  });
  QByteArray pending;
  QSocketNotifier input(STDIN_FILENO, QSocketNotifier::Read);
  QObject::connect(&input, &QSocketNotifier::activated, [&] {
    char buf[4096];
    auto size = read(STDIN_FILENO, buf, sizeof buf);
    if (size <= 0) {
      app.quit();
      return;
    }
    pending.append(buf, size);
    while (pending.contains('\n')) {
      auto end = pending.indexOf('\n');
      const auto next = QJsonDocument::fromJson(pending.left(end)).object();
      pending.remove(0, end + 1);
      if (next["layout"] != spec["layout"] ||
          next["variant"] != spec["variant"]) {
        attempted.invalidate();
        settle.start();
      }
      spec = next;
    }
    if (pending.size() > 16384)
      app.quit();
  });
  const auto status = app.exec();
  XCloseDisplay(display);
  return status;
}
