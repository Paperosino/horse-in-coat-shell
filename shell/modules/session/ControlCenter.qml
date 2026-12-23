pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.Blobs
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.utils
import qs.modules.extensions as Extensions
import qs.components
import qs.components.controls
import qs.components.images
import qs.modules.nexus.common
import qs.modules.utilities as Utilities
import qs.modules.nexus

FocusScope {
    id: root
    objectName:"unifiedCenter"
    property bool editing:false
    readonly property bool joined:ControlLayout.shown("identity") && ControlLayout.shown("actions")
        && ControlLayout.order.indexOf("identity")+1===ControlLayout.order.indexOf("actions") && width>444*Tokens.scale
    property bool mixerOpen:false
    property bool powerOpen:false
    property string selectedTile:""
    property string expandedTile:""
    property var backup
    function edit(key) {
        backup=ControlLayout.snapshot();
        selectedTile=key;
        expandedTile="";
        editing=true;
        scroll.contentY=0;
    }
    function finish(cancel) {
        if(cancel && backup){ControlLayout.load(backup);ControlLayout.save();}
        editing=false;
        backup=null;
        scroll.contentY=0;
    }
    PersistentProperties {
        id:recordOptions
        reloadableId:"controlCenterRecording"
        property bool sound:false
        property bool region:false
        property bool recordingListExpanded:true
        property string recordingConfirmDelete:""
    }
    onRunningChanged:if(!running){
        recordOptions.recordingConfirmDelete="";
        if(editing)finish(false);
        expandedTile="";
    }
    required property ScreenState screenState
    required property bool running
    required property real maxWidth
    required property real maxHeight
    implicitWidth: Math.min(maxWidth,650*Tokens.scale)
    implicitHeight: Math.min(maxHeight,body.implicitHeight+header.implicitHeight+Tokens.spacing.medium+2*Tokens.padding.large)
    enabled: running
    focus: running
    Keys.onEscapePressed: dismiss()
    function dismiss() {
        if(recordOptions.recordingConfirmDelete)recordOptions.recordingConfirmDelete="";
        else if(editing)finish(true);
        else if(expandedTile)expandedTile="";
        else if(powerOpen)powerOpen=false;
        else screenState.session=false;
    }
    function execute(action) {
        if (!running || !screenState.session) return;
        screenState.session=false;
        if (action==="lock") {
            SessionManager.lockRequested();
            return;
        }
        const command=Config.session.commands[action];
        if (command.length && !SessionManager.exec(command)) CUtils.execDetached(command);
    }
    // Keep the sheet and its edge attachment in one outline-free field.
    // Neither the dock nor the desktop frame participates in this group.
    property real edgeGap: -1
    property bool attachLeft: false
    BlobGroup {
        id: sheetGroup
        color: ControlLayout.panel
        smoothing: root.Tokens.rounding.extraLarge
        cornerFill: false
    }
    BlobRect {
        // Keep both end caps outside the circular blend so it sees two straight edges.
        readonly property real overlap: edgeField.visible ? root.edgeGap + edgeField.reach : 0
        anchors.fill: parent
        anchors.leftMargin: root.attachLeft ? -overlap : 0
        anchors.rightMargin: root.attachLeft ? 0 : -overlap
        group: sheetGroup
        radius: Tokens.rounding.extraLarge
        topRightRadius: edgeField.visible && !root.attachLeft ? 0 : radius
        bottomRightRadius: topRightRadius
        topLeftRadius: edgeField.visible && root.attachLeft ? 0 : radius
        bottomLeftRadius: topLeftRadius
    }
    BlobRect {
        id: edgeField
        readonly property real reach: Math.max(32 * Tokens.scale, Tokens.rounding.extraLarge + Tokens.scale)
        visible: root.edgeGap >= 0 && root.edgeGap <= reach && root.height > 0
        group: visible ? sheetGroup : null
        implicitWidth: reach
        implicitHeight: root.height + 2 * reach
        x: root.attachLeft ? -root.edgeGap - reach : root.width + root.edgeGap
        y: -reach
        radius: 0
    }
    // The two header actions share a liquid outline as the editor opens.
    BlobGroup {
        id: headerGroup
        color: ControlLayout.raised
        smoothing: root.Tokens.rounding.medium
        cornerFill: false
    }
    BlobRect {
        group: headerGroup
        x: header.x + editButton.x
        y: header.y + editButton.y
        implicitWidth: editButton.width
        implicitHeight: editButton.height
        radius: height / 2
        Behavior on x { Anim { type: Anim.FastSpatial } }
    }
    BlobRect {
        group: headerGroup
        x: header.x + settingsButton.x
        y: header.y + settingsButton.y
        implicitWidth: settingsButton.width
        implicitHeight: settingsButton.height
        radius: height / 2
        Behavior on x { Anim { type: Anim.FastSpatial } }
    }
    RowLayout {
        id:header
        anchors.left:parent.left
        anchors.right:parent.right
        anchors.top:parent.top
        anchors.margins:Tokens.padding.large
        StyledText {
            Layout.fillWidth:true
            Layout.minimumWidth:0
            text:root.editing?Tr.tr("Edit layout"):Tr.tr("Control center")
            font:Tokens.font.title.builders.large.weight(Font.Bold).build()
            wrapMode:Text.Wrap
        }
        IconButton {
            id: editButton
            objectName:"centerEdit"
            icon:root.editing?"done":"edit"
            type:root.editing?IconButton.Filled:IconButton.Tonal
            disabled:!ControlLayout.ready
            hintText:Accessible.name
            Accessible.name:root.editing?Tr.tr("Done"):Tr.tr("Edit layout")
            onClicked:if(root.editing)root.finish(false);else root.edit("")
        }
        IconButton {
            id: settingsButton
            icon:root.editing?"undo":"settings"
            type:IconButton.Tonal
            inactiveColour:ControlLayout.raised
            inactiveOnColour:Colours.palette.m3onSurface
            hintText:Accessible.name
            Accessible.name:root.editing?Tr.tr("Cancel"):Tr.tr("Panel settings")
            onClicked:{
                if(root.editing)root.finish(true);
                else{root.screenState.session=false;WindowFactory.openPage("panels");}
            }
        }
        IconButton {
            icon:"close"
            visible:root.editing
            type:IconButton.Text
            onClicked:root.screenState.session=false
        }
    }
    Flickable {
        id:scroll
        onMovementStarted: tileScroll.stop()
        Anim {
            id: tileScroll
            target: scroll
            property: "contentY"
            type: Anim.DefaultEffects
        }
        anchors.top:header.bottom
        anchors.left:parent.left
        anchors.right:parent.right
        anchors.bottom:parent.bottom
        anchors.margins:Tokens.padding.large
        anchors.rightMargin:Tokens.padding.large - Tokens.spacing.small
        anchors.topMargin:Tokens.spacing.medium
        clip:true
        contentWidth:width
        contentHeight:body.implicitHeight
        boundsBehavior:Flickable.StopAtBounds
        StyledScrollBar.vertical:StyledScrollBar {flickable:scroll;shouldBeActive:true}
        ColumnLayout {
            id:body
            width:scroll.width - Tokens.spacing.small
            spacing:(root.screenState.withVitals && root.maxHeight < 800 * Tokens.scale ? Tokens.spacing.extraSmall : Tokens.spacing.small)*ControlLayout.unit
            FeatureError { error:ControlLayout.error }
            Loader {
                active:root.editing
                Layout.minimumWidth:0
                visible:active
                Layout.fillWidth:true
                sourceComponent:ControlEditor {initialTile:root.selectedTile}
            }
            Repeater {
                model:ControlLayout.order
                Loader {
                    required property string modelData
                    Layout.fillWidth:true
                    active:!root.editing && (modelData !== "vitals" || root.screenState.withVitals) && ControlLayout.shown(modelData) && !(modelData==="identity" && root.joined)
                    visible:active
                    Layout.bottomMargin:implicitHeight>0?0:-body.spacing
                    Layout.minimumWidth:0
                    sourceComponent:({recorder:recorderBlock,identity:identityBlock,pluginCards:pluginBlock,vitals:vitalsBlock, switches:switchesBlock, volume:volumeBlock,
                        mixer:mixerBlock, brightness:brightnessBlock, actions:actionsBlock, media:mediaBlock})[modelData]
                }
            }
        }
    }
    Component {
        id:vitalsBlock
        ColumnLayout {
            Vitals { running:root.running }
        }
    }
    Component {
        id:switchesBlock
        ControlTiles {
            id:tiles
            detailHeightLimit: root.maxHeight - header.implicitHeight - Tokens.spacing.medium - 2 * Tokens.padding.large
            compactHeight: root.maxHeight < 800 * Tokens.scale && root.screenState.withVitals
            screenState:root.screenState
            onEditRequested:key=>root.edit(key)
            onDetailChanged:{
                root.expandedTile=detail;
                tileScroll.stop();
                if (detail) Qt.callLater(() => {
                    if (!tiles || !tiles.detail || scroll.moving) return;
                    tileScroll.to = Math.min(Math.max(0, scroll.contentHeight - scroll.height), tiles.mapToItem(body, 0, 0).y);
                    tileScroll.start();
                });
            }
            Connections {
                target:root
                function onExpandedTileChanged(){if(!root.expandedTile)tiles.detail="";}
            }
        }
    }
    Utilities.RecordingDeleteModal {
        z:20
        props:recordOptions
        deformMatrix:Qt.matrix4x4(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1)
    }
    Component {
        id:recorderBlock
        ControlRecorder {screenState:root.screenState;props:recordOptions}
    }
    Component {
        id:volumeBlock
        ColumnLayout {
            Level {
                visible: !!Audio.sink?.audio
                mixerButton:ControlLayout.shown("mixer")
                title:Tr.tr("Volume")
                icon:"volume_up"
                node:Audio.sink
            }
        }
    }
    Component {
        id:mixerBlock
        ColumnLayout {
            SettingsCard {
                id:mixer
                title:Tr.tr("Audio mixer")
                icon:"tune"
                visible:root.mixerOpen || expansionExtent > 0 || (!ControlLayout.shown("volume") && !!Audio.sink?.audio) || (!Audio.sink?.audio && !!Audio.source?.audio)
                collapsible:true
                expanded:root.mixerOpen
                expansionHandler:value=>root.mixerOpen=value
                Loader {
                    active:(mixer.expanded || mixer.expansionExtent > 0) && root.running
                    Layout.fillWidth:true
                    sourceComponent:ColumnLayout {
                        AudioDeviceList {
                            nodes:Audio.sinks
                            currentId:Audio.sink?.id ?? -1
                            iconName:"speaker"
                            placeholderText:Tr.trCtx("No output devices", "no audio outputs")
                            placeholderIcon:"speaker"
                            onSelected: node=>Audio.setAudioSink(node)
                        }
                        Level {
                            title:Tr.tr("Microphone")
                            icon:"mic"
                            node:Audio.source
                            visible:!!node?.audio
                        }
                        AudioDeviceList {
                            nodes:Audio.sources
                            currentId:Audio.source?.id ?? -1
                            iconName:"mic"
                            placeholderText:Tr.trCtx("No input devices", "no audio inputs")
                            placeholderIcon:"mic_off"
                            onSelected: node=>Audio.setAudioSource(node)
                        }
                        Repeater {
                            model:Audio.streams
                            Level {
                                required property var modelData
                                node:modelData
                                icon:"music_note"
                                title:Audio.getStreamName(node)
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id:brightnessBlock
        ColumnLayout {
            Repeater {
                model:Brightness.monitors
                Level {
                    required property var modelData
                    visible:modelData.ready
                    title:Tr.tr("Brightness")+" · "+modelData.modelData.name
                    icon:"brightness_6"
                    monitor:modelData
                }
            }
        }
    }
    Component {
        id:actionsBlock
        ColumnLayout {
            spacing:Tokens.spacing.small
            Rectangle {
                Layout.fillWidth:true
                Layout.topMargin:Tokens.spacing.extraSmall
                implicitHeight:Tokens.scale
                color:Colours.palette.m3outlineVariant
            }
            Item {
                Layout.fillWidth: true
                implicitHeight: powerRow.implicitHeight
                BlobGroup {
                    id: powerGroup
                    color: ControlLayout.raised
                    smoothing: root.Tokens.rounding.medium
                    cornerFill: false
                }
                Repeater {
                    model: [lockButton, sleepButton, powerButton]
                    BlobRect {
                        required property var modelData
                        group: modelData.visible ? powerGroup : null
                        x: powerRow.x + modelData.x
                        y: powerRow.y + modelData.y
                        implicitWidth: modelData.width
                        implicitHeight: modelData.height
                        radius: height / 2
                    }
                }
                RowLayout {
                    id: powerRow
                    anchors.fill: parent
                    spacing:Tokens.spacing.extraSmall
                    Loader {active:root.joined;visible:active;Layout.fillWidth:true;Layout.minimumWidth:0;sourceComponent:identityBlock}
                    Item {Layout.fillWidth:true;visible:!root.joined}
                    IconButton {
                        id: lockButton
                        visible:ControlLayout.shown("lock")
                        icon:"lock"
                        type:IconButton.Tonal
                        inactiveColour:ControlLayout.raised
                        inactiveOnColour:Colours.palette.m3onSurface
                        hintText:Tr.tr("Lock")
                        onClicked:root.execute("lock")
                    }
                    IconButton {
                        id: sleepButton
                        visible:ControlLayout.shown("suspend")
                        icon:"bedtime"
                        type:IconButton.Tonal
                        inactiveColour:ControlLayout.raised
                        inactiveOnColour:Colours.palette.m3onSurface
                        hintText:Tr.tr("Suspend")
                        Accessible.name:hintText
                        onClicked:root.execute("suspend")
                    }
                    IconButton {
                        id: powerButton
                        icon:root.powerOpen?"expand_less":"power_settings_new"
                        type:IconButton.Tonal
                        inactiveColour:ControlLayout.raised
                        inactiveOnColour:Colours.palette.m3error
                        Accessible.name:Tr.tr("Session")
                        hintText:Accessible.name
                        objectName: "centerPower"
                        onClicked: root.powerOpen = !root.powerOpen
                    }
                }
            }
            ControlReveal {
                id: powerActions
                expanded: root.powerOpen
                function ensureVisible() {
                    if (!expanded || scroll.moving || !visible) return;
                    const bottom = mapToItem(body, 0, height).y;
                    scroll.contentY = Math.max(scroll.contentY, Math.min(bottom, scroll.contentHeight) - scroll.height);
                }
                onProgressChanged: if (expanded) Qt.callLater(ensureVisible)
                content: ColumnLayout {
                    spacing: Tokens.spacing.small
                    StyledText {
                        Layout.fillWidth:true
                        text:Tr.tr("Hold for 0.8 seconds to confirm. Space and Enter also work.")
                        font:Tokens.font.body.small
                        wrapMode:Text.Wrap
                    }
                    AdaptiveActions {
                        maximumColumns: 6
                        minimumCell: 160 * Tokens.scale
                        Repeater {
                            model:["lock","suspend","hibernate","logout","reboot","shutdown"]
                            HoldAction {
                                required property string modelData
                                required property int index
                                Layout.fillHeight: true
                                visible:ControlLayout.shown(modelData)
                                objectName:"hold-"+modelData
                                label:[Tr.tr("Lock"),Tr.tr("Suspend"),Tr.tr("Hibernate"),Tr.tr("Log out"),Tr.tr("Restart"),Tr.tr("Power off")][index]
                                icon:index===0 ? "lock" : Config.session.icons[modelData]
                                onConfirmed:root.execute(modelData)
                                onActiveFocusChanged: if (activeFocus) {
                                    const y=mapToItem(body,0,0).y;
                                    scroll.contentY=Math.max(0,Math.min(y,Math.max(scroll.contentY,y+height-scroll.height)));
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id:identityBlock
        RowLayout {
            spacing:Tokens.spacing.medium
            Item {
                implicitWidth:46*Tokens.scale
                implicitHeight:implicitWidth
                StyledClippingRect {
                    anchors.fill:parent
                    radius:height/2
                    color:ControlLayout.raised
                    StyledText {
                        visible:profile.status!==Image.Ready
                        anchors.centerIn:parent
                        text:SysInfo.user.slice(0,1).toUpperCase()
                        font:Tokens.font.title.medium
                    }
                    Image {
                        anchors.fill:parent
                        visible:profile.status!==Image.Ready
                        source:visible && Wallpapers.actualCurrent?Paths.fileUrl(Wallpapers.actualCurrent):""
                        sourceSize:Qt.size(96,96)
                        fillMode:Image.PreserveAspectCrop
                        asynchronous:true
                    }
                    ProfileImage {id:profile;anchors.fill:parent}
                }
                Rectangle {
                    visible:Nmcli.isConnected
                    anchors.bottom:parent.bottom
                    anchors.right:parent.right
                    width:14*Tokens.scale;height:width;radius:width/2
                    border.width:2*Tokens.scale
                    border.color:ControlLayout.panel
                    color:ControlLayout.positive
                }
            }
            ColumnLayout {
                Layout.fillWidth:true
                Layout.minimumWidth:0
                spacing:0
                StyledText {Layout.fillWidth:true;elide:Text.ElideRight;text:SysInfo.user;font:Tokens.font.title.medium}
                StyledText {Layout.fillWidth:true;elide:Text.ElideRight;text:SysInfo.hostname;color:Colours.palette.m3onSurfaceVariant;font:Tokens.font.body.small}
            }
        }
    }
    Component {
        id:pluginBlock
        ColumnLayout {
            Repeater {
                model:ScriptModel { values:ControlLayout.panels.filter(id=>!ControlLayout.disabledPlugins.includes(id)) }
                Extensions.PluginSlot {
                    required property string modelData
                    Layout.fillWidth:true
                    Layout.minimumWidth:0
                    objectName:"control-plugin-"+modelData
                    pluginId:modelData
                    slot:"panel"
                    visible:status===Loader.Ready
                    onLoaded: {
                        if ("screen" in loadedWidget) loadedWidget.screen=root.screenState.modelData;
                        if ("screenName" in loadedWidget) loadedWidget.screenName=root.screenState.modelData.name;
                    }
                }
            }
        }
    }
    Component {
        id:mediaBlock
        Loader {
            active:!!Players.active && ControlLayout.parts.media.some(key=>ControlLayout.shown(key))
            sourceComponent:GridLayout {
                columns:width>420*Tokens.scale ? 2 : 1
                RowLayout {
                    visible:ControlLayout.shown("mediaArtwork") || ControlLayout.shown("mediaTrack")
                    Layout.fillWidth:true
                    Loader {
                        active:ControlLayout.shown("mediaArtwork")
                        visible:active && (item as Image)?.status===Image.Ready
                        sourceComponent:Image {
                            source:Players.getArtUrl(Players.active)
                            asynchronous:true
                            sourceSize:Qt.size(144,144)
                            width:56*Tokens.scale
                            height:width
                            fillMode:Image.PreserveAspectCrop
                            clip:true
                        }
                    }
                    StyledText {
                        visible:ControlLayout.shown("mediaTrack")
                        Layout.fillWidth:true
                        Layout.minimumWidth:0
                        text:[Players.active?.trackTitle || Tr.tr("Unknown title"),Players.active?.trackArtist].filter(Boolean).join(" · ")
                        elide:Text.ElideRight
                    }
                }
                RowLayout {
                    visible:ControlLayout.shown("mediaTransport")
                    IconButton {icon:"skip_previous";enabled:!!Players.active?.canGoPrevious;onClicked:Players.active?.previous()}
                    IconButton {icon:Players.active?.isPlaying ? "pause" : "play_arrow";enabled:!!Players.active?.canTogglePlaying;onClicked:Players.active?.togglePlaying()}
                    IconButton {icon:"skip_next";enabled:!!Players.active?.canGoNext;onClicked:Players.active?.next()}
                }
            }
        }
    }
    component Level: ShellSurface {
        id:level
        property bool mixerButton:false
        property bool precise:false
        required property string title
        required property string icon
        property var node:null
        property var monitor:null
        readonly property real amount: monitor ? monitor.brightness : node?.audio?.volume ?? 0
        readonly property real maximum: monitor ? 1 : GlobalConfig.services.maxVolume
        function setAmount(value) {
            if (!root.running || !Number.isFinite(value)) return;
            if (monitor) monitor.setBrightness(value);
            else if (node?.ready && node.audio) node.audio.volume=Math.max(0,Math.min(maximum,value));
        }
        Layout.fillWidth:true
        radius:height/2
        implicitHeight:line.implicitHeight+2*Tokens.padding.extraSmall
        color:ControlLayout.raised
        RowLayout {
            id:line
            anchors.fill:parent
            anchors.margins:Tokens.padding.extraSmall
            spacing:Tokens.spacing.small
            IconButton {
                type:IconButton.Text
                font:Tokens.font.icon.large
                icon:level.node?.audio?.muted?"volume_off":level.icon
                Accessible.name:level.monitor?level.title:Tr.tr("Mute")
                hintText:level.title
                onClicked:{
                    if(level.monitor)level.precise=!level.precise;
                    else if(level.node!==Audio.source || !Audio.privacyMuted)Audio.setStreamMuted(level.node,!level.node.audio.muted);
                }
            }
            StyledSlider {
                Layout.fillWidth:true
                Layout.minimumWidth:0
                Accessible.name:level.title
                Layout.preferredHeight:16*Tokens.scale
                fgColour:ControlLayout.primary
                bgColour:Colours.palette.m3outlineVariant
                value:level.amount
                to:level.maximum
                onInteraction:v=>level.setAmount(v)
            }
            TextButton {
                visible:!level.precise
                type:TextButton.Text
                font:Tokens.font.label.large
                inactiveOnColour:Colours.palette.m3onSurface
                text:Math.round(level.amount*100)+"%"
                hintText:level.title
                onClicked:level.precise=true
            }
            StyledSpinBox {
                visible:level.precise
                Accessible.name:level.title
                from:0
                to:Math.round(level.maximum*100)
                value:Math.round(level.amount*100)
                onValueModified:level.setAmount(value/100)
            }
            IconButton {
                visible:level.precise || level.mixerButton
                icon:level.precise?"check":root.mixerOpen?"expand_less":"chevron_right"
                type:IconButton.Tonal
                Accessible.name:level.precise?Tr.tr("Done"):Tr.tr("Audio mixer")
                hintText:Accessible.name
                onClicked:if(level.precise)level.precise=false;else root.mixerOpen=!root.mixerOpen
            }
        }
    }
}
