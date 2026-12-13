import QtQuick
import Hyprstack.I18n
import qs.components.controls

TextButton {
    required property var pluginApi
    readonly property var controller: pluginApi.mainInstance
    text: controller?.failed ? "⚠" : controller?.target ? controller.target + " K" : "☀"
    Accessible.name: Tr.tr("Night light")
    onClicked: pluginApi.setSetting("paused", !pluginApi.settings.paused)
}
