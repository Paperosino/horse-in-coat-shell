pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.Services
import Hyprstack.I18n
import qs.services
import qs.components
import qs.components.controls
import qs.modules.nexus.common

ColumnLayout {
    id: root
    Layout.minimumWidth:0
    property string initialTile:""
    property string selected:"vitals"
    property int page: initialTile ? 1 : 0
    spacing:Tokens.spacing.small
    readonly property var labels: ({
        recorder:"Screen recording", identity:"User and computer", pluginCards:"Plugin cards", ethernet:"Ethernet",
        homeFolder:"Home folder", screenshot:"Take a screenshot", nightLight:"Night light", keepAwake:"Keep awake",mediaArtwork:"Cover art",
        mediaTrack:"Track title",mediaTransport:"Playback controls",
        vitals:"System resources", switches:"Quick toggles", volume:"Volume",
        mixer:"Audio mixer", brightness:"Brightness", media:"Media", actions:"Session",
        cpu:"CPU", temperature:"Temperature", memory:"Memory", disk:"Disk", gpu:"GPU",
        network:"Network", battery:"Battery", graph:"Live graph", lock:"Lock",
        suspend:"Suspend", hibernate:"Hibernate", logout:"Log out", reboot:"Restart", shutdown:"Power off",
        wifi:"Wi-Fi", bluetooth:"Bluetooth", mic:"Microphone", settings:"Settings", gameMode:"Game mode",
        dnd:"Do not disturb", presentation:"Presentation mode", camera:"Camera", vpn:"VPN"
    })
    enabled:ControlLayout.ready
    Flow {
        Layout.fillWidth:true
        spacing:Tokens.spacing.small
        Repeater {
            model:[Tr.tr("Blocks"),Tr.tr("Quick toggles"),Tr.tr("Applets")]
            IconTextButton {
                required property int index
                required property string modelData
                icon:["view_agenda","grid_view","extension"][index]
                text:modelData
                type:root.page===index?IconTextButton.Filled:IconTextButton.Tonal
                onClicked:root.page=index
            }
        }
    }
    StyledText {
        visible:root.page===0
        Layout.fillWidth:true
        wrapMode:Text.Wrap
        text:Tr.tr("Drag blocks to reorder. Select a block to edit its contents.")
    }
    ColumnLayout {
        id: preview
        visible:root.page===0
        Layout.fillWidth:true
        Layout.minimumWidth:0
        Layout.alignment:Qt.AlignHCenter
        spacing:Tokens.spacing.small
        Repeater {
            model:ControlLayout.order
            StyledRect {
                id:tile
                required property string modelData
                required property int index
                Layout.fillWidth:true
                Layout.minimumWidth:0
                implicitHeight:row.implicitHeight+Tokens.padding.medium
                readonly property var symbols: ({recorder:"videocam",identity:"person",vitals:"monitor_heart",switches:"tune",
                    volume:"volume_up",mixer:"equalizer",brightness:"brightness_6",media:"music_note",
                    pluginCards:"extension",actions:"power_settings_new"})
                radius:Tokens.rounding.medium
                z:drag.active ? 1 : 0
                readonly property bool selected: root.selected === modelData
                readonly property color ink: selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                color:selected ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                transform:Translate {y:drag.active ? drag.translation.y : 0}
                RowLayout {
                    id:row
                    anchors.fill:parent
                    anchors.margins:Tokens.padding.small
                    MaterialIcon {text:"drag_indicator";color:tile.ink}
                    MaterialIcon {text:tile.symbols[tile.modelData];color:tile.ink}
                    StyledText {
                        Layout.fillWidth:true
                        Layout.minimumWidth:0
                        text:Tr.tr(root.labels[tile.modelData])
                        color:tile.ink
                        elide:Text.ElideRight
                        opacity:ControlLayout.shown(tile.modelData) ? 1 : 0.55
                    }
                    BlockPreview {
                        block:tile.modelData
                        visible:preview.width>520*Tokens.scale
                        Layout.preferredWidth:Math.min(preview.width*0.33,148*Tokens.scale)
                        Layout.preferredHeight:26*Tokens.scale
                        opacity:ControlLayout.shown(block) ? 1 : 0.28
                    }
                    IconButton {
                        type:IconButton.Text
                        inactiveOnColour:tile.ink
                        disabledOnColour:Qt.alpha(tile.ink, 0.38)
                        icon:"arrow_upward"
                        disabled:tile.index===0
                        onClicked:ControlLayout.move(tile.modelData,tile.index-1)
                    }
                    IconButton {
                        type:IconButton.Text
                        inactiveOnColour:tile.ink
                        disabledOnColour:Qt.alpha(tile.ink, 0.38)
                        icon:"arrow_downward"
                        disabled:tile.index===ControlLayout.order.length-1
                        onClicked:ControlLayout.move(tile.modelData,tile.index+1)
                    }
                    IconButton {
                        type:IconButton.Tonal
                        icon:ControlLayout.shown(tile.modelData) ? "visibility" : "visibility_off"
                        Accessible.name:Tr.tr(root.labels[tile.modelData])
                        onClicked:ControlLayout.flip(tile.modelData)
                    }
                }
                TapHandler {onTapped:{
                    root.selected=tile.modelData;
                    if(tile.modelData==="switches")root.page=1;
                    if(tile.modelData==="pluginCards")root.page=2;
                }}
                DragHandler {
                    id:drag
                    target:null
                    xAxis.enabled:false
                    onActiveChanged: {
                        if (active) root.selected=tile.modelData;
                        else {
                            const target=tile.index+Math.round(translation.y/(tile.height+preview.spacing));
                            if (target!==tile.index) ControlLayout.move(tile.modelData,target);
                        }
                    }
                }
            }
        }
    }
    // A scaled schematic only. Opening the editor never loads live sensors,
    // media or extension surfaces for a second time.
    component BlockPreview: Item {
        id:sample
        required property string block
        readonly property color accent:Colours.palette.m3primary
        readonly property color base:Colours.palette.m3outlineVariant
        readonly property var items:(ControlLayout.parts[block] ?? []).filter(key=>ControlLayout.shown(key))
        readonly property bool slider:block==="volume" || block==="brightness" || block==="mixer"
        Column {
            anchors.centerIn:parent
            visible:sample.slider
            spacing:Tokens.spacing.extraSmall
            Repeater {
                model:sample.block==="mixer" ? 3 : 1
                Rectangle {
                    required property int index
                    width:sample.width
                    height:sample.height*(sample.block==="mixer" ? 0.18 : 0.34)
                    radius:height/2
                    color:sample.base
                    Rectangle {
                        height:parent.height
                        width:parent.width*[0.64,0.32,0.8][parent.index]
                        radius:parent.radius
                        color:sample.accent
                    }
                }
            }
        }
        Row {
            anchors.centerIn:parent
            visible:sample.block==="vitals" && ControlLayout.shown("graph")
            spacing:2*Tokens.scale
            Repeater {
                model:[3,4,6,4,7,9,4,6,3,4,5,8,4,2]
                Rectangle {
                    required property int modelData
                    width:Math.max(1,(sample.width-28*Tokens.scale)/14)
                    height:sample.height*modelData/10
                    y:sample.height-height
                    radius:width/2
                    color:sample.accent
                }
            }
            height:sample.height
        }
        Row {
            anchors.centerIn:parent
            visible:sample.block==="actions" || sample.block==="switches" ||
                (sample.block==="vitals" && !ControlLayout.shown("graph"))
            spacing:2*Tokens.scale
            Repeater {
                model:sample.items
                Rectangle {
                    width:Math.max(1,Math.min(sample.height*0.72,sample.width/Math.max(1,sample.items.length)-2*Tokens.scale))
                    height:width
                    radius:sample.block==="actions" ? width/4 : width/2
                    color:sample.accent
                }
            }
        }
        RowLayout {
            anchors.fill:parent
            visible:["identity","media","pluginCards"].includes(sample.block)
            spacing:Tokens.spacing.extraSmall
            Rectangle {
                visible:sample.block!=="media" || ControlLayout.shown("mediaArtwork")
                implicitWidth:sample.height*0.85
                implicitHeight:implicitWidth
                radius:sample.block==="identity" ? width/2 : width/4
                color:sample.accent
            }
            Column {
                Layout.fillWidth:true
                visible:sample.block!=="media" || ControlLayout.shown("mediaTrack")
                spacing:Tokens.spacing.extraSmall
                Rectangle {width:parent.width*0.95;height:4*Tokens.scale;radius:height/2;color:sample.accent}
                Rectangle {width:parent.width*0.53;height:3*Tokens.scale;radius:height/2;color:sample.base}
            }
            MaterialIcon {visible:sample.block==="media" && ControlLayout.shown("mediaTransport");text:"play_arrow"}
        }
    }
    ControlTiles {
        id:tiles
        visible:root.page===1
        Layout.fillWidth:true
        editing:true
        selection:root.initialTile || ControlLayout.tiles[0]
    }
    ShellSurface {
        visible:root.page===1
        Layout.fillWidth:true
        implicitHeight:buttons.implicitHeight+2*inset
        Flow {
            id:buttons
            anchors.fill:parent
            anchors.margins:parent.inset
            spacing:Tokens.spacing.small
            TextButton {
                text:tiles.title(tiles.selection)
                isToggle:true
                checked:ControlLayout.shown(tiles.selection)
                onClicked:ControlLayout.flip(tiles.selection)
            }
            IconButton {
                icon:ControlLayout.shown(tiles.selection)?"visibility":"visibility_off"
                Accessible.name:Tr.tr("Toggle visibility")
                onClicked:ControlLayout.flip(tiles.selection)
            }
            IconButton {
                icon:"arrow_back"
                disabled:ControlLayout.tiles.indexOf(tiles.selection)<=0
                onClicked:ControlLayout.moveTile(tiles.selection,ControlLayout.tiles.indexOf(tiles.selection)-1)
            }
            IconButton {
                icon:"arrow_forward"
                disabled:ControlLayout.tiles.indexOf(tiles.selection)>=ControlLayout.tiles.length-1
                onClicked:ControlLayout.moveTile(tiles.selection,ControlLayout.tiles.indexOf(tiles.selection)+1)
            }
            Repeater {
                model:["1x1","2x1","2x2"]
                TextButton {
                    required property string modelData
                    type:ControlLayout.resized(tiles.selection)===modelData?TextButton.Filled:TextButton.Tonal
                    text:modelData.replace("x"," × ")
                    onClicked:ControlLayout.resize(tiles.selection,modelData)
                }
            }
        }
    }
    StyledText {
        visible:root.page===1
        Layout.fillWidth:true
        wrapMode:Text.Wrap
        text:Tr.tr("Drag tiles to move them. Select a tile to resize or hide it.")
        font:Tokens.font.body.small
    }
    ColumnLayout {
        Layout.fillWidth:true
        visible:root.page===2
        SectionHeader {text:Tr.tr("Plugin cards")}
        Repeater {
            model:ControlLayout.panels
            RowLayout {
                required property string modelData
                required property int index
                StyledText {
                    text:Plugins.byId(parent.modelData)?.name??parent.modelData
                    Layout.fillWidth:true
                    elide:Text.ElideRight
                    textFormat:Text.PlainText
                }
                IconButton {icon:"arrow_upward";disabled:parent.index===0;onClicked:ControlLayout.movePlugin(parent.modelData,-1)}
                IconButton {icon:"arrow_downward";disabled:parent.index===ControlLayout.panels.length-1;onClicked:ControlLayout.movePlugin(parent.modelData,1)}
                StyledSwitch {
                    checked:!ControlLayout.disabledPlugins.includes(parent.modelData)
                    onToggled:{
                        const id=parent.modelData;
                        ControlLayout.disabledPlugins=checked?ControlLayout.disabledPlugins.filter(k=>k!==id):[...ControlLayout.disabledPlugins,id];
                        ControlLayout.save();
                    }
                }
            }
        }
        StyledText {
            visible:ControlLayout.panels.length===0
            text:Tr.tr("No enabled plugins provide panel cards.")
            Layout.fillWidth:true
            wrapMode:Text.Wrap
        }
        SectionHeader {text:Tr.tr("Application tiles")}
        Repeater {
            model:ControlLayout.tiles.filter(k=>ControlLayout.isApp(k))
            RowButton {
                required property string modelData
                text:tiles.title(modelData)
                icon:"apps"
                trailingIcon:"remove_circle"
                subtext:Tr.tr("Unpin")
                onClicked:{tiles.selection="wifi";ControlLayout.unpin(modelData);}
            }
        }
        SearchBar {id:filter;Layout.fillWidth:true;placeholderText:Tr.tr("Find an installed application")}
        Repeater {
            id: matches
            model:root.page===2 && filter.text.trim()?ApplicationCatalogue.applications.values.filter(a=>a && !a.noDisplay
                && !ControlLayout.tiles.includes("app:"+a.id) && (a.name+" "+a.id+" "+(a.comment??"")+" "+(a.genericName??"")).toLowerCase().includes(filter.text.trim().toLowerCase())).slice(0,8):[]
            RowButton {
                required property var modelData
                text:modelData?.name??""
                subtext:modelData?.id??""
                icon:"add"
                disabled:ControlLayout.tiles.length>=64
                onClicked:{
                    const id=modelData.id;
                    ControlLayout.pin(id);
                    tiles.selection="app:"+id;
                    ControlLayout.resize(tiles.selection,"2x1");
                    root.page=1;
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: filter.text.trim().length > 0 && matches.count === 0
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            text: Tr.tr("No applications found. Try another name or description.")
        }
    }
    Flow {
        visible:root.page===0
        Layout.fillWidth:true
        spacing:Tokens.spacing.small
        Repeater {
            model:ControlLayout.parts[root.selected] ?? []
            TextButton {
                required property string modelData
                text:Tr.tr(root.labels[modelData])
                isToggle:true
                checked:ControlLayout.shown(modelData)
                onClicked:ControlLayout.flip(modelData)
            }
        }
    }
    GenericSettingRow {
        visible:root.page===0
        spec:({type:"choice",label:"Density",choices:[{value:"compact",label:"Compact"},{value:"normal",label:"Standard"},{value:"spacious",label:"Spacious"}]})
        value:ControlLayout.density
        onEdited:v=>{ControlLayout.density=v;ControlLayout.save();}
    }
    GenericSettingRow {
        visible:root.page===0
        z:1
        spec:({type:"choice",label:"Position", choices:ControlLayout.locations.map((value,i)=>({
            value,label:["Right","Top left","Top center","Top right","Center"][i]}))})
        value:ControlLayout.position
        onEdited:value=>{ControlLayout.position=value;ControlLayout.save();}
    }
    StepperRow {
        visible:root.page===0
        label:Tr.tr("Edge gap")
        from:0;to:96;value:ControlLayout.gap
        onMoved:v=>{ControlLayout.gap=v;ControlLayout.save();}
    }
    RowButton {text:Tr.tr("Reset layout");icon:"restart_alt";onClicked:{tiles.selection="wifi";ControlLayout.reset();}}
}
