pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

ColumnLayout {
    id:root
    objectName: "quickNetworkMenu"
    property PopoutState popouts
    property var vpnBackend: NetworkManagerVpn
    property var networkBackend: Nmcli
    readonly property bool embedded: !popouts
    signal closeRequested()
    readonly property string issue: vpnBackend.error || networkBackend.lastError || ""
    readonly property bool technical: /GDBus|org[.]freedesktop[.]|QDBus/.test(issue)
    property bool detailsOpen: false
    onIssueChanged: detailsOpen = false
    property string passwordSsid: ""
    property bool wiredBusy: false
    property bool wifiBusy: false
    function wifiFinished(result): void {
        wifiBusy = false;
        networkBackend.lastError = result.success ? "" : result.error;
    }
    property real availableHeight: (popouts?.screen?.height ?? Screen.height) * 0.8 - 2 * Tokens.padding.large
    // Measure only non-list content. Using the full implicitHeight here would
    // feed the assigned slot counts back into their own calculation.
    readonly property real listBudget: {
        let used = -spacing;
        for (const item of visibleChildren) {
            used += spacing + (item instanceof Section ? item.headingHeight : item.implicitHeight);
        }
        if (passwordForm.visible) used += passwordForm.implicitHeight;
        return Math.max(0, availableHeight - used);
    }
    FontMetrics { id: rowFont; font: Tokens.font.body.medium }
    readonly property real minRowHeight: Math.ceil(Math.max(40 * Tokens.scale, rowFont.height + Tokens.padding.small))
    readonly property int wifiCount: wifi.visible && !passwordSsid ? wifi.rows.length : 0
    readonly property int capacity: Math.max(1, Math.min(10, Math.floor(listBudget / minRowHeight)))
    readonly property int wiredSlots: Math.min(wired.rows.length, Math.max(1, capacity - wifiCount - vpn.rows.length))
    readonly property int remaining: Math.max(0, capacity - wiredSlots)
    readonly property int wifiSlots: Math.min(wifiCount, Math.max(1, Math.ceil(remaining / 2), remaining - vpn.rows.length))
    readonly property int vpnSlots: Math.min(vpn.rows.length, Math.max(1, remaining - wifiSlots))
    readonly property real rowHeight: Math.max(minRowHeight, Math.min(52 * Tokens.scale,
        Math.floor(listBudget / Math.max(1, wiredSlots + wifiSlots + vpnSlots))))
    readonly property alias passwordField: password
    readonly property alias wirelessList: wifi.list
    readonly property alias connectionList: vpn.list
    readonly property alias connectionRows: vpn.rows
    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth
    implicitWidth: Tokens.sizes.bar.networkWidth

    function closeMenu(): void {
        if (popouts) popouts.hasCurrent = false;
        else closeRequested();
    }
    function openSettings(): void {
        closeMenu();
        WindowFactory.openPage("network");
    }
    function clearPassword(): void {
        password.clear();
        password.echoMode = TextInput.Password;
        passwordSsid = "";
    }
    function connectWifi(ssid, secret): void {
        const ap = networkBackend.findNetwork(ssid);
        if (!ap || wifiBusy || !networkBackend.wifiEnabled || networkBackend.pendingConnection) return;
        const secure = ap.isSecure;
        clearPassword();
        networkBackend.connectToNetwork(ssid, secret, ap.bssid, result => {
            if (!root || !root.visible || result.success || !secure || !result.needsPassword
                    || root.passwordSsid || !root.networkBackend.wifiEnabled) return;
            root.passwordSsid = ssid;
        });
    }
    function activateRow(row): void {
        if (row.kind === "vpn") {
            if (vpnBackend.busy || row.pending) return;
            if (row.active) vpnBackend.deactivate(row.data.activePath);
            else vpnBackend.activate(row.data.path);
        } else if (row.kind === "ethernet") {
            if (wiredBusy) return;
            wiredBusy = true;
            const done = result => {
                if (!root) return;
                root.wiredBusy = false;
                root.networkBackend.lastError = result.success ? "" : result.error;
            };
            if (row.active) networkBackend.run("disconnect", {interface:row.data.iface}, done);
            else networkBackend.connectEthernet(row.data.connection || "", row.data.iface, done);
        } else {
            if (wifiBusy || networkBackend.pendingConnection || row.pending) return;
            if (row.active) {
                wifiBusy = true;
                networkBackend.disconnectFromNetwork(row.name, result => { if (root) root.wifiFinished(result); });
            } else if (row.data.security === "WPA-EAP" && !networkBackend.hasSavedProfile(row.name)) openSettings();
            else if (row.data.isSecure && row.data.security !== "OWE" && !networkBackend.hasSavedProfile(row.name)) {
                clearPassword();
                passwordSsid = row.name;
                password.forceActiveFocus();
            } else connectWifi(row.name, "");
        }
    }
    Component.onCompleted: {
        if (!vpnBackend.busy) vpnBackend.refresh();
        if (networkBackend.hasWirelessHardware && networkBackend.wifiEnabled) networkBackend.rescanWifi();
    }
    Timer {interval:4000;running:root.visible;repeat:true;onTriggered:if(!root.vpnBackend.busy)root.vpnBackend.refresh()}
    onVisibleChanged: if (!visible && passwordSsid) clearPassword()
    Connections {
        target: root.popouts
        function onHasCurrentChanged(): void { if (!root.popouts.hasCurrent) root.clearPassword(); }
    }
    RowLayout {
        visible: !root.embedded || root.technical
        Layout.fillWidth: true
        StyledText {Layout.fillWidth:true;text:Tr.tr("Network");font:Tokens.font.title.small}
        IconButton {
            visible: root.technical
            icon: "info"
            type: IconButton.Text
            Accessible.name: Tr.tr("Details")
            hintText: Accessible.name
            onClicked: root.detailsOpen = !root.detailsOpen
        }
    }
    IconTextButton {Layout.fillWidth:true;visible:CaptivePortal.requiresSignIn;text:Tr.tr("Sign in to network");icon:"login";onClicked:{root.closeMenu();CaptivePortal.signIn();}}

    component Section: ColumnLayout {
        id: networkGroup
        required property string title
        required property string symbol
        required property var rows
        required property int slotsAvailable
        property string emptyText
        property bool wireless: false
        property bool tunnel: false
        readonly property alias list: connections
        readonly property real headingHeight: Math.max(heading.implicitHeight, heading.Layout.minimumHeight)
            + (empty.visible ? empty.implicitHeight : 0)
        Layout.fillWidth: true
        spacing: 0
        RowLayout {
            id: heading
            Layout.fillWidth: true
            Layout.minimumHeight: 36 * Tokens.scale
            MaterialIcon { text: networkGroup.symbol; color: Colours.palette.m3primary }
            StyledText { Layout.fillWidth: true; text: networkGroup.title; font: Tokens.font.title.small; elide: Text.ElideRight }
            IconButton {
                visible: networkGroup.wireless
                Accessible.name: Tr.tr("Rescan networks")
                hintText: Accessible.name
                icon: "refresh"
                type: IconButton.Text
                disabled: root.networkBackend.scanning || !root.networkBackend.wifiEnabled
                onClicked: root.networkBackend.rescanWifi()
            }
            StyledSwitch {
                visible: networkGroup.wireless
                Accessible.name: networkGroup.title
                checked: root.networkBackend.wifiEnabled
                disabled: root.wifiBusy || !!root.networkBackend.pendingConnection
                onToggled: {
                    root.wifiBusy = true;
                    root.networkBackend.enableWifi(checked, result => { if (root) root.wifiFinished(result); });
                }
            }
            TextButton {
                visible: networkGroup.tunnel && !!root.vpnBackend.canCancel
                text: Tr.tr("Cancel")
                onClicked: root.vpnBackend.cancel()
            }
        }
        StyledText {
            id: empty
            visible: !networkGroup.rows.length && !!text
            text: networkGroup.emptyText
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
        ListView {
            id: connections
            objectName: networkGroup.wireless ? "quickWifiList" : networkGroup.tunnel ? "networkQuickConnections" : "quickEthernetList"
            visible: !networkGroup.wireless || !root.passwordSsid
            property real preferredY: 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(count, networkGroup.slotsAvailable) * root.rowHeight
            model: networkGroup.rows
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: true
            onMovementEnded: preferredY = contentY
            onContentYChanged: if (moving || scroll.pressed) preferredY = contentY
            onModelChanged: Qt.callLater(restorePosition)
            function restorePosition(): void { contentY = Math.max(0, Math.min(preferredY, contentHeight - height)); }
            ScrollBar.vertical: ScrollBar { id: scroll; policy: ScrollBar.AsNeeded }
            delegate: StyledRect {
                id: row
                required property var modelData
                readonly property bool connected: modelData.active && !modelData.pending
                readonly property string action: modelData.pending ? (modelData.data.state === 3 ? Tr.tr("Disconnecting...") : Tr.tr("Connecting"))
                    : connected ? Tr.tr("Disconnect") : Tr.tr("Connect")
                width: ListView.view.width
                height: root.rowHeight
                radius: Tokens.rounding.small
                color: connected ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainer
                transform: ButtonPress { input: press; down: press.motionPressed }
                StateLayer {
                    id: press
                    anchors.fill: parent
                    keyboardFocusable: true
                    Accessible.name: row.modelData.name + " · " + row.action
                    Accessible.description: row.connected ? Tr.trCtx("Connected","network connected")
                        : networkGroup.wireless ? (row.modelData.data.isSecure ? Tr.trCtx("Secured","network filter") : Tr.tr("Open network"))
                        : Tr.tr("Disconnected")
                    disabled: row.modelData.pending || (networkGroup.tunnel ? root.vpnBackend.busy
                        : networkGroup.wireless ? root.wifiBusy || !!root.networkBackend.pendingConnection : root.wiredBusy)
                    onClicked: root.activateRow(row.modelData)
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.small
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.small
                    MaterialIcon {
                        text: networkGroup.wireless ? Icons.getNetworkIcon(row.modelData.data.strength) : networkGroup.symbol
                        color: row.connected ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        textFormat: Text.PlainText
                        text: row.modelData.name
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font: Tokens.font.body.medium
                    }
                    MaterialIcon {
                        visible: networkGroup.wireless && row.modelData.data.isSecure === true
                        text: "lock"
                        fontStyle: Tokens.font.icon.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                    // Keep the entire row a single pointer and keyboard target.
                    StyledRect {
                        implicitWidth: 36 * Tokens.scale
                        implicitHeight: implicitWidth
                        radius: height / 2
                        color: row.connected ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: row.modelData.pending ? "sync" : row.connected ? "link_off" : "link"
                            fontStyle: Tokens.font.icon.medium
                            color: row.connected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                        }
                        ShellHint {
                            showing: press.containsMouse && !press.pressed
                            message: row.action
                        }
                    }
                }
            }
        }
    }
    Section {
        id: wifi
        visible: root.networkBackend.hasWirelessHardware
        wireless: true
        title: Tr.tr("Wi-Fi")
        symbol: "wifi"
        slotsAvailable: root.wifiSlots
        rows: root.networkBackend.wifiEnabled ? root.networkBackend.networks.map(ap => ({
            kind:"wifi", name:ap.ssid, active:ap.active, pending:root.networkBackend.connectingSsid() === ap.ssid,
            data:{strength:ap.strength, isSecure:ap.isSecure, security:ap.security}
        })).sort((a,b) => Number(b.active)-Number(a.active) || Number(b.pending)-Number(a.pending) || b.data.strength-a.data.strength) : []
        emptyText: !root.networkBackend.wifiEnabled ? "" : root.networkBackend.scanning ? Tr.tr("Searching…") : Tr.tr("No networks found")
        onVisibleChanged: if (!visible && root.passwordSsid) root.clearPassword()
        ColumnLayout {
            id: passwordForm
            visible: !!root.passwordSsid && root.networkBackend.wifiEnabled
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            onVisibleChanged: if (!visible && root.passwordSsid) root.clearPassword()
            StyledText { Layout.fillWidth:true; text:root.passwordSsid; textFormat:Text.PlainText; elide:Text.ElideRight; maximumLineCount:1 }
            RowLayout {
                StyledTextField {
                    id: password
                    objectName: "quickWifiPassword"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    placeholderText: Tr.tr("Password")
                    echoMode: TextInput.Password
                    onAccepted: if (!join.disabled) root.connectWifi(root.passwordSsid, text)
                    Keys.onEscapePressed: root.clearPassword()
                }
                IconButton {
                    icon: password.echoMode === TextInput.Password ? "visibility" : "visibility_off"
                    Accessible.name: password.echoMode === TextInput.Password ? Tr.tr("Show password") : Tr.tr("Hide password")
                    type: IconButton.Text
                    onClicked: password.echoMode = password.echoMode === TextInput.Password ? TextInput.Normal : TextInput.Password
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                TextButton { text: Tr.tr("Cancel"); onClicked: root.clearPassword() }
                IconButton {
                    id: join
                    objectName: "quickWifiConnect"
                    icon: "link"
                    Accessible.name: Tr.tr("Connect")
                    hintText: Accessible.name
                    disabled: !password.text.length || !!root.networkBackend.pendingConnection || !wifi.rows.some(row => row.name === root.passwordSsid)
                    onClicked: root.connectWifi(root.passwordSsid, password.text)
                }
            }
        }
    }
    Section {
        id: vpn
        tunnel: true
        title: Tr.tr("VPN")
        symbol: "vpn_key"
        slotsAvailable: root.vpnSlots
        rows: root.vpnBackend.profiles.map(profile => ({
            kind:"vpn", name:profile.name, active:profile.active, pending:profile.active && profile.state !== 2, data:profile
        })).sort((a,b) => Number(b.active)-Number(a.active) || a.name.localeCompare(b.name))
        emptyText: Tr.tr("No VPN connections")
    }
    Section {
        id: wired
        visible: rows.length > 0
        title: Tr.tr("Ethernet")
        symbol: "cable"
        slotsAvailable: root.wiredSlots
        rows: root.networkBackend.ethernetDevices.map(device => ({
            kind:"ethernet", name:device.connection || device.iface, active:device.connected, pending:false,
            data:{connection:device.connection, iface:device.iface}
        }))
    }
    StyledText {
        Layout.fillWidth:true;visible:text.length>0
        text: root.technical ? Tr.tr("NetworkManager could not complete the request.") : Tr.tr(root.issue)
        color:Colours.palette.m3error;font:Tokens.font.body.small;wrapMode:Text.Wrap;maximumLineCount:2;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    StyledText {
        Layout.fillWidth: true
        visible: root.detailsOpen && root.technical
        text: root.issue.slice(0, 1024)
        textFormat: Text.PlainText
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WrapAnywhere
    }
    RowButton {first:true;last:true;objectName:"networkSettingsRow";text:Tr.tr("Network settings");icon:"settings";onClicked:root.openSettings()}
}
