pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.Services
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    anchors.centerIn: parent
    width: Math.max(1, parent.width - 2 * Tokens.padding.medium)
    implicitHeight: layout.implicitHeight

    ServiceRef {
        service: root.visible ? Cpu : null
    }

    ServiceRef {
        service: root.visible ? Memory : null
    }

    ServiceRef {
        service: root.visible ? Storage : null
    }

    RowLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.small

        Resource {
            icon: "memory"
            value: Cpu.percentage
        }

        Resource {
            icon: "memory_alt"
            value: Memory.percentage
            fgColour: Colours.palette.m3tertiary
        }

        Resource {
            icon: "hard_disk"
            value: Storage.percentage
            fgColour: Colours.palette.m3secondary
        }
    }
    component Resource: ColumnLayout {
        id: res
        required property string icon
        required property real value
        property color fgColour: Colours.palette.m3primary
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Tokens.spacing.small
        CircularProgress {
            Layout.alignment: Qt.AlignHCenter
            implicitSize: Math.min(68 * Tokens.scale, Math.max(1, (root.width - 2 * layout.spacing) / 3))
            strokeWidth: Tokens.sizes.dashboard.resourceProgressThickness
            value: res.value
            fgColour: res.fgColour
            Behavior on clampedVal { Anim {} }
            MaterialIcon {
                anchors.centerIn: parent
                text: res.icon
                fontStyle: Tokens.font.icon.large
                color: res.fgColour
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Number.isFinite(res.value) ? Math.round(100 * res.value) + "%" : "—"
            color: res.fgColour
            font: Tokens.font.label.large
        }
    }
}
