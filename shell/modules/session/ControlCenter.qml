pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.utilities.cards as Cards

FocusScope {
    id: root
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
                IconButton { icon:"close"; Accessible.name:Tr.tr("Close"); onClicked:root.screenState.session=false }
            }
            Vitals { running:root.running }
            Cards.Toggles {
                Layout.fillWidth:true
                visible:Config.utilities.cards.quickToggles
                screenState:root.screenState
                popouts:ShellState.componentsFor(root.screenState.modelData)?.panels?.popouts ?? null
            }
            Level {
                visible: !!Audio.sink?.audio
                title:Tr.tr("Volume")
                icon:"volume_up"
                node:Audio.sink
            }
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
            StyledText {
                Layout.fillWidth:true
                text:Tr.tr("Hold for 0.8 seconds to confirm. Space and Enter also work.")
                font:Tokens.font.body.small
                wrapMode:Text.Wrap
            }
            GridLayout {
                Layout.fillWidth:true
                columns:width>=560*Tokens.scale ? 6 : width>=345*Tokens.scale ? 3 : 2
                Repeater {
                    model:["lock","suspend","hibernate","logout","reboot","shutdown"]
                    HoldAction {
                        required property string modelData
                        required property int index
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
