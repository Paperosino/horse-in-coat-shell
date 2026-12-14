import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

RowLayout {
    id: root

    required property var lock

    readonly property bool compact: width < 922 * Tokens.scale || height < 460 * Tokens.scale
    spacing: Tokens.spacing.medium

    ColumnLayout {
        visible: !root.compact
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        WeatherInfo {
            id: weather
            visible: !!Weather.cc
            Layout.fillWidth: true
            rootHeight: root.height
        }

        Fetch {
            visible: root.height >= (weather.visible ? weather.implicitHeight : 0) + implicitHeight + media.implicitHeight + 2 * root.spacing
            Layout.fillWidth: true
            rootHeight: root.height
        }

        Media {
            id: media
            Layout.fillWidth: true
            Layout.fillHeight: true
            lock: root.lock
        }
    }

    Item { visible: root.compact; Layout.fillWidth: true }
    Center {
        availableWidth: root.width - 2 * root.spacing
        availableHeight: root.height
        lock: root.lock
    }
    Item { visible: root.compact; Layout.fillWidth: true }

    ColumnLayout {
        visible: !root.compact
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        Resources {
            Layout.fillWidth: true
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true

            radius: Tokens.rounding.extraLarge
            color: Colours.palette.m3surfaceContainerHigh

            NotifDock {
                lock: root.lock
            }
        }
    }
}
