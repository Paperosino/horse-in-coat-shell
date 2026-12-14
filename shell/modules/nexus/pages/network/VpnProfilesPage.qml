pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.I18n
import Hyprstack.Services
import qs.modules.nexus.common
// Compatibility for the old saved page index. Public VPN links route to Network.
PageBase {
    pageIcon: "vpn_key"
    id:root
    title:Tr.tr("VPN")
    SettingsColumn {
        width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
        ConnectionHero {
            symbol: "vpn_key"
            visible: !root.compactHeader
            connected: NetworkManagerVpn.profiles.some(profile => profile.active && profile.state === 2)
            heading: connected ? Tr.tr("Connected") : Tr.tr("Not connected")
            hint: Tr.tr("Saved VPN profiles · %1").arg(NetworkManagerVpn.profiles.length)
        }
        VpnSection {nState:root.nState;editorPage:1;pluginsPage:2}
    }
}
