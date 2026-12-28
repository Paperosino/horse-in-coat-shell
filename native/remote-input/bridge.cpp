#include "bridge.h"
#include "virtual-keyboard-unstable-v1.h"
#include "wlr-virtual-pointer-unstable-v1.h"
#include <QGuiApplication>
#include <QScreen>
#include <QSocketNotifier>
#include <cmath>
#include <libeis.h>
#include <sys/mman.h>
#include <unistd.h>
#include <xkbcommon/xkbcommon.h>

Bridge::~Bridge() {
  if (server)
    eis_unref(server);
  if (state)
    xkb_state_unref(state);
  if (fd >= 0)
    close(fd);
  if (keyboard)
    zwp_virtual_keyboard_v1_destroy(keyboard);
  if (pointer)
    zwlr_virtual_pointer_v1_destroy(pointer);
  if (km)
    zwp_virtual_keyboard_manager_v1_destroy(km);
  if (pm)
    zwlr_virtual_pointer_manager_v1_destroy(pm);
  if (seat)
    wl_seat_destroy(seat);
  if (display) {
    wl_display_flush(display);
    wl_display_disconnect(display);
  }
}

QDBusUnixFileDescriptor Bridge::start() {
  display = wl_display_connect(nullptr);
  if (!display)
    return {};
  static const wl_registry_listener listener = {
      [](void *data, wl_registry *r, uint32_t id, const char *name, uint32_t) {
        auto self = static_cast<Bridge *>(data);
        auto bind = [&](auto &dest, const wl_interface &iface) {
          if (!dest && !strcmp(name, iface.name))
            dest = static_cast<std::remove_reference_t<decltype(dest)>>(
                wl_registry_bind(r, id, &iface, 1));
        };
        bind(self->seat, wl_seat_interface);
        bind(self->km, zwp_virtual_keyboard_manager_v1_interface);
        bind(self->pm, zwlr_virtual_pointer_manager_v1_interface);
      },
      [](void *, wl_registry *, uint32_t) {}};
  auto registry = wl_display_get_registry(display);
  wl_registry_add_listener(registry, &listener, this);
  wl_display_roundtrip(display);
  wl_registry_destroy(registry);
  if (!km || !pm || !seat)
    return {};
  auto ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
  if (!ctx)
    return {};
  // This keymap belongs only to the virtual keyboard. Raw shortcuts use
  // group zero. KDE Connect sends unmodified text as UTF-8 over EIS.
  xkb_rule_names rules{};
  QByteArray layouts = qgetenv("XKB_DEFAULT_LAYOUT");
  if (layouts.isEmpty())
    layouts = "us,ru";
  rules.layout = layouts.constData();
  auto map =
      xkb_keymap_new_from_names(ctx, &rules, XKB_KEYMAP_COMPILE_NO_FLAGS);
  xkb_context_unref(ctx);
  if (!map)
    return {};
  state = xkb_state_new(map);
  for (unsigned key = 9; key <= 255; key++) {
    for (unsigned group = 0; group < xkb_keymap_num_layouts_for_key(map, key);
         group++) {
      for (unsigned level = 0;
           level < std::min(2u, xkb_keymap_num_levels_for_key(map, key, group));
           level++) {
        const xkb_keysym_t *syms = nullptr;
        if (xkb_keymap_key_get_syms_by_level(map, key, group, level, &syms) !=
            1)
          continue;
        auto cp = xkb_keysym_to_utf32(*syms);
        if (cp >= 32 && !strokes.contains(cp))
          strokes.insert(cp, {key - 8, group, level});
      }
    }
  }
  strokes.insert(U'\n', {28, 0, 0});
  strokes.insert(U'\t', {15, 0, 0});
  auto str = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
  xkb_keymap_unref(map);
  if (!str)
    return {};
  length = strlen(str) + 1;
  fd = memfd_create("hics-remote-keymap", MFD_CLOEXEC);
  bool ok = fd >= 0 && write(fd, str, length) == ssize_t(length);
  free(str);
  if (!ok || !state)
    return {};
  keyboard = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(km, seat);
  pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(pm, seat);
  if (!keyboard || !pointer)
    return {};
  zwp_virtual_keyboard_v1_keymap(keyboard, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd,
                                 length);
  if (wl_display_roundtrip(display) < 0)
    return {};
  connect(new QSocketNotifier(wl_display_get_fd(display), QSocketNotifier::Read,
                              this),
          &QSocketNotifier::activated, this, [this] {
            if (wl_display_dispatch(display) < 0)
              emit ended();
          });
  server = eis_new(nullptr);
  if (!server || eis_setup_backend_fd(server) < 0)
    return {};
  QDBusUnixFileDescriptor client;
  client.giveFileDescriptor(eis_backend_fd_add_client(server));
  connect(new QSocketNotifier(eis_get_fd(server), QSocketNotifier::Read, this),
          &QSocketNotifier::activated, this, [this] {
            eis_dispatch(server);
            while (auto e = eis_get_event(server)) {
              bool ok = process(e);
              eis_event_unref(e);
              if (!ok) {
                emit ended();
                return;
              }
            }
            if (wl_display_flush(display) < 0 && errno != EAGAIN)
              emit ended();
          });
  return client;
}

bool Bridge::addDevice(eis_seat *s, Device kind) {
  auto d = eis_seat_new_device(s);
  if (!d)
    return false;
  if (kind == Device::Absolute) {
    eis_device_configure_type(d, EIS_DEVICE_TYPE_VIRTUAL);
    eis_device_configure_name(d, "hics remote absolute pointer");
    eis_device_configure_capability(d, EIS_DEVICE_CAP_POINTER_ABSOLUTE);
    auto region = eis_device_new_region(d);
    if (!region) {
      eis_device_unref(d);
      return false;
    }
    extent =
        QGuiApplication::primaryScreen()->virtualGeometry().size().expandedTo(
            QSize(1, 1));
    eis_region_set_size(region, extent.width(), extent.height());
    eis_region_add(region);
    eis_region_unref(region);
  } else {
    // libei requires nonzero dimensions even for a relative-only pair.
    eis_device_configure_type(d, EIS_DEVICE_TYPE_PHYSICAL);
    eis_device_configure_size(d, 100, 100);
    eis_device_configure_name(d, kind == Device::Keyboard
                                     ? "hics remote keyboard"
                                     : "hics remote pointer");
  }
  if (kind == Device::Keyboard) {
    eis_device_configure_capability(d, EIS_DEVICE_CAP_KEYBOARD);
    if (textBound)
      eis_device_configure_capability(d, EIS_DEVICE_CAP_TEXT);
    auto map = eis_device_new_keymap(d, EIS_KEYMAP_TYPE_XKB, fd, length);
    if (!map) {
      eis_device_unref(d);
      return false;
    }
    eis_keymap_add(map);
    eis_keymap_unref(map);
  } else if (kind == Device::Relative) {
    for (auto cap :
         {EIS_DEVICE_CAP_POINTER, EIS_DEVICE_CAP_BUTTON, EIS_DEVICE_CAP_SCROLL})
      eis_device_configure_capability(d, cap);
  }
  eis_device_add(d);
  eis_device_resume(d);
  eis_device_unref(d);
  return true;
}

bool Bridge::process(eis_event *e) {
  auto t = uint32_t(eis_now(server) / 1000);
  auto fixed = [](double x) {
    return wl_fixed_from_double(
        std::isfinite(x) ? std::clamp(x, -32768., 32768.) : 0.);
  };
  switch (eis_event_get_type(e)) {
  case EIS_EVENT_CLIENT_CONNECT: {
    auto c = eis_event_get_client(e);
    if (!eis_client_is_sender(c))
      return false;
    eis_client_connect(c);
    auto s = eis_client_new_seat(c, "hics");
    for (auto cap : {EIS_DEVICE_CAP_POINTER, EIS_DEVICE_CAP_BUTTON,
                     EIS_DEVICE_CAP_SCROLL, EIS_DEVICE_CAP_KEYBOARD,
                     EIS_DEVICE_CAP_TEXT, EIS_DEVICE_CAP_POINTER_ABSOLUTE})
      eis_seat_configure_capability(s, cap);
    eis_seat_add(s);
    eis_seat_unref(s);
    return true;
  }
  case EIS_EVENT_CLIENT_DISCONNECT:
    return false;
  case EIS_EVENT_SEAT_BIND: {
    if (bound)
      return false;
    bound = true;
    textBound = eis_event_seat_has_capability(e, EIS_DEVICE_CAP_TEXT);
    auto s = eis_event_get_seat(e);
    return (!eis_event_seat_has_capability(e, EIS_DEVICE_CAP_KEYBOARD) ||
            addDevice(s, Device::Keyboard)) &&
           (!eis_event_seat_has_capability(e, EIS_DEVICE_CAP_POINTER) ||
            addDevice(s, Device::Relative)) &&
           (!eis_event_seat_has_capability(e,
                                           EIS_DEVICE_CAP_POINTER_ABSOLUTE) ||
            addDevice(s, Device::Absolute));
  }
  case EIS_EVENT_POINTER_MOTION_ABSOLUTE: {
    auto x = eis_event_pointer_get_absolute_x(e),
         y = eis_event_pointer_get_absolute_y(e);
    if (extent.isEmpty() || !std::isfinite(x) || !std::isfinite(y))
      return false;
    zwlr_virtual_pointer_v1_motion_absolute(
        pointer, t, std::clamp(x, 0., double(extent.width() - 1)),
        std::clamp(y, 0., double(extent.height() - 1)), extent.width(),
        extent.height());
    break;
  }
  case EIS_EVENT_POINTER_MOTION:
    zwlr_virtual_pointer_v1_motion(pointer, t,
                                   fixed(eis_event_pointer_get_dx(e)),
                                   fixed(eis_event_pointer_get_dy(e)));
    break;
  case EIS_EVENT_BUTTON_BUTTON:
    zwlr_virtual_pointer_v1_button(pointer, t, eis_event_button_get_button(e),
                                   eis_event_button_get_is_press(e));
    break;
  case EIS_EVENT_SCROLL_DELTA:
    if (auto x = eis_event_scroll_get_dx(e))
      zwlr_virtual_pointer_v1_axis(pointer, t, 1, fixed(x));
    if (auto y = eis_event_scroll_get_dy(e))
      zwlr_virtual_pointer_v1_axis(pointer, t, 0, fixed(y));
    break;
  case EIS_EVENT_TEXT_UTF8: {
    auto text = QString::fromUtf8(eis_event_text_get_utf8(e)).toUcs4();
    if (text.size() > 4096)
      return false;
    for (auto cp : text) {
      auto stroke = strokes.value(cp);
      if (!stroke.key)
        continue;
      zwp_virtual_keyboard_v1_modifiers(keyboard, stroke.mods, 0, 0,
                                        stroke.group);
      zwp_virtual_keyboard_v1_key(keyboard, t, stroke.key, 1);
      zwp_virtual_keyboard_v1_key(keyboard, t, stroke.key, 0);
    }
    zwp_virtual_keyboard_v1_modifiers(keyboard, 0, 0, 0, 0);
    emit activity();
    return true;
  }
  case EIS_EVENT_KEYBOARD_KEY: {
    auto key = eis_event_keyboard_get_key(e);
    if (key > 767)
      return false;
    auto down = eis_event_keyboard_get_key_is_press(e);
    zwp_virtual_keyboard_v1_key(keyboard, t, key, down);
    if (xkb_state_update_key(state, key + 8, down ? XKB_KEY_DOWN : XKB_KEY_UP))
      zwp_virtual_keyboard_v1_modifiers(
          keyboard, xkb_state_serialize_mods(state, XKB_STATE_MODS_DEPRESSED),
          xkb_state_serialize_mods(state, XKB_STATE_MODS_LATCHED),
          xkb_state_serialize_mods(state, XKB_STATE_MODS_LOCKED),
          xkb_state_serialize_layout(state, XKB_STATE_LAYOUT_EFFECTIVE));
    emit activity();
    return true;
  }
  default:
    return true;
  }
  zwlr_virtual_pointer_v1_frame(pointer);
  emit activity();
  return true;
}
