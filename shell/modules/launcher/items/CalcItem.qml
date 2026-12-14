import QtQuick
import "../Query.js" as Query
import QtQuick.Layouts
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.modules.launcher.services

Item {
    id: root

    required property var list
    readonly property string input: list.displayText.replace(GlobalConfig.launcher.actionPrefix+"calc ","").replace(/^=/,"").trim()
    readonly property string math: input.length <= 512 ? Query.normalizeMath(input) : ""
    readonly property bool ready: math.length > 0 && !delay.running && !Qalculator.busy
    readonly property bool zeroDivisor: Query.zeroDivisor(math)
    readonly property string answer: ready && !zeroDivisor && Query.completeMath(math) ? (Qalculator.rawResult || Query.numericFallback(math)) : ""
    readonly property bool validResult: !!answer

    function onClicked(): void {
        if (!math || delay.running || Qalculator.busy || !validResult) return;
        CUtils.execDetached(["wl-copy", "--", answer]);
        root.list.screenState.launcher = false;
    }

    onMathChanged: delay.restart()
    Timer {
        id: delay
        interval: 60
        onTriggered: if (root.list.active) Qalculator.evalAsync(!root.zeroDivisor && Query.completeMath(root.math) ? root.math : "")
    }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    transform: ButtonPress { input: pressArea2; down: pressArea2.motionPressed }
    StateLayer {
        id: pressArea2
        radius: Tokens.rounding.large
        onClicked: root.onClicked()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.medium

        spacing: Tokens.spacing.medium

        MaterialIcon {
            text: "function"
            fontStyle: Tokens.font.icon.extraLarge
            Layout.alignment: Qt.AlignVCenter
        }

        StyledText {
            id: result

            color: {
                if (root.math && !delay.running && !Qalculator.busy && !root.validResult)
                    return Colours.palette.m3error;
                if (!root.math)
                    return Colours.palette.m3onSurfaceVariant;
                return Colours.palette.m3onSurface;
            }

            text: root.zeroDivisor ? Tr.tr("Cannot divide by zero") : root.math.length > 0 ? (!root.ready ? Tr.tr("Calculating...") : root.validResult && Qalculator.rawResult ? Tr.trMarked(Qalculator.result) : root.answer || Tr.tr("No results")) : Tr.tr("Type an expression to calculate")
            textFormat: Text.PlainText
            elide: Text.ElideRight

            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
        }

        StyledRect {
            color: Colours.palette.m3tertiary
            radius: Tokens.rounding.large
            clip: true

            implicitWidth: (stateLayer.containsMouse ? label.implicitWidth + label.anchors.rightMargin : 0) + icon.implicitWidth + Tokens.padding.medium * 2
            implicitHeight: Math.max(label.implicitHeight, icon.implicitHeight) + Tokens.padding.small

            Layout.alignment: Qt.AlignVCenter

            transform: ButtonPress { input: stateLayer; down: stateLayer.motionPressed }
            StateLayer {
                id: stateLayer

                onClicked: {
                    Apps.launchHere([...GlobalConfig.general.apps.terminal, "qalc", "-i", root.math],"");
                    root.list.screenState.launcher = false;
                }

                color: Colours.palette.m3onTertiary
            }

            StyledText {
                id: label

                anchors.verticalCenter: parent.verticalCenter
                anchors.right: icon.left
                anchors.rightMargin: Tokens.spacing.small

                text: Tr.tr("Open in calculator")
                color: Colours.palette.m3onTertiary
                font: Tokens.font.label.medium

                opacity: stateLayer.containsMouse ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            MaterialIcon {
                id: icon

                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Tokens.padding.medium

                text: "open_in_new"
                color: Colours.palette.m3onTertiary
                fontStyle: Tokens.font.icon.large
            }

            Behavior on implicitWidth {
                Anim {
                    type: Anim.Emphasized
                }
            }
        }
    }
}
