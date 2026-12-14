pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.utils
import qs.modules.extensions as Extensions
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.utilities.cards as Cards

FocusScope {
    id: root
    property bool editing:false
    required property ScreenState screenState
    required property bool running
    required property real maxWidth
    required property real maxHeight
    implicitWidth: Math.min(maxWidth,688*Tokens.scale)
    implicitHeight: Math.min(maxHeight,body.implicitHeight+2*Tokens.padding.large)
    enabled: running
    focus: running
    Keys.onEscapePressed: screenState.session=false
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
    Flickable {
        id: scroll
        anchors.fill:parent
        anchors.margins:Tokens.padding.large
        clip:true
        contentWidth:width
        contentHeight:body.implicitHeight
        boundsBehavior:Flickable.StopAtBounds
        ColumnLayout {
            id:body
            width:scroll.width
            spacing:Tokens.spacing.medium
            RowLayout {
                StyledText {
                    Layout.fillWidth:true
                    text:Tr.tr("Control center")
                    font:Tokens.font.title.large
                    wrapMode:Text.Wrap
                }
                IconButton {
                    icon:root.editing ? "done" : "tune"
                    hintText: Accessible.name
                    Accessible.name:Tr.tr("Panel settings")
                    onClicked:{ root.editing=!root.editing; scroll.contentY=0; }
                }
                IconButton { icon:"close"; Accessible.name:Tr.tr("Close"); onClicked:root.screenState.session=false }
            }
            FeatureError { error:ControlLayout.error }
            Loader {
                active:root.editing
                visible:active
                Layout.fillWidth:true
                sourceComponent:ControlEditor {}
            }
            Repeater {
                model:ControlLayout.order
                Loader {
                    required property string modelData
                    Layout.fillWidth:true
                    active:!root.editing && ControlLayout.shown(modelData)
                    visible:active && implicitHeight>0
                    sourceComponent:({identity:identityBlock,pluginCards:pluginBlock,vitals:vitalsBlock, switches:switchesBlock, volume:volumeBlock,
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
        ColumnLayout {
            Cards.Toggles {
                Layout.fillWidth:true
                allowed: key=>ControlLayout.shown(key)
                screenState:root.screenState
                popouts:ShellState.componentsFor(root.screenState.modelData)?.panels?.popouts ?? null
            }
        }
    }
    Component {
        id:volumeBlock
        ColumnLayout {
            Level {
                visible: !!Audio.sink?.audio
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
                collapsible:true
                expanded:false
                Loader {
                    active:mixer.expanded && root.running
                    Layout.fillWidth:true
                    sourceComponent:ColumnLayout {
                        AudioDeviceList {
                            nodes:Audio.sinks
                            currentId:Audio.sink?.id ?? -1
                            iconName:"speaker"
                            placeholderText:Tr.tr("No output devices")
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
                            placeholderText:Tr.tr("No input devices")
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
    Component {
        id:identityBlock
        RowLayout {
            MaterialIcon {text:"person"}
            StyledText {
                Layout.fillWidth:true
                Layout.minimumWidth:0
                elide:Text.ElideRight
                text:[SysInfo.user,SysInfo.hostname].filter(Boolean).join(" · ")
                font:Tokens.font.body.large
            }
        }
    }
    Component {
        id:pluginBlock
        ColumnLayout {
            Repeater {
                model:ScriptModel { values:Plugins.enabled.filter(p=>!!p.entryPoints?.panel).map(p=>p.id) }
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
    component Level: GridLayout {
        id:level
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
        columns:width>440*Tokens.scale ? 2 : 1
        SliderRow {
            Layout.minimumWidth:0
            icon:level.icon
            label:level.title
            value:level.amount
            valueLabel:Math.round(value*100)+"%"
            to:level.maximum
            onMoved: v=>level.setAmount(v)
        }
        RowLayout {
            Layout.alignment:Qt.AlignRight
            StyledSpinBox {
                Accessible.name:level.title
                from:0
                to:Math.round(level.maximum*100)
                stepSize:1
                value:Math.round(level.amount*100)
                onValueModified:level.setAmount(value/100)
            }
            IconButton {
                visible:!!level.node
                enabled:level.node!==Audio.source || !Audio.privacyMuted
                icon:level.node?.audio?.muted ? "volume_off" : "volume_up"
                Accessible.name:Tr.tr("Mute")
                onClicked:Audio.setStreamMuted(level.node,!level.node.audio.muted)
            }
        }
    }
}
