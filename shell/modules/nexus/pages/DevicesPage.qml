import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common
PageBase {
    id: root
    title: Tr.tr("Printers & storage")
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        ActionGrid {
            SettingsLink {
                category: "devices"
                title: Tr.tr("Printers")
                description: Tr.tr("Print queues, default printer and print jobs")
                icon: "print"
                onClicked: root.nState.openSubPage(1)
            }
            SettingsLink {
                category: "system"
                title: Tr.tr("Storage")
                description: Tr.tr("Disk space, filesystems and removable volumes")
                icon: "storage"
                onClicked: root.nState.openSubPage(2)
            }
        }
    }
}
