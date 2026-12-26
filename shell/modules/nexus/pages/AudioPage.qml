pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import "../../../utils/scripts/settings-search.js" as Schema
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "volume_up"

    title: Tr.tr("Audio")

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        ActionGrid {
            NavRow {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                first: true
                last: true

                icon: "tune"
                text: Tr.tr("App volumes")
                subtext: Audio.streams.length === 0 ? Tr.tr("No apps playing audio") : Tr.trN("%n app playing audio", "%n apps playing audio", Audio.streams.length)
                onClicked: root.nState.openSubPage(1)
            }
            NavRow {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                first: true
                last: true
                text: Tr.tr("Media & lyrics")
                icon: "music_note"
                onClicked: root.nState.openSubPage(2)
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: width >= 720 * Tokens.scale ? 2 : 1
            columnSpacing: Tokens.spacing.large
            rowSpacing: Tokens.spacing.medium
            SettingsCard {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 1
                title: Tr.trCtx("Output", "audio output")
                icon: "speaker"

                SliderRow {
                    first: true
                    icon: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                    label: Tr.tr("Volume")
                    valueLabel: Strings.percentOne(value)
                    to:GlobalConfig.services.maxVolume
                    value: Audio.volume
                    enabled: !!Audio.sink?.audio && !Audio.muted
                    onMoved: v => Audio.setVolume(v)
                }

                ToggleRow {
                    text: Tr.trCtx("Muted", "audio output muted")
                    enabled: !!Audio.sink?.audio
                    checked: Audio.muted
                    onToggled: Audio.setStreamMuted(Audio.sink, checked)
                }

                SliderRow {visible:Audio.stereoOutput;label:Tr.tr("Balance · left / right");icon:"tune";from:-1;to:1;value:Audio.balance;valueLabel:Math.abs(value)<0.01?Tr.tr("Centre"):Math.round(Math.abs(value)*100)+"% "+(value<0?Tr.tr("Left"):Tr.tr("Right"));onMoved:v=>Audio.setBalance(v)}
                GridLayout {
                    visible: !!Audio.sink?.audio
                    Layout.fillWidth: true
                    columns: width > 530 * Tokens.scale ? 2 : 1
                    columnSpacing: Tokens.spacing.extraSmall
                    rowSpacing: Tokens.spacing.extraSmall
                    Repeater {
                        model: [Tr.tr("Test left speaker"), Tr.tr("Test right speaker")]
                        RowButton {
                            required property int index
                            required property string modelData
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            icon: "speaker"
                            text: modelData
                            disabled: DesktopConveniences.speakerTesting
                            onClicked: DesktopConveniences.testSpeaker(index)
                        }
                    }
                }
                FeatureError {error:DesktopConveniences.error}
                AudioDeviceList {
                    nodes: Audio.sinks
                    currentId: Audio.sink?.id ?? -1
                    iconName: "speaker"
                    placeholderIcon: "speaker"
                    placeholderText: Tr.trCtx("No output devices", "no audio outputs")
                    onSelected: node => Audio.setAudioSink(node)
                }
            }
            SettingsCard {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 1
                title: Tr.trCtx("Input", "audio input")
                icon: "mic"

                SliderRow {
                    first: true
                    icon: Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted)
                    label: Tr.tr("Volume")
                    valueLabel: Strings.percentOne(value)
                    value: Audio.sourceVolume
                    enabled: !!Audio.source?.audio && !Audio.sourceMuted
                    onMoved: v => Audio.setSourceVolume(v)
                }

                ToggleRow {
                    text: Tr.trCtx("Muted", "audio input muted")
                    enabled: !!Audio.source?.audio
                    checked: Audio.sourceMuted
                    onToggled: Audio.setStreamMuted(Audio.source, checked)
                }

                AudioDeviceList {
                    nodes: Audio.sources
                    currentId: Audio.source?.id ?? -1
                    iconName: "mic"
                    placeholderIcon: "mic_off"
                    placeholderText: Tr.trCtx("No input devices", "no audio inputs")
                    onSelected: node => Audio.setAudioSource(node)
                }
            }
        }
        SettingsCard {
            title: Tr.tr("Volume")
            icon: "volume_up"

            SchemaGroup {
                stateModel: root.nState
                source: GlobalConfig.services
                rows: Schema.audioVolume.map(row => row.key !== "maxVolume" ? row : Object.assign({}, row, {
                    adv: false,
                    set: (source, percent) => {
                        source.maxVolume = percent / 100;
                        if (Audio.sink?.audio && Audio.volume > source.maxVolume)
                            Audio.sink.audio.volume = source.maxVolume;
                    }
                }))
            }
        }

        SettingsCard {
            objectName: "audioIndicators"
            title: Tr.tr("On-screen indicators")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.tr("Show on-screen indicators")
                checked: GlobalConfig.osd.enabled
                onToggled: GlobalConfig.osd.enabled = checked
            }
            ToggleRow {
                text: Tr.tr("Show brightness indicator")
                enabled: GlobalConfig.osd.enabled
                checked: GlobalConfig.osd.enableBrightness
                onToggled: GlobalConfig.osd.enableBrightness = checked
            }
            ToggleRow {
                text: Tr.tr("Show microphone indicator")
                enabled: GlobalConfig.osd.enabled
                checked: GlobalConfig.osd.enableMicrophone
                onToggled: GlobalConfig.osd.enableMicrophone = checked
            }
            StepperRow {
                last: true
                label: Tr.tr("Hide delay (ms)")
                enabled: GlobalConfig.osd.enabled
                from: 250
                to: 10000
                stepSize: 250
                value: GlobalConfig.osd.hideDelay
                onMoved: v => GlobalConfig.osd.hideDelay = v
            }
        }

        FeedbackSettings { sounds: true }

        EqualizerSection {}

        SettingsCard {
            collapsible: true
            expanded: false
            title:Tr.tr("Safer output switching and calls");icon:"hearing"
            SchemaGroup {
                stateModel: root.nState
                source: GlobalConfig.utilities.comfort
                rows: Schema.audioComfort
            }
        }
        AudioTools {}

    }
}
