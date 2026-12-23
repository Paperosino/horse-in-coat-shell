pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import QtQuick.Controls as QQC
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    pageIcon: "assistant"
    id: root
    title: Tr.tr("AI assistant")
    objectName: "assistantPage"
    property bool showSettings: false
    property bool confirmClear: false
    function follow(): void {
        Qt.callLater(() => {
            if (conversation && conversation.visible) conversation.positionViewAtEnd();
        });
    }
    SettingsColumn {
        width: root.cappedWidth
        SettingsHero {
            objectName: "assistantModel"
            visible: !root.compactHeader && !Assistant.messages.length && !Assistant.busy
            heading: Assistant.config.model || Tr.tr("Choose a model to start")
            hint: Assistant.config.model ? Tr.tr("Provider") + " · " + (Assistant.config.provider || "")
                : Tr.tr("Open assistant settings and load the models available from your provider.")
            illustration: WidgetSample { symbols: ["chat", "smart_toy", "forum"] }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        Flow {
            spacing: Tokens.spacing.small
            Layout.fillWidth: true
            TextButton { text: Tr.tr("Assistant settings"); isToggle: true; checked: root.showSettings; onClicked: root.showSettings = !root.showSettings }
            TextButton {
                visible: Assistant.messages.length > 0
                text: Tr.tr("Clear conversation")
                enabled: !Assistant.busy
                onClicked: root.confirmClear = true
            }
        }
        SettingsSheet {
            title: Tr.tr("Clear conversation")
            compact: true
            requested: root.confirmClear
            onDismissed: root.confirmClear = false
            RowButton {
                text: Tr.tr("Delete all messages in this conversation")
                icon: "delete"
                disabled: Assistant.busy
                onClicked: { root.confirmClear = false; Assistant.clear(); }
            }
        }
        FeatureError { error: Assistant.error }
        SettingsSheet {
            title: Tr.tr("Assistant settings")
            requested: root.showSettings
            onDismissed: root.showSettings = false
            FeatureError { error: Assistant.error }
            ColumnLayout {
                visible: root.showSettings
                Layout.fillWidth: true
                spacing: Tokens.spacing.small
                GenericSettingRow {
                    spec: ({label: "Provider", type: "choice", choices: ["ollama", "compatible"]})
                    value: Assistant.config.provider
                    onEdited: v => Assistant.configure({provider: v})
                }
                TextFieldRow { label: Tr.tr("Server URL"); value: Assistant.config.endpoint ?? ""; onEditingFinished: value => Assistant.configure({endpoint: value}) }
                TextFieldRow { label: Tr.tr("Model"); value: Assistant.config.model ?? ""; onEditingFinished: value => Assistant.configure({model: value}) }
                RowButton { text: Tr.tr("Load available models"); icon: "refresh"; disabled: Assistant.settingsBusy; onClicked: Assistant.reloadModels() }
                SearchBar {
                    id: modelFilter
                    visible: Assistant.models.length > 4 || !!text
                    Layout.fillWidth: true
                    placeholderText: Tr.tr("Filter models")
                }
                ListView {
                    id: availableModelsList
                    objectName: "availableModels"
                    Layout.fillWidth: true
                    implicitHeight: Math.min(230 * Tokens.scale, contentHeight)
                    visible: count > 0
                    spacing: Tokens.spacing.small
                    clip: true
                    reuseItems: true
                    model: Assistant.models.filter(name => name.toLocaleLowerCase().includes(modelFilter.text.trim().toLocaleLowerCase()))
                    StyledScrollBar.vertical: StyledScrollBar { flickable: availableModelsList }
                    delegate: RowButton {
                        required property string modelData
                        width: ListView.view.width
                        text: modelData
                        trailingIcon: Assistant.config.model === modelData ? "check_circle" : ""
                        icon: "smart_toy"
                        disabled: Assistant.settingsBusy
                        onClicked: Assistant.configure({model: modelData})
                    }
                }
                TextFieldRow {
                    label: Tr.tr("API key")
                    value: ""
                    placeholderText: Assistant.config.hasKey ? Tr.tr("Saved") : ""
                    field.echoMode: TextInput.Password
                    onEditingFinished: value => { if (value) { Assistant.configure({apiKey: value}); clear(); } }
                }
                ConfirmRow { visible: !!Assistant.config.hasKey; text: Tr.tr("Forget API key"); confirmText: text; icon: "key_off"; onConfirmed: Assistant.forgetKey() }
                SettingsCard {
                    title: Tr.tr("Response settings")
                    icon: "psychology"
                    collapsible: true
                    expanded: false
                    GenericSettingRow { spec: ({label: "Temperature", type: "number", min: 0, max: 2}); value: Assistant.config.temperature; onEdited: v => Assistant.configure({temperature: v}) }
                    GenericSettingRow { spec: ({label: "Maximum response tokens", type: "int", min: 128, max: 65536, step: 128}); value: Assistant.config.maxTokens; onEdited: v => Assistant.configure({maxTokens: v}) }
                    TextFieldRow { label: Tr.tr("System prompt"); value: Assistant.config.systemPrompt ?? ""; onEditingFinished: value => Assistant.configure({systemPrompt: value}) }
                }
                SectionHeader { text: Tr.tr("Context and history") }
                ToggleRow { text: Tr.tr("Share display and shell settings with the assistant"); checked: !!Assistant.config.includeSystemContext; onToggled: Assistant.configure({includeSystemContext: checked}) }
                ToggleRow { text: Tr.tr("Save conversation history"); checked: !!Assistant.config.rememberHistory; onToggled: Assistant.configure({rememberHistory: checked}) }
            }
        }
        ListView {
            id: conversation
            objectName: "conversation"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(190 * Tokens.scale, Math.min(480 * Tokens.scale, root.flickable.height - 260 * Tokens.scale))
            visible: count > 0 || Assistant.busy
            clip: true
            spacing: Tokens.spacing.small
            reuseItems: true
            currentIndex: -1
            boundsBehavior: Flickable.StopAtBounds
            StyledScrollBar.vertical: StyledScrollBar { flickable: conversation }
            property bool following: true
            onMovementEnded: following = atYEnd
            onMovementStarted: following = false
            onContentHeightChanged: if (following && !moving) root.follow()
            model: Assistant.messages
            delegate: StyledRect {
                id: messageRow; required property var modelData
                readonly property bool mine: modelData.role === "user"
                width: conversation.width * (conversation.width > 460 * Tokens.scale ? 0.9 : 1)
                x: mine ? conversation.width - width : 0
                implicitHeight: Math.max(32 * Tokens.scale, message.implicitHeight) + Tokens.padding.large * 2
                radius: Tokens.rounding.large
                color: mine ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                StyledText {
                    id: message
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    anchors.rightMargin: Tokens.padding.large + 32 * Tokens.scale
                    color: messageRow.mine ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    text: messageRow.modelData.content
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font: Tokens.font.body.medium
                }
                IconButton { anchors.top: parent.top; anchors.right: parent.right; anchors.margins: Tokens.padding.small; icon: "content_copy"; Accessible.name: Tr.tr("Copy"); onClicked: Quickshell.clipboardText = messageRow.modelData.content }
            }
            footer: StyledText {
                width: conversation.width
                height: Assistant.busy ? implicitHeight : 0
                visible: Assistant.busy
                text: Assistant.response || Tr.tr("Thinking…")
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
        }
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 130 * Tokens.scale
            border.width: Tokens.scale
            border.color: prompt.activeFocus ? Colours.palette.m3primary : Colours.palette.m3outline
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainer
            QQC.ScrollView {
                anchors.fill: parent
                clip: true
                contentWidth: availableWidth
                QQC.TextArea {
                    id: prompt
                    padding: Tokens.padding.large
                    color: Colours.palette.m3onSurface
                    selectionColor: Colours.palette.m3primary
                    font: Tokens.font.body.medium
                    placeholderTextColor: Colours.palette.m3onSurfaceVariant
                    placeholderText: Tr.tr("Ask a question… (Ctrl+Enter to send)")
                    wrapMode: TextEdit.Wrap
                    background: Item {}
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return && (event.modifiers & Qt.ControlModifier)) { send.clicked(); event.accepted = true; }
                    }
                }
            }
        }
        RowLayout {
            spacing: Tokens.spacing.small
            Layout.fillWidth: true
            TextButton {
                visible: conversation.visible && !conversation.atYEnd
                text: Tr.tr("Latest message")
                onClicked: { conversation.following = true; root.follow(); }
            }
            Item { Layout.fillWidth: true }
            TextButton { visible: Assistant.busy; text: Tr.tr("Stop"); onClicked: Assistant.stop() }
            TextButton {
                id: send
                type: TextButton.Filled
                opacity: enabled ? 1 : 0.55
                text: Tr.tr("Send")
                enabled: !Assistant.busy && !Assistant.settingsBusy && !!Assistant.config.model && !!prompt.text.trim()
                onClicked: if (enabled) { conversation.following = true; Assistant.send(prompt.text); prompt.clear(); root.showSettings = false; root.follow(); }
            }
        }
    }
}
