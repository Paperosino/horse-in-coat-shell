#include <QApplication>
#include <QSocketNotifier>
#include <QWidget>
#include <QWindow>
#include <unistd.h>
int main(int argc, char **argv) {
  QApplication a(argc, argv);
  const bool transient = argc > 1 && QString(argv[1]) == "transient";
  a.setDesktopFileName(transient ? "org.hics.Gallery" : argc > 1 ? "browser" : "org.telegram.desktop");
  QWidget chat, media;
  chat.setWindowTitle(argc > 1 ? "Shorts" : "Chat");
  chat.resize(600, 400);
  chat.show();
  media.setWindowTitle("Просмотр медиа");
  media.resize(700, 500);
  QSocketNotifier input(0, QSocketNotifier::Read);
  QObject::connect(&input, &QSocketNotifier::activated, [&] {
    char c;
    if (read(0, &c, 1) != 1)
      a.quit();
    else if (c == 'o') {
      media.setWindowTitle("Просмотр медиа");
      if (transient) {
        media.setWindowTitle("Photo 2");
        media.winId();
        media.windowHandle()->setTransientParent(chat.windowHandle());
      }
      media.showFullScreen();
    } else if (c == 'c')
      media.close();
    else if (c == 't')
      media.setWindowTitle("Photo 2");
  });
  return a.exec();
}
