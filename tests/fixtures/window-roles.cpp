#include <QApplication>
#include <QDialog>
#include <QSocketNotifier>
#include <QWidget>
#include <unistd.h>

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setDesktopFileName("org.hics.WindowRoles");
    QWidget owner, second, fixed, pip, utility(nullptr, Qt::Tool);
    utility.setWindowTitle("Utility");
    QDialog child(&owner), modal(&owner);
    owner.setWindowTitle("Owner");
    second.setWindowTitle("Second");
    fixed.setWindowTitle("Fixed");
    fixed.setFixedSize(300, 180);
    pip.setWindowTitle("Picture-in-Picture");
    pip.resize(320, 180);
    child.setWindowTitle("Child");
    modal.setWindowTitle("Modal");
    modal.setWindowModality(Qt::WindowModal);
    owner.show();
    QSocketNotifier input(0, QSocketNotifier::Read);
    QObject::connect(&input, &QSocketNotifier::activated, [&] {
        char c;
        if (read(0, &c, 1) != 1) return app.quit();
        switch (c) {
            case 's': second.show(); break;
            case 'f': fixed.show(); break;
            case 'p': pip.show(); break;
            case 'u': utility.show(); break;
            case 'c': child.show(); break;
            case 'm': modal.show(); break;
        }
    });
    return app.exec();
}
