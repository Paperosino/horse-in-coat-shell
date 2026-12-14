pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import qs.services

SettingsHero {
    id: sample
    heading: ThemeSchemes.currentTheme?.name || Colours.scheme || Tr.tr("Current theme")
    illustration: Item {
        Row {
            anchors.centerIn: parent
            spacing: -9 * Tokens.scale
            Repeater {
                model: [Colours.palette.m3primary, Colours.palette.m3secondary, Colours.palette.m3tertiary, Colours.palette.m3surface]
                Rectangle {
                    required property color modelData
                    required property int index
                    width: Math.min(51 * Tokens.scale, sample.width / 6)
                    height: width
                    radius: index === 1 ? width * 0.32 : width / 2
                    rotation: index === 1 ? -12 : 0
                    color: modelData
                    border.color: sample.color
                    border.width: 3 * Tokens.scale
                }
            }
        }
    }
}
