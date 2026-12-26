pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Hyprstack.Config
import Hyprstack.Services
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property ScreenState screenState

    property var editingEntry: null
    property var previewingEntry: null

    property bool confirmingClear: false
    property bool copyPending: false
    property bool editPending: false
    objectName: "historyContent"
    function requestCopy(entry: var): void {
        if (!entry?.id || Clipboard.busy) return;
        Clipboard.copy(entry);
        copyPending = Clipboard.busy;
    }
    Connections {
        target: ClipboardHistory
        function onEditFinished(id: string, error: string): void {
            if (!root.editPending) return;
            root.editPending = false;
            if (error || !id || !root.editingEntry) return;
            root.editingEntry = {id, raw: id};
            root.requestCopy(root.editingEntry);
        }
        function onCopyFinished(success: bool): void {
            if (!root.copyPending) return;
            root.copyPending = false;
            if (success) root.screenState.clipboard = false;
        }
    }
    onPreviewingEntryChanged: {
        if (previewingEntry) imagePreviewLayout.forceActiveFocus();
        else if (screenState.clipboard) searchField.forceActiveFocus();
    }
    Keys.onEscapePressed: {
        if (confirmingClear) finishClear(false);
        else if (editingEntry) cancelEditing();
        else if (previewingEntry) previewingEntry = null;
        else screenState.clipboard = false;
    }
    function finishClear(apply: bool): void {
        confirmingClear = false;
        if (apply) Clipboard.clearAll();
        searchField.forceActiveFocus();
    }

    implicitWidth: Math.min(600 * Tokens.scale, Math.max(1, screenState.modelData.width - 24 * Tokens.scale))
    implicitHeight: Math.min(520 * Tokens.scale, screenState.modelData.height * 0.8)

    function startEditing(entry: var): void {
        if (!entry?.raw || Clipboard.busy) return;
        // The list contains only a short preview. Never save it as the full text.
        const text = ClipboardHistory.decode(entry.raw);
        if (Clipboard.lastError || !text) return;
        root.editingEntry = entry;
        editTextEdit.text = text;
        editTextEdit.forceActiveFocus();
        editTextEdit.cursorPosition = text.length;
        Qt.callLater(editTextEdit.revealCursor);
    }

    function saveEditing(): void {
        if (!editingEntry || Clipboard.busy || !editTextEdit.text.length) return;
        ClipboardHistory.edit(editingEntry.raw, editTextEdit.text);
        editPending = Clipboard.busy;
    }

    function cancelEditing(): void {
        editPending = false;
        copyPending = false;
        editingEntry = null;
        editTextEdit.clear();
        editFlickable.cancelFlick();
        editFlickable.contentY = 0;
        if (screenState.clipboard) searchField.forceActiveFocus();
    }

    Component.onCompleted: if (screenState.clipboard) {
        Clipboard.reload();
        searchField.forceActiveFocus();
    }

    Connections {
        target: root.screenState
        function onClipboardChanged(): void {
            root.copyPending = false;
            root.confirmingClear = false;
            root.previewingEntry = null;
            if (!root.screenState.clipboard) {
                root.cancelEditing();
                searchField.text = "";
            } else {
                Clipboard.query = "";
                Clipboard.reload();
                searchField.text = "";
                searchField.forceActiveFocus();
                entryList.currentIndex = 0;
            }
        }
    }

    StyledText {anchors.bottom:parent.bottom;anchors.left:parent.left;anchors.right:parent.right;anchors.margins:8;visible:!!Clipboard.lastError;z:10;text:Tr.tr(Clipboard.lastError);color:Colours.palette.m3error;wrapMode:Text.WordWrap}

    component HistoryAction: IconButton {
        required property bool selected
        type: IconButton.Text
        padding: Tokens.padding.extraSmall
        inactiveOnColour: selected ? Colours.palette.m3onSecondaryContainer
            : icon === "delete" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
    }

    // 1. LIST VIEW (Default)
    ColumnLayout {
        id: listLayout
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        visible: !root.confirmingClear && root.editingEntry === null && root.previewingEntry === null

        // Top bar
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            MaterialIcon {
                visible: root.width >= 520 * Tokens.scale
                text: "history"
                fontStyle: Tokens.font.icon.medium
                color: Colours.palette.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                text: Tr.tr("Clipboard history")
                font: Tokens.font.title.small
                color: Colours.palette.m3onSurface
            }

            StyledRect {
                implicitWidth: badgeText.implicitWidth + Tokens.padding.small * 2
                implicitHeight: badgeText.implicitHeight + Tokens.padding.extraSmall
                radius: Tokens.rounding.full
                color: Colours.palette.m3surfaceContainerHigh

                StyledText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: String(Clipboard.filteredEntries.length)
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            IconButton {
                icon: ClipboardHistory.settings.paused ? "play_arrow" : "pause"
                Accessible.name: ClipboardHistory.settings.paused ? Tr.tr("Resume clipboard history") : Tr.tr("Pause clipboard history")
                hintText: Accessible.name
                onClicked: ClipboardHistory.configure({paused: !ClipboardHistory.settings.paused})
            }
            IconButton {
                type: IconButton.Tonal
                icon: "delete_sweep"
                objectName: "clearHistory"
                Accessible.name: Tr.tr("Clear all")
                hintText: Accessible.name
                disabled: Clipboard.busy || !Clipboard.entries.some(entry => !entry.pinned)
                onClicked: {
                    root.confirmingClear = true;
                    cancelClear.stateLayer.forceActiveFocus();
                }
            }

            IconButton {
                icon: "close"
                Accessible.name: Tr.tr("Close")
                hintText: Accessible.name
                onClicked: root.screenState.clipboard = false
            }
        }

        // Search field
        SearchBar {
            id: searchField
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search clipboard...")

            Keys.onEscapePressed: root.screenState.clipboard = false
            Keys.onDownPressed: entryList.incrementCurrentIndex()
            Keys.onUpPressed: entryList.decrementCurrentIndex()
            Keys.onReturnPressed: entryList.copySelection()
            Keys.onEnterPressed: entryList.copySelection()
            Keys.onPressed: event => {
                if (event.key !== Qt.Key_PageUp && event.key !== Qt.Key_PageDown) return;
                event.accepted = true;
                entryList.page(event.key === Qt.Key_PageUp ? -1 : 1);
            }
            onTextChanged: {
                Clipboard.query = text;
                entryList.currentIndex = entryList.count ? 0 : -1;
            }
        }

        // Items list or empty state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: entryList
                objectName: "historyEntries"
                anchors.fill: parent
                clip: true
                spacing: Tokens.spacing.extraSmall
                readonly property var incoming: root.visible || root.screenState.clipboard ? Clipboard.filteredEntries : null
                property string appliedQuery: ""
                onIncomingChanged: {
                    const oldIndex = currentIndex;
                    const id = model?.[oldIndex]?.id;
                    const sameSearch = appliedQuery === Clipboard.query;
                    appliedQuery = Clipboard.query;
                    model = incoming;
                    if (!incoming?.length) return;
                    const retained = sameSearch && id ? incoming.findIndex(e => e.id === id) : -1;
                    const fallback = sameSearch ? Math.max(0, Math.min(oldIndex, incoming.length - 1)) : 0;
                    currentIndex = retained >= 0 ? retained : fallback;
                }
                function copySelection(): void {
                    const entry = model?.[currentIndex];
                    if (entry) root.requestCopy(entry);
                }
                function page(direction: int): void {
                    if (!currentItem || height <= 0) return;
                    cancelFlick();
                    const step = Math.max(1, Math.floor((height + spacing) / (currentItem.height + spacing)));
                    currentIndex = Math.max(0, Math.min(count - 1, currentIndex + direction * step));
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    active: entryList.moving || entryList.flicking
                }

                delegate: StyledRect {
                    id: delegateRect
                    required property var modelData
                    required property int index

                    readonly property bool isSelected: entryList.currentIndex === index
                    readonly property bool isHovered: hoverArea.containsMouse

                    width: entryList.width - (entryList.ScrollBar.vertical.visible ? entryList.ScrollBar.vertical.width : 0)
                    implicitHeight: Math.max(rowLayout.implicitHeight + Tokens.padding.small * 2, delegateRect.modelData.isBinary ? 72 * Tokens.scale : 48 * Tokens.scale)
                    radius: Tokens.rounding.medium
                    color: isSelected
                        ? Colours.palette.m3secondaryContainer
                        : isHovered
                            ? Colours.palette.m3surfaceContainerHigh
                            : Colours.palette.m3surfaceContainer

                    Behavior on color { CAnim {} }

                    transform: ButtonPress { input: hoverArea }
                    MouseArea {
                        id: hoverArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            entryList.currentIndex = delegateRect.index;
                            root.requestCopy(delegateRect.modelData);
                        }
                    }

                    RowLayout {
                        id: rowLayout
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        // Thumbnail or Icon
                        Item {
                            implicitWidth: delegateRect.modelData.isBinary ? 56 * Tokens.scale : 28 * Tokens.scale
                            implicitHeight: delegateRect.modelData.isBinary ? 56 * Tokens.scale : 28 * Tokens.scale
                            Layout.alignment: Qt.AlignVCenter

                            StyledClippingRect {
                                anchors.fill: parent
                                visible: !!delegateRect.modelData.isBinary
                                radius: Tokens.rounding.small
                                color: Colours.palette.m3surfaceContainerLowest

                                Image {
                                    anchors.fill: parent
                                    sourceSize: Qt.size(112 * Tokens.scale, 112 * Tokens.scale)
                                    source: delegateRect.modelData.imagePath ? Paths.fileUrl(delegateRect.modelData.imagePath) : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    visible: !delegateRect.modelData.imagePath
                                    text: "image"
                                    fontStyle: Tokens.font.icon.small
                                    color: Colours.palette.m3onSurfaceVariant
                                }
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: !delegateRect.modelData.isBinary
                                text: "content_paste"
                                fontStyle: Tokens.font.icon.small
                                color: delegateRect.isSelected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3primary
                            }
                        }

                        // Content text / description
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                textFormat: Text.PlainText
                                text: delegateRect.modelData.isBinary ? Tr.tr("Image") : (delegateRect.modelData.text ?? "")
                                font: Tokens.font.body.medium
                                color: delegateRect.isSelected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                elide: Text.ElideRight
                                maximumLineCount: delegateRect.modelData.isBinary ? 1 : 2
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            }

                            StyledText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                visible: text.length > 0
                                textFormat: Text.PlainText
                                text: delegateRect.modelData.isBinary ? delegateRect.modelData.text : (delegateRect.modelData.application ?? "")
                                font: Tokens.font.label.small
                                color: delegateRect.isSelected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        // Actions for this item
                        RowLayout {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: Tokens.spacing.extraSmall

                            // Image preview button
                            HistoryAction {
                                selected: delegateRect.isSelected
                                visible: !!delegateRect.modelData.isBinary && delegateRect.modelData.imagePath.length > 0
                                icon: "visibility"
                                Accessible.name: Tr.tr("Image preview")
                                hintText: Accessible.name
                                onClicked: root.previewingEntry = delegateRect.modelData
                            }

                            // Text edit button
                            HistoryAction {
                                selected: delegateRect.isSelected
                                visible: !delegateRect.modelData.isBinary
                                icon: "edit"
                                Accessible.name: Tr.tr("Edit clipboard text")
                                hintText: Accessible.name
                                onClicked: root.startEditing(delegateRect.modelData)
                            }

                            HistoryAction {
                                selected: delegateRect.isSelected
                                icon: delegateRect.modelData.pinned ? "keep_off" : "keep"
                                Accessible.name: Tr.tr(delegateRect.modelData.pinned ? "Unpin" : "Pin")
                                hintText: Accessible.name
                                onClicked: Clipboard.pin(delegateRect.modelData)
                            }
                            // Copy button
                            HistoryAction {
                                selected: delegateRect.isSelected
                                icon: "content_copy"
                                Accessible.name: Tr.tr("Copy")
                                hintText: Accessible.name
                                onClicked: root.requestCopy(delegateRect.modelData)
                            }

                            // Delete button
                            HistoryAction {
                                selected: delegateRect.isSelected
                                icon: "delete"
                                Accessible.name: Tr.tr("Delete")
                                hintText: Accessible.name
                                onClicked: Clipboard.deleteEntry(delegateRect.modelData)
                            }
                        }
                    }
                }
            }

            // Empty state
            ColumnLayout {
                anchors.centerIn: parent
                visible: Clipboard.filteredEntries.length === 0
                spacing: Tokens.spacing.small

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "content_paste_off"
                    fontStyle: Tokens.font.icon.large
                    color: Colours.palette.m3outline
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Clipboard.query ? Tr.tr("No matching clipboard entries") : Tr.tr("Clipboard history is empty")
                    font: Tokens.font.body.medium
                    color: Colours.palette.m3outline
                }
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 2 * Tokens.padding.large
        visible: root.confirmingClear
        spacing: Tokens.spacing.medium
        Keys.onEscapePressed: root.finishClear(false)
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "delete_sweep"; color: Colours.palette.m3error }
        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Clear clipboard history?")
            font: Tokens.font.title.medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("All unpinned entries will be removed, including those outside the search results.")
            color: Colours.palette.m3onSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        GridLayout {
            Layout.alignment: Qt.AlignHCenter
            columns: root.width < 390 * Tokens.scale ? 1 : 2
            IconTextButton {
                id: cancelClear
                type: IconTextButton.Tonal
                icon: "close"
                text: Tr.tr("Cancel")
                onClicked: root.finishClear(false)
            }
            IconTextButton {
                icon: "delete"
                objectName: "confirmHistoryClear"
                inactiveColour: Colours.palette.m3error
                inactiveOnColour: Colours.palette.m3onError
                text: Tr.tr("Clear all")
                disabled: Clipboard.busy
                onClicked: root.finishClear(true)
            }
        }
    }

    component DetailHeader: RowLayout {
        id: detailHeader
        required property string title
        required property string metadata
        signal back()
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Tokens.spacing.small

        IconButton {
            icon: "arrow_back"
            type: IconButton.Tonal
            Accessible.name: Tr.tr("Back")
            hintText: Accessible.name
            onClicked: detailHeader.back()
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Tokens.spacing.extraSmall
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: detailHeader.title
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: detailHeader.metadata
                textFormat: Text.PlainText
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    // 2. TEXT EDITOR VIEW
    ColumnLayout {
        id: editLayout
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        visible: root.editingEntry !== null

        DetailHeader {
            title: Tr.tr("Edit clipboard text")
            metadata: editTextEdit.text.length + " " + Tr.tr("chars")
            onBack: root.cancelEditing()
        }

        // Editor Area
        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Tokens.rounding.medium
            color: Colours.palette.m3surfaceContainerHigh
            clip: true

            Flickable {
                id: editFlickable
                anchors.fill: parent
                contentWidth: width
                contentHeight: Math.max(height, editTextEdit.contentHeight + Tokens.padding.large * 2)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    active: editFlickable.moving || editFlickable.flicking
                }

                TextEdit {
                    renderType: FontRendering.nativeRendering ? TextEdit.NativeRendering : TextEdit.CurveRendering
                    id: editTextEdit
                    objectName: "historyEditor"
                    readOnly: root.editPending || root.copyPending
                    function revealCursor(): void {
                        if (!root.editingEntry || editFlickable.height <= 0) return;
                        const top = y + cursorRectangle.y;
                        const bottom = top + cursorRectangle.height;
                        if (top < editFlickable.contentY) editFlickable.contentY = top;
                        else if (bottom > editFlickable.contentY + editFlickable.height)
                            editFlickable.contentY = bottom - editFlickable.height;
                    }
                    onCursorRectangleChanged: revealCursor()
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                && (event.modifiers & Qt.ControlModifier)) {
                            event.accepted = true;
                            root.saveEditing();
                        }
                    }
                    width: editFlickable.width - Tokens.padding.large * 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: Tokens.padding.large
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    color: Colours.palette.m3onSurface
                    selectionColor: Colours.palette.m3primary
                    selectedTextColor: Colours.palette.m3onPrimary
                    font: Tokens.font.body.medium

                    Keys.onEscapePressed: root.cancelEditing()
                }
            }
        }

        // Action buttons
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small



            TextButton {
                type: TextButton.Tonal
                text: Tr.tr("Cancel")
                onClicked: root.cancelEditing()
            }

            IconTextButton {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                icon: "save"
                disabled: Clipboard.busy || !editTextEdit.text.length
                text: Tr.tr("Save & Copy")
                onClicked: root.saveEditing()
            }
        }
    }

    // 3. IMAGE PREVIEW VIEW
    ColumnLayout {
        id: imagePreviewLayout
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        visible: root.previewingEntry !== null

        DetailHeader {
            title: Tr.tr("Image preview")
            metadata: (root.previewingEntry?.text ?? "").replace("[[ binary data ", "").replace(" ]]", "")
            onBack: root.previewingEntry = null
        }

        // Large Image Container
        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Tokens.rounding.medium
            color: Colours.palette.m3surfaceContainerLowest
            clip: true

            Image {
                id: fullPreviewImage
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                source: root.previewingEntry && root.previewingEntry.imagePath ? Paths.fileUrl(root.previewingEntry.imagePath) : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: fullPreviewImage.status === Image.Error
                text: "broken_image"
                fontStyle: Tokens.font.icon.large
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        // Action buttons
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            IconButton {
                icon: "delete"
                type: IconButton.Text
                inactiveOnColour: Colours.palette.m3error
                Accessible.name: Tr.tr("Delete")
                hintText: Accessible.name
                onClicked: {
                    if (root.previewingEntry) {
                        Clipboard.deleteEntry(root.previewingEntry);
                        root.previewingEntry = null;
                    }
                }
            }



            IconTextButton {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                icon: "content_copy"
                text: Tr.tr("Copy to clipboard")
                onClicked: {
                    if (root.previewingEntry) {
                        root.requestCopy(root.previewingEntry);
                        root.previewingEntry = null;
                    }
                }
            }
        }
    }
}
