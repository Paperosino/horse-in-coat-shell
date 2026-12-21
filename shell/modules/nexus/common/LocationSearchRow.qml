pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

ConnectedRect {
    id: root
    required property string label
    required property string selection
    required property string placeholder
    required property var results
    property string status
    property bool editing: false
    readonly property alias field: input
    readonly property alias searchFocusItem: input
    signal query(string text)
    signal chosen(var result)
    signal reset()

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + 2 * Tokens.padding.medium
    function dismiss(): void {
        suggestions.close();
        editing = false;
        input.text = selection;
        input.cursorPosition = 0;
    }
    function choose(index: int): void {
        if (index < 0 || index >= results.length) return;
        chosen(results[index]);
        dismiss();
    }
    onSelectionChanged: if (!editing) input.text = selection
    onResultsChanged: if (editing) list.currentIndex = results.length ? 0 : -1
    onVisibleChanged: if (!visible && editing) dismiss()

    GridLayout {
        id: layout
        anchors.centerIn: parent
        width: parent.width - 2 * Tokens.padding.large
        columns: root.width < 440 * Tokens.scale ? 1 : 2
        columnSpacing: Tokens.spacing.medium
        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.label
            font: Tokens.font.body.medium
            wrapMode: Text.WordWrap
        }
        StyledTextField {
            id: input
            Layout.preferredWidth: layout.columns === 1 ? layout.width : layout.width * 0.62
            Layout.maximumWidth: layout.width
            Accessible.name: root.label
            placeholderText: text.length ? "" : root.placeholder
            leadingIcon: "search"
            verticalPadding: Tokens.padding.medium
            rightPadding: clearButton.width + Tokens.padding.small
            Component.onCompleted: text = root.selection
            onActiveFocusChanged: {
                if (activeFocus) selectAll();
                else if (root.editing && !suggestions.visible) root.dismiss();
            }
            onTextEdited: {
                root.editing = true;
                root.query(text);
                if (text.trim()) suggestions.open();
                else suggestions.close();
            }
            Keys.onEscapePressed: event => {
                event.accepted = root.editing;
                if (root.editing) root.dismiss();
            }
            Keys.onDownPressed: if (suggestions.visible) list.incrementCurrentIndex()
            Keys.onUpPressed: if (suggestions.visible) list.decrementCurrentIndex()
            onAccepted: if (suggestions.visible) root.choose(list.currentIndex)
            IconButton {
                id: clearButton
                type: IconButton.Text
                anchors.rightMargin: Tokens.spacing.small
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !!input.text || !!root.selection
                icon: "close"
                Accessible.name: Tr.tr("Reset")
                onClicked: {
                    root.reset();
                    root.dismiss();
                    input.forceActiveFocus();
                }
            }
            Controls.Popup {
                id: suggestions
                Tokens.screen: root.Tokens.screen
                objectName: root.objectName + "Suggestions"
                width: input.width
                function reposition(): void {
                    const overlay = Controls.Overlay.overlay;
                    if (!overlay) return;
                    const top = input.mapToItem(overlay,0,0).y;
                    const bottom = overlay.height - top - input.height;
                    y = bottom < height + 2 * margins && top > bottom ? -height - margins : input.height + margins;
                }
                onAboutToShow: reposition()
                onHeightChanged: if (visible) reposition()
                margins: root.Tokens.spacing.small
                padding: root.Tokens.padding.small
                focus: false
                closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
                onClosed: if (root.editing && !input.activeFocus) root.dismiss()
                background: StyledRect {
                    radius: Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHighest
                }
                contentItem: ListView {
                    id: list
                    clip: true
                    implicitHeight: Math.min(Math.max(1,count),5) * 48 * Tokens.scale
                    model: root.results
                    boundsBehavior: Flickable.StopAtBounds
                    StyledText {
                        anchors.centerIn: parent
                        width: parent.width - Tokens.padding.medium
                        visible: !list.count
                        text: root.status
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }
                    delegate: StyledRect {
                        required property var modelData
                        required property int index
                        width: list.width
                        height: 48 * Tokens.scale
                        radius: Tokens.rounding.medium
                        color: ListView.isCurrentItem ? Colours.palette.m3secondaryContainer : "transparent"
                        StyledText {
                            anchors.centerIn: parent
                            width: parent.width - 2 * Tokens.padding.medium
                            font: Tokens.font.body.small
                            text: parent.modelData.label || parent.modelData.name
                            color: parent.ListView.isCurrentItem ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                            elide: Text.ElideRight
                        }
                        StateLayer { onClicked: root.choose(parent.index) }
                    }
                }
            }
        }
    }
}
