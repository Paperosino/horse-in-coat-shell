pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Hyprstack.Config
import Hyprstack.Services
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.bar.popouts as Popouts
import qs.modules.nexus.common
import qs.modules.launcher.services as Launcher

Item {
    id: root
    property ScreenState screenState
    property bool editing: false
    property bool compactHeight: false
    property real detailHeightLimit: Screen.height * 0.8
    property string selection: ""
    property string detail: ""
    property string failure: ""
    signal editRequested(string key)
    readonly property bool networkDetail: ["wifi", "ethernet", "vpn"].includes(shownDetail)
    property string shownDetail: ""
    onDetailChanged: if (detail) shownDetail = detail
    property Item selectedFace
    property Item selectedTile
    property rect tileRect
    readonly property real reveal: transition.fraction
    implicitHeight: grid.implicitHeight + (sheetLoader.implicitHeight - grid.implicitHeight) * reveal
    clip: reveal > 0 && reveal < 1
    readonly property var names: ({
        wifi:"Wi-Fi", ethernet:"Ethernet", bluetooth:"Bluetooth", keepAwake:"Keep awake",
        nightLight:"Night light", dnd:"Silent", gameMode:"Gaming", mic:"Microphone", camera:"Camera",
        vpn:"VPN", presentation:"Presentation", screenshot:"Screenshot", draw:"Chalk", clipboard:"Clipboard",
        homeFolder:"Files", settings:"Settings"
    })
    readonly property var symbols: ({
        wifi:"wifi", ethernet:"lan", bluetooth:"bluetooth", keepAwake:"coffee", nightLight:"dark_mode",
        dnd:"notifications_off",gameMode:"sports_esports",mic:"mic",camera:"videocam",vpn:"shield",
        presentation:"present_to_all",screenshot:"screenshot_region",draw:"draw",clipboard:"content_paste",
        homeFolder:"folder",settings:"settings"
    })
    readonly property var pages: ({
        wifi:"network", ethernet:"network", bluetooth:"bluetooth", keepAwake:"power", nightLight:"display",
        dnd:"notifications",gameMode:"performance",mic:"audio",camera:"privacy",vpn:"vpn",
        presentation:"presentation",screenshot:"sharing",draw:"presentation",clipboard:"clipboard",
        homeFolder:"apps",settings:"panels"
    })
    readonly property var devices: Bluetooth.devices.values.filter(d=>d.paired || d.connected)
    readonly property var entries: ControlLayout.tiles.filter(k=>editing || (ControlLayout.shown(k)
        && (k!=="wifi" || Nmcli.hasWirelessHardware)
        && (k!=="ethernet" || !Nmcli.hasWirelessHardware || Nmcli.ethernetDevices.length>0)
        && (!ControlLayout.isApp(k) || !!application(k))))
    function application(key) {
        return ControlLayout.isApp(key) ? ApplicationCatalogue.byId(key.slice(4)) : null;
    }
    function title(key) {
        if (!key) return "";
        if (key==="camera" && DesktopConveniences.cameraBlocked)return Tr.tr("Camera off");
        if (key==="homeFolder")return Tr.trCtx("Files","file dialog sidebar heading");
        if (key==="screenshot" || key==="clipboard")return Tr.trCtx(names[key],"control tile");
        if(key==="ethernet" && !Nmcli.ethernetDevices.length)return Tr.tr("Network");
        return ControlLayout.isApp(key) ? application(key)?.name ?? key.slice(4) : Tr.tr(names[key] ?? key);
    }
    function isOn(key) {
        switch(key) {
        case "wifi":return Nmcli.wifiEnabled;
        case "ethernet":return Nmcli.ethernetInterfaces.some(e=>e.connected);
        case "bluetooth":return !!Bluetooth.defaultAdapter?.enabled;
        case "keepAwake":return IdleInhibitor.effectiveEnabled;
        case "nightLight":return DesktopFeedback.night.enabled && !DesktopFeedback.night.paused;
        case "mic":return !!Audio.source?.audio && !Audio.sourceMuted && !Audio.privacyMuted;
        case "camera":return DesktopConveniences.cameraBlocked;
        case "gameMode":return GameMode.enabled;
        case "dnd":return Notifs.dnd;
        case "presentation":return Presentation.active;
        case "vpn":return VPN.connected && VPN.status.state!=="error" && VPN.status.state!=="needs-auth";
        default:return false;
        }
    }
    function caption(key) {
        switch(key) {
        case "wifi":return Nmcli.active?.ssid || (Nmcli.wifiEnabled ? Tr.trCtx("Not connected","ethernet link state") : Tr.trCtx("Off","VRR"));
        case "ethernet":return Nmcli.ethernetInterfaces.find(e=>e.connected)?.connection || Tr.trCtx("Not connected","ethernet link state");
        case "bluetooth":return devices.find(d=>d.connected)?.name || (Bluetooth.defaultAdapter?.enabled ? Tr.trCtx("Not connected","ethernet link state") : Tr.trCtx("Off","VRR"));
        case "vpn":return VPN.selectedProvider ? VPN.active.displayName : Tr.tr("Network");
        default:return ControlLayout.reports[key]?.text ?? "";
        }
    }
    function settings(key) {
        screenState.session=false;
        WindowFactory.openPage(pages[key] ?? "apps");
    }
    function tool(key) {
        screenState.session=false;
        ShellState.runLauncherTool(screenState,key);
    }
    component ActionTile: StyledRect { required property Item face }
    function expand(key) {
        failure="";
        const source = tileRepeater.itemAt(entries.indexOf(key)) as ActionTile;
        selectedTile = source;
        selectedFace = source?.face ?? null;
        tileRect = source ? Qt.rect(source.x, source.y, source.width, source.height) : Qt.rect(0,0,width,grid.row);
        detail=key;
    }
    function invoke(key) {
        const app=application(key);
        if(app){screenState.session=false;Launcher.Apps.launch(app);return;}
        switch(key) {
        case "wifi":Nmcli.toggleWifi(null);break;
        case "ethernet":expand(key);break;
        case "bluetooth":{
            const a=Bluetooth.defaultAdapter;
            if(a)a.enabled=!a.enabled;else expand(key);
            break;
        }
        case "keepAwake":
            if(Comfort.awake) DesktopJobs.request("comfort.awake",{minutes:0});
            else IdleInhibitor.enabled=!IdleInhibitor.enabled;
            break;
        case "nightLight":DesktopFeedback.update("night",{enabled:!isOn(key),paused:false});break;
        case "mic":
            if(Audio.source?.audio && !Audio.privacyMuted) Audio.setStreamMuted(Audio.source,!Audio.sourceMuted);
            else settings(key);
            break;
        case "camera":if(!DesktopConveniences.busy)DesktopConveniences.setCameraBlocked(!DesktopConveniences.cameraBlocked);break;
        case "gameMode":GameMode.enabled=!GameMode.enabled;break;
        case "dnd":Notifs.dnd=!Notifs.dnd;break;
        case "presentation":if(Presentation.active)Presentation.end();else Presentation.begin(screenState.modelData.name);break;
        case "vpn":
            if(!VPN.selectedProvider)expand(key);
            else if(!VPN.connecting && !VPN.disconnecting)VPN.toggle();
            break;
        case "homeFolder":screenState.session=false;DesktopJobs.request("integration.open",{target:"home"});break;
        case "screenshot":tool("region");break;
        case "draw":tool("draw");break;
        case "clipboard":screenState.session=false;ShellState.toggleClipboard(screenState);break;
        default:settings(key);
        }
    }
    Item {
        id: grid
        width: root.width
        visible: root.reveal < 1
        enabled: !root.detail
        opacity: 1 - transition.smoothStep(0, 0.78)
        scale: 1 - 0.035 * root.reveal
        transformOrigin: Item.Top
        readonly property real gap: Tokens.spacing.small
        readonly property int columns:Math.max(1,Math.min(4,Math.floor((width+gap)/(112*Tokens.scale))))
        readonly property real cell:(width+gap)/columns
        readonly property real row:Math.ceil(Math.max((root.compactHeight ? 70 : 80)*ControlLayout.unit*Tokens.scale,metrics.height+48*Tokens.scale))+gap
        FontMetrics {id:metrics;font:Tokens.font.label.medium}
        // First free rectangle in reading order. A large tile never covers a neighbour.
        readonly property var plan:{
            const used=[], boxes=[];
            let rows=0;
            for(const key of root.entries){
                const size=ControlLayout.resized(key);
                const w=Math.min(columns,size==="1x1"?1:2),h=size==="2x2"?2:1;
                let i=0;
                while(true){
                    if(i%columns+w<=columns && !used[i] && (w===1 || !used[i+1])
                        && (h===1 || (!used[i+columns] && (w===1 || !used[i+columns+1])))) break;
                    ++i;
                }
                const y=Math.floor(i/columns);
                for(let j=0;j<h;j++)for(let k=0;k<w;k++)used[i+j*columns+k]=true;
                rows=Math.max(rows,y+h);
                boxes.push({x:i%columns,y,w,h});
            }
            return {boxes,rows};
        }
        implicitHeight: Math.max(0,plan.rows*row-gap)
        function drop(key, px, py) {
            const i=plan.boxes.findIndex(b=>px>=b.x*cell && px<(b.x+b.w)*cell && py>=b.y*row && py<(b.y+b.h)*row);
            if(i>=0 && root.entries[i]!==key)ControlLayout.moveTile(key,ControlLayout.tiles.indexOf(root.entries[i]));
        }
        Repeater {
            id: tileRepeater
            model:ScriptModel {values:root.entries}
            delegate:ActionTile {
                id: tile
                face: tileFace
                required property string modelData
                required property int index
                readonly property var box:grid.plan.boxes[index] ?? {x:0,y:0,w:1,h:1}
                readonly property bool wide:box.w>1
                readonly property bool network:["wifi","ethernet","bluetooth","vpn"].includes(modelData)
                readonly property bool checked:root.editing?ControlLayout.shown(modelData):root.isOn(modelData)
                readonly property string caption:root.caption(modelData)
                readonly property var app:root.application(modelData)
                readonly property var report:ControlLayout.reports[modelData]
                readonly property color ink:!checked?Colours.palette.m3onSurface
                    :modelData==="nightLight"?Colours.palette.m3onTertiary
                    :["bluetooth","vpn"].includes(modelData)?ControlLayout.positiveInk:Colours.palette.m3onPrimary
                objectName:"quick-"+modelData
                x:box.x*grid.cell
                y:box.y*grid.row
                width:Math.max(1,box.w*grid.cell-grid.gap)
                height:box.h*grid.row-grid.gap
                z:drag.active?4:1
                radius:press.motionPressed ? Tokens.rounding.medium : Tokens.rounding.largeIncreased
                color:!checked?ControlLayout.raised:modelData==="nightLight"?ControlLayout.warm
                    :["bluetooth","vpn"].includes(modelData)?ControlLayout.positive:ControlLayout.primary
                border.width:root.editing && root.selection===modelData?3*Tokens.scale:0
                border.color:Colours.palette.m3primary
                opacity:root.editing && !checked?0.64:1
                transform:[
                    Translate {x:drag.active?drag.translation.x:0;y:drag.active?drag.translation.y:0},
                    ButtonPress {input:press;down:press.motionPressed && !drag.active}
                ]
                Behavior on radius {Anim {type:Anim.FastSpatial}}
                Behavior on x {Anim {type:Anim.FastSpatial}}
                Behavior on y {Anim {type:Anim.FastSpatial}}
                StateLayer {
                    id:press
                    color:tile.ink
                    keyboardFocusable:true
                    acceptedButtons:Qt.LeftButton|Qt.RightButton
                    Accessible.name:root.title(tile.modelData)
                    Accessible.description:tile.caption
                    hintText:root.title(tile.modelData)+(tile.caption?" · "+tile.caption:"")+"\n"+Tr.tr("Right-click for more actions")
                    onClicked:event=>{
                        if(root.editing)root.selection=tile.modelData;
                        else if(event?.button===Qt.RightButton)root.expand(tile.modelData);
                        else root.invoke(tile.modelData);
                    }
                    Keys.onMenuPressed:if(!root.editing)root.expand(tile.modelData)
                }
                DragHandler {
                    id:drag
                    enabled:root.editing
                    target:null
                    onActiveChanged:{
                        if(active)root.selection=tile.modelData;
                        else if(root.editing) grid.drop(tile.modelData,tile.x+centroid.pressPosition.x+translation.x,tile.y+centroid.pressPosition.y+translation.y);
                    }
                }
                GridLayout {
                    id: tileFace
                    anchors.centerIn:parent
                    width:Math.max(1,parent.width-2*(tile.wide?Tokens.padding.medium:Tokens.padding.small))
                    columns:tile.wide?3:1
                    columnSpacing:Tokens.spacing.small
                    rowSpacing:Tokens.spacing.extraSmall
                    MaterialIcon {
                        visible:!tile.app
                        Layout.alignment:Qt.AlignCenter
                        text:tile.modelData==="camera" && tile.checked?"videocam_off":tile.modelData==="mic" && !tile.checked?"mic_off":root.symbols[tile.modelData]??"apps"
                        fontStyle:tile.wide?Tokens.font.icon.extraLarge:Tokens.font.icon.large
                        color:tile.ink
                    }
                    Image {
                        visible:!!tile.app
                        Layout.alignment:Qt.AlignCenter
                        Layout.preferredWidth:26*Tokens.scale
                        Layout.preferredHeight:26*Tokens.scale
                        source:tile.app?Quickshell.iconPath(tile.app.icon):""
                        asynchronous:true
                        sourceSize:Qt.size(64,64)
                    }
                    ColumnLayout {
                        Layout.fillWidth:true
                        Layout.minimumWidth:0
                        spacing:0
                        StyledText {
                            Layout.fillWidth:true
                            text:root.title(tile.modelData)
                            textFormat:Text.PlainText
                            horizontalAlignment:tile.wide?Text.AlignLeft:Text.AlignHCenter
                            font:tile.wide?Tokens.font.title.medium:Tokens.font.label.large
                            fontSizeMode: tile.wide ? Text.FixedSize : Text.HorizontalFit
                            minimumPixelSize: Math.round(14 * Tokens.scale)
                            maximumLineCount: 1
                            color:tile.ink
                            elide:Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth:true
                            visible:!!tile.caption && (tile.wide || !!tile.report)
                            text:tile.caption
                            textFormat:Text.PlainText
                            color:tile.ink
                            font:Tokens.font.body.small
                            elide:Text.ElideRight
                            horizontalAlignment:tile.wide?Text.AlignLeft:Text.AlignHCenter
                        }
                    }
                    Item {
                        visible:tile.wide
                        Layout.preferredWidth:tile.network?34*Tokens.scale:0
                        Layout.preferredHeight:34*Tokens.scale
                        IconButton {
                            anchors.centerIn:parent
                            visible:tile.network && !root.editing
                            icon:"chevron_right"
                            type:IconButton.Text
                            inactiveOnColour:tile.ink
                            Accessible.name:root.title(tile.modelData)
                            onClicked:root.expand(tile.modelData)
                        }
                    }
                }
                Rectangle {
                    visible:Number.isFinite(tile.report?.progress)
                    anchors.bottom:parent.bottom
                    anchors.bottomMargin:Tokens.padding.small
                    anchors.horizontalCenter:parent.horizontalCenter
                    width:parent.width*0.76;height:4*Tokens.scale;radius:height/2
                    color:Colours.palette.m3outlineVariant
                    Rectangle {height:parent.height;radius:height/2;width:parent.width*(tile.report?.progress??0);color:Colours.palette.m3primary}
                }
            }
        }
    }
    WidgetReveal {
        id: transition
        objectName: "controlWidgetReveal"
        expanded: !!root.detail
        sourceTile: root.selectedTile
        sourceFace: root.selectedFace
        sourceRect: root.tileRect
        finalWidth: root.width
        finalHeight: sheetLoader.implicitHeight
        Loader {
            id: sheetLoader
            width: root.width
            active: !!root.detail || transition.progress > 0
            sourceComponent: detailSheet
        }
    }
    Component {
        id: detailSheet
        ShellSurface {
            id: sheet
            implicitHeight:details.implicitHeight+2*inset
            ColumnLayout {
                id:details
                anchors.fill:parent
                anchors.margins:sheet.inset
                spacing:sheet.gap
                RowLayout {
                    id: detailHeader
                    IconButton {icon:"arrow_back";onClicked:root.detail=""}
                    StyledText {
                        Layout.fillWidth:true
                        text:root.networkDetail ? Tr.tr("Network") : root.title(root.shownDetail)
                        font:Tokens.font.title.medium
                        textFormat:Text.PlainText
                        elide:Text.ElideRight
                    }
                    IconButton {
                        icon:"edit"
                        Accessible.name:Tr.tr("Edit layout")
                        hintText:Accessible.name
                        onClicked:root.editRequested(root.shownDetail)
                    }
                }
                FeatureError {id: detailError; error:root.failure}
                RowButton {
                    id: providerAction
                    visible:!root.networkDetail || (root.shownDetail==="vpn" && !!VPN.selectedProvider)
                    icon:root.symbols[root.shownDetail]??"open_in_new"
                    text:ControlLayout.isApp(root.shownDetail)?Tr.tr("Open application"):root.title(root.shownDetail)
                    subtext:root.caption(root.shownDetail)
                    trailingIcon:root.isOn(root.shownDetail)?"toggle_on":""
                    onClicked:root.invoke(root.shownDetail)
                }
                Repeater {
                    model:root.shownDetail==="bluetooth"?root.devices:[]
                    RowButton {
                        required property var modelData
                        text:modelData.name
                        icon:"bluetooth"
                        trailingIcon:modelData.connected?"link_off":"link"
                        hint:modelData.connected?Tr.tr("Disconnect"):Tr.tr("Connect")
                        disabled:modelData.state===BluetoothDeviceState.Connecting || modelData.state===BluetoothDeviceState.Disconnecting
                        onClicked:modelData.connected=!modelData.connected
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    active: root.networkDetail
                    visible: active
                    sourceComponent: Popouts.Network {
                        availableHeight: root.detailHeightLimit - 2 * sheet.inset - detailHeader.implicitHeight
                            - hideAction.implicitHeight - 2 * details.spacing
                            - (providerAction.visible ? providerAction.implicitHeight + details.spacing : 0)
                            - (detailError.visible ? detailError.implicitHeight + details.spacing : 0)
                        onCloseRequested: root.screenState.session = false
                    }
                }
                Repeater {
                    model:root.shownDetail==="keepAwake"?[15,30,60,120]:[]
                    RowButton {
                        required property int modelData
                        text:Tr.tr("Stay awake for %1 minutes").arg(modelData)
                        icon:"schedule"
                        onClicked:{DesktopJobs.request("comfort.awake",{minutes:modelData});root.detail="";}
                    }
                }
                Repeater {
                    model:root.shownDetail==="draw"?["undo","clear"]:root.shownDetail==="screenshot"?["freeze","ocr","qr","circle"]:[]
                    RowButton {
                        required property string modelData
                        text:Tr.tr(({undo:"Undo stroke",clear:"Clear drawing",freeze:"Screenshot frozen region",ocr:"Copy text from screen",qr:"Read QR code",circle:"Circle to Search"})[modelData])
                        icon:"arrow_forward"
                        onClicked:root.tool(modelData)
                    }
                }
                Repeater {
                    model:root.application(root.shownDetail)?.actions??[]
                    RowButton {
                        required property var modelData
                        text:modelData.name
                        icon:"open_in_new"
                        onClicked:{
                            const app = root.application(root.shownDetail);
                            root.screenState.session=false;
                            if(app?.actions.includes(modelData))Launcher.Apps.launchDesktopEntry(modelData,app.id);
                        }
                    }
                }
                RowButton {
                    visible: !root.networkDetail
                    text:Tr.tr("Open settings")
                    icon:"tune"
                    trailingIcon:"chevron_right"
                    onClicked:root.settings(root.shownDetail)
                }
                RowButton {
                    id: hideAction
                    text:Tr.tr("Hide from panel")
                    icon:"visibility_off"
                    onClicked:{ControlLayout.flip(root.shownDetail);root.detail="";}
                }
            }
        }
    }
}
