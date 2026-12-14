pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

SettingsHero {
    id: hero
    required property string symbol
    required property bool connected
    property bool pending: false
    property real strength: -1
    warm: connected
    illustration: Item {
        Row {
            anchors.centerIn: parent
            spacing: Tokens.spacing.small
            Repeater {
                model: 3
                Item {
                    id: node
                    required property int index
                    implicitWidth: (index === 1 ? 44 : 50) * Tokens.scale
                    implicitHeight: 50 * Tokens.scale
                    Rectangle {
                        anchors.fill: parent
                        visible: node.index !== 1
                        radius: node.index ? width / 2 : Tokens.rounding.large
                        color: Colours.palette.m3surfaceContainerHigh
                    }
                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: node.index !== 1 || !hero.connected || hero.strength < 0 || hero.pending
                        text: node.index === 0 ? "computer" : node.index === 2 ? hero.symbol
                            : hero.pending ? "sync" : hero.connected ? "link" : "link_off"
                        fontStyle: Tokens.font.icon.large
                        color: node.index === 1 ? hero.ink : Colours.palette.m3onSurface
                    }
                    Row {
                        visible: node.index === 1 && hero.connected && hero.strength >= 0 && !hero.pending
                        anchors.centerIn: parent
                        spacing: 3 * Tokens.scale
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                width: 5 * Tokens.scale
                                height: (8 + index * 5) * Tokens.scale
                                y: (4 - index) * 5 * Tokens.scale
                                radius: width / 2
                                color: hero.ink
                                opacity: hero.strength > 20 * index ? 1 : 0.25
                            }
                        }
                    }
                }
            }
        }
    }
}
