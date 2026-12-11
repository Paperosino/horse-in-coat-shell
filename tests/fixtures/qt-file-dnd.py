"""Qt Wayland/X11 peer for the cross-toolkit file drag integration test."""
import os
import sys
from PySide6.QtCore import QMimeData, QUrl, Qt
from PySide6.QtGui import QDrag
from PySide6.QtWidgets import QApplication, QLabel


class Window(QLabel):
    def __init__(self, role):
        super().__init__('Drag source' if role == 'source' else 'Drop target')
        self.role = role
        self.setWindowTitle('DnD ' + role)
        self.resize(360, 300)
        self.setAcceptDrops(role == 'target')

    def mousePressEvent(self, event):
        if self.role == 'source' and event.button() == Qt.LeftButton:
            self.origin = event.position().toPoint()

    def mouseMoveEvent(self, event):
        if self.role != 'source' or not event.buttons() & Qt.LeftButton or not hasattr(self, 'origin'):
            return
        if (event.position().toPoint() - self.origin).manhattanLength() < QApplication.startDragDistance():
            return
        del self.origin
        data = QMimeData()
        data.setUrls([QUrl.fromLocalFile(os.environ['HICS_DND_TEST_PATH'])])
        drag = QDrag(self)
        drag.setMimeData(data)
        print('PREPARE', flush=True)
        drag.exec(Qt.CopyAction)

    def dragEnterEvent(self, event):
        if event.mimeData().hasUrls():
            event.acceptProposedAction()

    def dropEvent(self, event):
        paths = [url.toLocalFile() for url in event.mimeData().urls()]
        print('DROP', ','.join(paths), flush=True)
        event.acceptProposedAction()


app = QApplication(sys.argv)
window = Window(sys.argv[1])
window.show()
sys.exit(app.exec())
