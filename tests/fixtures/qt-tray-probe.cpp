#include <QApplication>
#include <QMenu>
#include <QSystemTrayIcon>
#include <QTimer>

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    if (!QSystemTrayIcon::isSystemTrayAvailable())
        return 2;
    QMenu menu;
    menu.addAction("HICS tray probe", [] { QCoreApplication::exit(0); });
    QSystemTrayIcon icon(QIcon::fromTheme("folder"));
    icon.setContextMenu(&menu);
    icon.show();
    QTimer::singleShot(8000, [] { QCoreApplication::exit(3); });
    return app.exec();
}
