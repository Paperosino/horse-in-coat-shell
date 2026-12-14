pragma ComponentBehavior: Bound
import QtQuick
import qs.components
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "music_note"
    title: Tr.tr("Media & lyrics")
    // Lyrics backends, ordered to match config::LyricsBackend (Auto, Local, LRCLIB, NetEase)
    readonly property list<MenuItem> lyricsItems: [
        MenuItem {
            text: Tr.trCtx("Auto", "lyrics backend")
        },
        MenuItem {
            text: Tr.trCtx("Local", "lyrics backend")
        },
        MenuItem {
            text: "LRCLIB"
        },
        MenuItem {
            text: "NetEase"
        }
    ]

    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        // Detected running players, used as default-player options
        Variants {
            id: playerVariants

            model: [...new Set(Players.list.map(p => Players.getIdentity(p)).filter(id => id))]

            MenuItem {
                required property string modelData

                text: modelData
                icon: modelData === GlobalConfig.services.defaultPlayer ? "check" : ""
                activeIcon: "music_note"
            }
        }

        SettingsHero {
            objectName: "lyricsSource"
            visible: !root.compactHeader
            heading: GlobalConfig.services.defaultPlayer || Tr.trCtx("Auto", "default media player")
            hint: Tr.tr("Lyrics backend") + " · " + (root.lyricsItems[Lyrics.preferredBackend] ?? root.lyricsItems[0]).text
            warm: true
            illustration: RowLayout {
                spacing: Tokens.spacing.small
                Rectangle {
                    Layout.preferredHeight: 68 * Tokens.scale
                    Layout.preferredWidth: height
                    color: Colours.palette.m3surface
                    radius: height / 2
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.55
                        height: width
                        radius: width / 2
                        color: Colours.palette.m3primaryContainer
                        MaterialIcon { anchors.centerIn:parent; text:"music_note"; color:Colours.palette.m3onPrimaryContainer }
                    }
                }
                Column {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: parent.width * [0.72, 0.95, 0.55][index]
                            height: 6 * Tokens.scale
                            radius: height / 2
                            color: Colours.palette.m3onTertiaryContainer
                            opacity: index === 1 ? 1 : 0.35
                        }
                    }
                }
            }
        }
        SettingsCard {
            title: Tr.tr("Player and lyrics source")
            icon: "music_note"

            SelectRow {
                first: true
                label: Tr.tr("Lyrics backend")
                subtext: Tr.tr("Source used to fetch synced lyrics")
                menuItems: root.lyricsItems
                active: root.lyricsItems[Lyrics.preferredBackend] ?? root.lyricsItems[0]
                onSelected: item => Lyrics.preferredBackend = root.lyricsItems.indexOf(item)
            }

            SelectRow {
                last: true
                label: Tr.tr("Default player")
                subtext: Tr.tr("Preferred media player when several are open")
                menuItems: playerVariants.instances
                active: menuItems.find(i => i.text === GlobalConfig.services.defaultPlayer) ?? null
                fallbackIcon: "music_note"
                fallbackText: GlobalConfig.services.defaultPlayer || Tr.trCtx("Auto", "default media player")
                onSelected: item => GlobalConfig.services.defaultPlayer = item.text
            }
        }
        SettingsForm {
            title: Tr.tr("Polling")
            icon: "monitor_heart"

            expanded: false

            StepperRow {
                first: true
                label: Tr.tr("Media refresh")
                // TRANSLATORS: ms is the millisecond unit, leave it untranslated
                subtext: Tr.tr("How often the media position updates (ms)")
                value: GlobalConfig.dashboard.mediaUpdateInterval
                from: 100
                to: 2000
                stepSize: 50
                onMoved: v => GlobalConfig.dashboard.mediaUpdateInterval = v
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Service tuning")
            icon: "music_note"

            StepperRow {
                first: true
                // TRANSLATORS: bars of a spectrum analyser, not the taskbar
                label: Tr.tr("Visualiser bars")
                enabled: Audio.visualiserAvailable
                subtext: Tr.tr("Number of bars in the audio visualisers")
                value: GlobalConfig.services.visualiserBars
                from: 10
                to: 120
                stepSize: 2
                onMoved: v => GlobalConfig.services.visualiserBars = v
            }
        }
    }
}
