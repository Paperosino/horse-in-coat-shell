#pragma once
#include <QDBusUnixFileDescriptor>
#include <QHash>
#include <QObject>
#include <QSize>
class Bridge : public QObject {
  Q_OBJECT
public:
  ~Bridge() override;
  QDBusUnixFileDescriptor start();
signals:
  void ended();
  void activity();

private:
  bool process(struct eis_event *);
  enum class Device { Keyboard, Relative, Absolute };
  struct Stroke {
    uint32_t key, group, mods;
  };
  QHash<char32_t, Stroke> strokes;
  QSize extent;
  bool addDevice(struct eis_seat *, Device);
  struct eis *server = nullptr;
  struct wl_display *display = nullptr;
  struct wl_seat *seat = nullptr;
  struct zwp_virtual_keyboard_manager_v1 *km = nullptr;
  struct zwlr_virtual_pointer_manager_v1 *pm = nullptr;
  struct zwp_virtual_keyboard_v1 *keyboard = nullptr;
  struct zwlr_virtual_pointer_v1 *pointer = nullptr;
  struct xkb_state *state = nullptr;
  int fd = -1;
  size_t length = 0;
  bool bound = false;
  bool textBound = false;
};
