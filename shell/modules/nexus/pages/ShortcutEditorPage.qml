pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Wayland
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services
import "../../../services/Keybinds.js" as Bindings

PageBase {
    pageIcon: "keyboard"
    id:root
    title:Tr.tr("Keyboard shortcuts")
    property var backend:ShortcutEditor
    property string query
    property var editing:({})
    property var chords: []
    property int chordIndex: 0
    readonly property string chord: chords[chordIndex] ?? ""
    readonly property bool multiple: chords.length > 1
    readonly property bool missingChord: (multiple || !editing.disabled) && chords.some(key => !key.trim())
    property bool recording:false
    property bool advanced:false
    property bool confirmReset:false
    readonly property bool hasEditor:!!editing.id||editing.custom===true
    onHasEditorChanged: if (!hasEditor) recording = false
    readonly property string needle:query.trim().toLowerCase()
    readonly property var filtered:!needle ? backend.actions : backend.actions.filter(a=>
        [a.description,actionTitle(a.description),...(a.keys??[]),a.submap].join(" ").toLowerCase().includes(needle))
    readonly property var conflicts: {
        const found = [];
        if (hasEditor) {
            for (const key of chords) {
                if (!key.trim()) continue;
                for (const action of backend.conflicts(editing.id ?? "", key, editing.submap ?? ""))
                    found.push((multiple ? key + " → " : "") + actionTitle(action.description));
            }
        }
        return found;
    }
    function actionTitle(description):string {const text=description??"";const colon=text.indexOf(": ");return colon<0?Tr.tr(text):Tr.tr(text.slice(0,colon))+": "+Bindings.translateDescription(text.slice(colon+2),v=>Tr.tr(v))}
    function begin(action): void {
        recording = false;
        chordIndex = 0;
        chords = action.keys?.length ? Array.from(action.keys) : [""];
        editing = JSON.parse(JSON.stringify(action));
    }
    function editChord(value: string): void {
        const keys = chords.slice();
        keys[chordIndex] = value;
        chords = keys;
    }
    function addChord(): void {
        if (recording || chords.some(key => !key.trim())) return;
        chords = [...chords, ""];
        chordIndex = chords.length - 1;
    }
    function removeChord(): void {
        if (recording || !multiple) return;
        chords = chords.filter((_, index) => index !== chordIndex);
        chordIndex = Math.min(chordIndex, chords.length - 1);
    }
    function set(key,value):void {editing=Object.assign({},editing,{[key]:value})}
    function flag(key,value):void {set("flags",Object.assign({},editing.flags??({}),{[key]:value}))}
    function save(): void {
        if (recording || conflicts.length || missingChord) return;
        backend.save(Object.assign({}, editing, {keys:chords.map(key => key.trim()).filter(Boolean)}));
        if (!backend.error) editing = ({});
    }
    Component.onCompleted:if (!backend.actions.length) backend.refresh()
    readonly property FileDialog importer:FileDialog {title:Tr.tr("Import keyboard shortcuts");nameFilters:["JSON (*.json)"];onAccepted:root.backend.importFile(selectedFile)}
    readonly property FileDialog exporter:FileDialog {title:Tr.tr("Export keyboard shortcuts");fileMode:FileDialog.SaveFile;defaultSuffix:"json";onAccepted:root.backend.exportFile(selectedFile)}
    SettingsColumn {
        width:root.cappedWidth;anchors.horizontalCenter:parent.horizontalCenter
        SettingsCard {
            title:Tr.tr("Make the keyboard yours");description:Tr.tr("Record a combination, check conflicts and customise actions without editing configuration files.");icon:"keyboard_keys";badge:String(root.backend.actions.length)
            Flow {
                Layout.fillWidth:true
                spacing:Tokens.spacing.small
                Repeater {
                    model:["hics","Windows","macOS"]
                    RowButton {
                        required property string modelData
                        readonly property bool selected:(root.backend.settings.profile??"hics")===modelData.toLowerCase()
                        text:modelData
                        icon:selected?"check":"keyboard"
                        onClicked:if(!selected) root.backend.configure({profile:modelData.toLowerCase()})
                    }
                }
            }
            RowLayout {
                spacing: Tokens.spacing.small
                Layout.fillWidth:true
                RowButton {text:Tr.tr("Add shortcut");icon:"add";onClicked:root.begin({custom:true,description:"",command:"",keys:[],flags:{},submap:""})}
                RowButton {text:Tr.tr("Refresh");icon:"refresh";onClicked:root.backend.refresh()}
            }
            FeatureError {error:root.backend.error}
        }
        SettingsSheet {
            title: Tr.tr("Keyboard shortcuts")
            requested: root.hasEditor
            onDismissed: { root.editing = ({}); root.recording = false; }
            FeatureError { error: root.backend.error }
            SettingsCard {
                objectName:"shortcutEditorCard";visible:root.hasEditor
                title:root.editing.custom?Tr.tr("Custom shortcut"):root.actionTitle(root.editing.description)
                description:Tr.tr("Changes apply immediately and survive compositor restarts.");icon:"edit"
                TextFieldRow {visible:root.editing.custom===true;label:Tr.tr("Name");value:root.editing.description??"";onValueEdited:v=>root.set("description",v)}
                TextFieldRow {visible:root.editing.custom===true;label:Tr.tr("Command");subtext:Tr.tr("The command runs when you press this shortcut.");value:root.editing.command??"";onValueEdited:v=>root.set("command",v)}
                ConnectedRect {
                    id:recorder
                    Layout.fillWidth:true;first:true;last:true
                    color:root.recording?Colours.palette.m3secondaryContainer:Colours.palette.m3surfaceContainerHigh
                    implicitHeight: Math.max(100 * Tokens.scale, chordRow.implicitHeight + 2 * Tokens.padding.medium)
                    focus:root.recording
                    onActiveFocusChanged: if (!activeFocus && root.recording) root.recording = false
                    Keys.onShortcutOverride:event=>{if(root.recording)event.accepted=true}
                    Keys.onPressed:event=>{
                        if(!root.recording)return;
                        event.accepted=true;
                        if (event.isAutoRepeat) return;
                        if(event.key===Qt.Key_Escape){root.recording=false;return}
                        const value=root.backend.recordKey(event.key,event.modifiers,event.nativeScanCode??0);
                        if(value){root.editChord(value);root.recording=false}
                    }
                    RowLayout {
                        id: chordRow
                        anchors.centerIn: parent
                        width: parent.width - 2 * Tokens.padding.medium
                        spacing: Tokens.spacing.small
                        IconButton {
                            visible: root.multiple
                            disabled: root.recording || !root.chord.trim() || root.chordIndex === 0
                            icon: "chevron_left"
                            type: IconButton.Tonal
                            Accessible.name: Tr.tr("Previous key combination")
                            hintText: Accessible.name
                            onClicked: --root.chordIndex
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: Tokens.spacing.small
                            StyledText {
                                visible: root.multiple
                                Layout.alignment: Qt.AlignHCenter
                                text: (root.chordIndex + 1) + " / " + root.chords.length
                                font: Tokens.font.label.medium
                            }
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                text: root.recording ? Tr.tr("Press your new shortcut…") : root.chord || Tr.tr("No combination assigned")
                                font: Tokens.font.title.medium
                                color: Colours.palette.m3primary
                            }
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: root.recording ? Tr.tr("Esc cancels recording") : Tr.tr("Super is the Windows / Meta key")
                                font: Tokens.font.label.small
                                color: Colours.palette.m3onSurfaceVariant
                            }
                        }
                        IconButton {
                            visible: root.multiple
                            disabled: root.recording || !root.chord.trim() || root.chordIndex >= root.chords.length - 1
                            icon: "chevron_right"
                            type: IconButton.Tonal
                            Accessible.name: Tr.tr("Next key combination")
                            hintText: Accessible.name
                            onClicked: ++root.chordIndex
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small
                    RowButton {text:Tr.tr(root.recording?"Cancel recording":"Record combination");icon:root.recording?"close":"keyboard";onClicked:{root.recording=!root.recording;if(root.recording)root.forceRecorderFocus()}}
                    IconButton {
                        icon: "add"
                        disabled: root.recording || root.chords.some(key => !key.trim())
                        Accessible.name: Tr.tr("Add key combination")
                        hintText: Accessible.name
                        onClicked: root.addChord()
                    }
                    IconButton {
                        visible: root.multiple
                        disabled: root.recording
                        type: IconButton.Tonal
                        icon: "remove"
                        Accessible.name: Tr.tr("Remove this key combination")
                        hintText: Accessible.name
                        onClicked: root.removeChord()
                    }
                }
                TextFieldRow {label:Tr.tr("Key combination");subtext:Tr.tr("For example SUPER + SHIFT + T. Physical keys can use code: followed by a Hyprland keycode.");value:root.chord;onValueEdited:v=>root.editChord(v)}
                FeatureError {error:root.conflicts.length?Tr.tr("Already assigned")+": "+root.conflicts.join(", "):""}
                ToggleRow {text:Tr.trCtx("Enabled", "toggle label");checked:!root.editing.disabled;onToggled: root.set("disabled",!checked)}
                SettingsCard {
                    collapsible: true
                    expanded: root.advanced
                    expansionHandler: v => root.advanced = v
                    title: Tr.tr("Advanced behaviour")
                    icon: "settings"
                    ToggleRow {text:Tr.tr("Bind by physical key position");subtext:Tr.tr("Recorded keys use a keycode and work independently of the keyboard layout.");checked:root.backend.settings.physicalKeys??false;onToggled: root.backend.configure({physicalKeys:checked})}
                    ToggleRow {text:Tr.tr("Repeat while held");checked:root.editing.flags?.repeating??false;onToggled: root.flag("repeating",checked)}
                    ToggleRow {text:Tr.tr("Trigger on release");checked:root.editing.flags?.release??false;onToggled: root.flag("release",checked)}
                    ToggleRow {text:Tr.tr("Available while locked");checked:root.editing.flags?.locked??false;onToggled: root.flag("locked",checked)}
                    ToggleRow {text:Tr.tr("Mouse binding");checked:root.editing.flags?.mouse??false;onToggled: root.flag("mouse",checked)}
                    ToggleRow {text:Tr.tr("Do not consume input");checked:root.editing.flags?.non_consuming??false;onToggled: root.flag("non_consuming",checked)}
                    TextFieldRow {visible:root.editing.custom===true;label:Tr.tr("Submap");subtext:Tr.tr("Leave empty for a global shortcut.");value:root.editing.submap??"";onValueEdited:v=>root.set("submap",v)}
                }
                RowButton {visible:!!root.editing.id;text:Tr.tr(root.editing.custom?"Delete shortcut":"Restore default");icon:root.editing.custom?"delete":"restart_alt";onClicked:{root.backend.reset(root.editing.id);if(!root.backend.error)root.editing=({})}}
            }
            footer: ActionGrid {
                anchors.fill: parent
                RowButton {objectName:"saveShortcut";text:Tr.tr("Save shortcut");icon:"check";disabled:root.recording||root.missingChord||root.conflicts.length>0;onClicked:root.save()}
                RowButton {text:Tr.tr("Cancel");icon:"close";onClicked:{root.editing=({});root.recording=false}}
            }
        }
        SettingsCard {
            title:Tr.tr("Actions and combinations");description:Tr.tr("Choose an action to edit its shortcut. Modified actions are marked.");icon:"category"
            StyledTextField {Layout.fillWidth:true;placeholderText:Tr.tr("Search keyboard shortcuts");onTextChanged:root.query=text}
            Item {
                id: extent
                Layout.fillWidth:true
                FontMetrics { id:titleMetrics; font:Tokens.font.body.medium }
                FontMetrics { id:keyMetrics; font:Tokens.font.body.small }
                readonly property int lines:width < 460*Tokens.scale ? 2 : 1
                readonly property int stride:Tokens.spacing.small + Math.ceil(Math.max(60*Tokens.scale,
                    lines*(titleMetrics.height+keyMetrics.height)+Tokens.padding.medium*2+5*Tokens.scale))
                implicitHeight:Math.max(0, root.filtered.length*stride - Tokens.spacing.small)
                // PageBase owns scrolling. Move a recycled viewport through the
                // full-size spacer so the footer and scrollbar stay continuous.
                ListView {
                    id:rows
                    objectName:"shortcutRows"
                    width:parent.width
                    height:Math.min(extent.height,root.flickable.height)
                    readonly property real offset:Math.min(extent.height-height,Math.max(0,
                        root.flickable.contentY-extent.mapToItem(root.flickable.contentItem,0,0).y))
                    y:offset
                    contentY:offset
                    clip:true
                    interactive:false
                    keyNavigationEnabled:false
                    currentIndex:-1
                    reuseItems:true
                    spacing:Tokens.spacing.small
                    cacheBuffer:extent.stride*2
                    model:root.filtered.length
                    delegate:RowButton {
                        required property int index
                        readonly property var action:root.filtered[index] ?? ({})
                        width:rows.width
                        height:extent.stride - rows.spacing
                        first:index===0
                        last:index===rows.count-1
                        text:root.actionTitle(action.description)
                        label.maximumLineCount:extent.lines
                        label.elide:Text.ElideRight
                        subLabel.maximumLineCount:extent.lines
                        subLabel.elide:Text.ElideRight
                        subtext:(action.disabled?Tr.tr("Disabled"):(action.keys??[]).join("  /  "))+(action.submap?" · "+action.submap:"")
                        icon:action.custom?"terminal":action.modified?"edit_note":"keyboard"
                        trailingIcon:"chevron_right"
                        onClicked:if(action.id)root.begin(action)
                    }
                }
            }
            StyledText {visible:!root.filtered.length;text:Tr.tr("No matching shortcuts");color:Colours.palette.m3onSurfaceVariant}
        }
        SettingsCard {
            title:Tr.tr("Import, export and defaults");description:Tr.tr("Keep a portable backup of your custom keyboard setup.");icon:"settings_backup_restore"
            RowLayout { spacing: Tokens.spacing.small;Layout.fillWidth:true;RowButton {text:Tr.tr("Import");icon:"file_open";onClicked:root.importer.open()} RowButton {text:Tr.tr("Export");icon:"file_save";onClicked:root.exporter.open()}}
            RowButton {text:Tr.tr("Restore all default shortcuts");icon:"restart_alt";onClicked:root.confirmReset=!root.confirmReset}
            SettingsSheet {
                title: Tr.tr("Restore all default shortcuts")
                requested: root.confirmReset
                onDismissed: root.confirmReset = false
                compact: true
                RowButton {visible:root.confirmReset;text:Tr.tr("Confirm reset");icon:"check";onClicked:{root.backend.resetAll();root.confirmReset=false}}
            }
        }
    }
    function recordMap(active: bool): void {
        if (Hypr.usingLua) Hypr.extras.message("eval if hics_shortcuts and hics_shortcuts.recording then hics_shortcuts.recording("+active+") end");
    }
    onRecordingChanged: recordMap(recording)
    Component.onDestruction: if (recording) recordMap(false)
    readonly property Timer recordingTimeout: Timer { interval:15000; running:root.recording; onTriggered:root.recording=false }
    onVisibleChanged:if(!visible)recording=false
    readonly property ShortcutInhibitor inhibitor:ShortcutInhibitor {window:root.QsWindow.window;enabled:root.recording;onCancelled:root.recording=false}
    function forceRecorderFocus():void {Qt.callLater(()=>{if(root.recording && root.hasEditor) recorder.forceActiveFocus()})}
}
