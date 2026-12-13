pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.services
import qs.modules.nexus.common

SettingsCard {
    id: root
    objectName: "playbackEqualizer"
    title: Tr.tr("Equalizer")
    icon: "equalizer"
    badge: Equalizer.status
    property bool editing: false
    FeatureError { error: Equalizer.error }
    ToggleRow {
        text: Tr.tr("Equalize playback")
        subtext: Tr.tr("Adjust ten frequency bands without changing the output device.")
        checked: Equalizer.requested
        enabled: Equalizer.ready && !Equalizer.switching
        onToggled: value => Equalizer.setEnabled(value)
    }
    RowButton {
        text: Tr.tr("Sound profile")
        subtext: Equalizer.preset<0 ? Tr.tr("Custom") : Tr.tr(Equalizer.presets[Equalizer.preset].label)
        icon: "tune"
        disabled: !Equalizer.ready
        onClicked: root.editing=true
    }
    RowButton {
        visible: Equalizer.ready && Equalizer.requested && !Audio.equalizerRunning && !Equalizer.switching && !!Equalizer.error
        text: Tr.tr("Retry")
        icon: "refresh"
        onClicked: Equalizer.setEnabled(true)
    }
    SettingsSheet {
        requested: root.editing
        title: Tr.tr("Sound profile")
        onDismissed: root.editing=false
        FeatureError {error:Equalizer.error}
        SettingsCard {
            title: Tr.tr("Equalizer")
            badge: Equalizer.status
            icon: "equalizer"
            enabled: Equalizer.ready && !Equalizer.switching
            ToggleRow {
                text: Tr.tr("Bypass for comparison")
                checked: Equalizer.bypass
                enabled: Equalizer.requested
                onToggled: value => Equalizer.setBypass(value)
            }
            GenericSettingRow {
                z: 1
                spec: ({type:"choice",label:"Preset",choices:Equalizer.presets.map((p,i)=>({label:p.label,value:i}))})
                value: Equalizer.preset<0 ? Tr.tr("Custom") : Equalizer.preset
                onEdited: index => Equalizer.selectPreset(index)
            }
            GridLayout {
                Layout.fillWidth:true
                columns: width >= 540*Tokens.scale ? 2 : 1
                columnSpacing: Tokens.spacing.small
                rowSpacing: Tokens.spacing.extraSmall
                Repeater {
                    model: Equalizer.bands
                    SliderRow {
                        required property int index
                        required property int modelData
                        icon:"graphic_eq"
                        label:modelData>=1000 ? (modelData/1000)+" kHz" : modelData+" Hz"
                        valueLabel:(value>0?"+":"")+value.toFixed(1)+" dB"
                        from:-12
                        wheelStep:0.5
                        to:12
                        value:Equalizer.gains[index]
                        onMoved: v => Equalizer.setBand(index,v)
                    }
                }
            }
        }
    }
}
