pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.modules.nexus.common
PageBase {
    pageIcon: "extension"
    id:root
    title:Tr.tr("NetworkManager VPN plugins")
    Component.onCompleted:NetworkManagerVpn.refresh()
    SettingsColumn {
        width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
        FeatureError {error:NetworkManagerVpn.error}
        SettingsHero {
            objectName: "vpnSupport"
            visible: !root.compactHeader
            heading: Tr.tr("VPN protocols available · %1 of %2").arg(NetworkManagerVpn.plugins.filter(p => p.installed).length).arg(NetworkManagerVpn.plugins.length)
            hint: Tr.tr("Installed NetworkManager plugins are discovered automatically. WireGuard is built into NetworkManager.")
            illustration: WidgetSample { symbols: ["extension", "vpn_key", "public"] }
        }
        Repeater {
            model:NetworkManagerVpn.plugins
            ColumnLayout {
                spacing: Tokens.spacing.small
                id:plugin
                required property var modelData
                Layout.fillWidth:true
                InfoRow {
                    label: plugin.modelData.name
                    value: (plugin.modelData.installed?Tr.tr("Installed"):Tr.tr("Not installed"))+(plugin.modelData.package?" · "+plugin.modelData.package:"")+(plugin.modelData.canImport?" · "+Tr.tr("Import supported"):"")+(plugin.modelData.canExport?" · "+Tr.tr("Export supported"):"")
                }
                RowButton {visible:!plugin.modelData.installed&&!!plugin.modelData.package;text:Tr.tr("Install plugin");icon:"download";disabled:NetworkManagerVpn.busy;onClicked:NetworkManagerVpn.installPlugin(plugin.modelData.id)}
            }
        }
        RowButton {first:true;last:true;text:Tr.tr("Refresh");icon:"refresh";disabled:NetworkManagerVpn.busy;onClicked:NetworkManagerVpn.refresh()}
    }
}
