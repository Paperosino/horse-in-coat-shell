pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus

ColumnLayout {
    id: root
    required property NexusState nState
    spacing: Tokens.spacing.small
    readonly property bool narrow: width < 530 * Tokens.scale
    StyledRect {
        Layout.fillWidth: true
        implicitHeight: identity.implicitHeight + 2 * identity.anchors.margins
        radius: Tokens.rounding.largeIncreased
        color: GlobalConfig.appearance.highContrast ? Colours.palette.m3primaryContainer : Qt.alpha(Colours.palette.m3primaryContainer, 0.48)
        RowLayout {
            id: identity
            anchors.fill: parent
            anchors.margins: root.narrow ? Tokens.padding.large : Tokens.padding.largeIncreased
            spacing: root.narrow ? Tokens.spacing.medium : Tokens.spacing.extraLarge
            DesktopPreview {
                visible: root.width >= 360 * Tokens.scale
                Layout.preferredWidth: Math.min(174 * Tokens.scale, root.width * 0.26)
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Tokens.spacing.small
                StyledText {
                    Layout.fillWidth: true
                    text: SysInfo.hostname || SysInfo.device || "hics"
                    textFormat: Text.PlainText
                    color: GlobalConfig.appearance.highContrast ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    font: root.narrow ? Tokens.font.title.large : Tokens.font.headline.small
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    Layout.fillWidth: true
                    text: [SysInfo.osPrettyName || SysInfo.osName, SysInfo.device].filter(Boolean).join("  ·  ")
                    textFormat: Text.PlainText
                    visible: !!text
                    color: GlobalConfig.appearance.highContrast ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    font: Tokens.font.body.medium
                    maximumLineCount: 2
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    elide: Text.ElideRight
                }
                TextButton {
                    Layout.topMargin: Tokens.spacing.small
                    type: TextButton.Tonal
                    text: Tr.tr("About this computer")
                    onClicked: root.nState.openSetting("about", "machineDossier")
                }
            }
        }
    }
}
