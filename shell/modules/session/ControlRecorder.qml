pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.misc
import qs.components.controls
import qs.modules.utilities.cards as Cards
import qs.services

ShellSurface {
    id: root
    required property ScreenState screenState
    required property var props
    property bool history:false
    implicitHeight:body.implicitHeight+2*Tokens.padding.small
    color:ControlLayout.raised
    Ref { service:Recorder }
    ColumnLayout {
        id:body
        anchors.fill:parent
        anchors.margins:Tokens.padding.small
        spacing:Tokens.spacing.small
        GridLayout {
            id: toolbar
            Layout.fillWidth:true
            columns:width>=580*Tokens.scale?2:1
            rowSpacing:Tokens.spacing.small
            RowLayout {
                Layout.fillWidth:true
                MaterialIcon {text:"radio_button_checked";color:Colours.palette.m3error}
                StyledText {
                    Layout.fillWidth:true
                    text:Tr.tr("Screen recording")
                    font:Tokens.font.title.small
                    wrapMode:Text.Wrap
                }
                IconButton {
                    visible:toolbar.columns===1
                    icon:"folder"
                    hintText:Tr.tr("Recordings")
                    Accessible.name:hintText
                    type:IconButton.Tonal
                    inactiveColour:Colours.palette.m3surfaceContainerHighest
                    inactiveOnColour:Colours.palette.m3onSurface
                    onClicked:root.history=!root.history
                }
            }
            RowLayout {
                Layout.fillWidth:true
                visible:!Recorder.busy
                spacing:Tokens.spacing.extraSmall
                IconTextButton {
                    id:mode
                    objectName:"recordingModePicker"
                    Layout.fillWidth:true
                    Layout.minimumWidth:0
                    type:IconTextButton.Tonal
                    inactiveColour:Colours.palette.m3surfaceContainerHighest
                    inactiveOnColour:Colours.palette.m3onSurface
                    text:root.props.region?Tr.trCtx("Region","recording mode"):Tr.tr("Entire screen")
                    icon:"expand_more"
                    onClicked:options.expanded=!options.expanded
                    Menu {
                        id:options
                        attachTo:mode
                        active:items[root.props.region?1:0]
                        updateActiveOnSelection:false
                        items:[
                            MenuItem {text:Tr.tr("Record fullscreen");icon:"fullscreen";onClicked:root.props.region=false},
                            MenuItem {text:Tr.tr("Record region");icon:"screenshot_region";onClicked:root.props.region=true}
                        ]
                    }
                }
                IconButton {
                    icon:root.props.sound?"mic":"mic_off"
                    isToggle:true
                    checked:root.props.sound
                    Accessible.name:Tr.tr("Record with audio")
                    hintText:Accessible.name
                    onClicked:root.props.sound=!root.props.sound
                }
                IconTextButton {
                    icon:"fiber_manual_record"
                    text:Tr.tr("Record")
                    inactiveColour:Colours.palette.m3error
                    inactiveOnColour:Colours.palette.m3onError
                    onClicked:{
                        root.screenState.session=false;
                        ShellState.runLauncherTool(root.screenState,root.props.region?(root.props.sound?"areaAudio":"area"):(root.props.sound?"audio":"record"));
                    }
                }
                IconButton {
                    visible:toolbar.columns===2
                    icon:"folder"
                    type:IconButton.Tonal
                    inactiveColour:Colours.palette.m3surfaceContainerHighest
                    inactiveOnColour:Colours.palette.m3onSurface
                    hintText:Tr.tr("Recordings")
                    Accessible.name:hintText
                    onClicked:root.history=!root.history
                }
            }
            RowLayout {
                visible:Recorder.busy
                Layout.fillWidth:true
                StyledText {
                    Layout.fillWidth:true
                    text:Recorder.running?Math.floor(Recorder.elapsed/60)+":"+String(Math.floor(Recorder.elapsed%60)).padStart(2,"0"):Tr.tr("Pending")
                }
                IconButton {
                    visible:Recorder.running
                    disabled:Recorder.controlBusy
                    icon:Recorder.paused?"play_arrow":"pause"
                    Accessible.name:Recorder.paused?Tr.tr("Resume recording"):Tr.tr("Pause recording")
                    onClicked:Recorder.togglePause()
                }
                IconButton {
                    icon:"stop"
                    disabled:Recorder.controlBusy
                    Accessible.name:Tr.tr("Stop recording")
                    onClicked:Recorder.stop()
                }
            }
        }
        StyledText {
            visible:!!text
            text:Recorder.lastError
            color:Colours.palette.m3error
            Layout.fillWidth:true
            wrapMode:Text.Wrap
        }
        Loader {
            Layout.fillWidth:true
            visible:active
            active:root.history
            sourceComponent:Cards.RecordingList {props:root.props;screenState:root.screenState}
        }
    }
}
