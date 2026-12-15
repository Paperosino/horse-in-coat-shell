pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root
    required property bool sounds
    readonly property string label: sounds ? Tr.tr("Interface sounds") : Tr.tr("Night light")
    readonly property string icon: sounds ? "volume_up" : "nightlight"
    readonly property string group: sounds ? "sounds" : "night"
    readonly property var schema: sounds ? DesktopFeedback.soundSchema : DesktopFeedback.nightSchema
    readonly property var options: sounds ? DesktopFeedback.sounds : DesktopFeedback.night
    readonly property var soundChoices: sounds ? schema.filter(item => item.type === "bool" && item.key !== "quiet")
        .map(item => ({value:item.key, label:item.label})) : []
    property string soundEvent: "message"
    property bool opened: false
    Layout.fillWidth: true
    objectName: sounds ? "interfaceSounds" : "nightLight"
    function copySound(source: string): void {
        if (!source || source === soundEvent) return;
        DesktopFeedback.update(group, {[soundEvent+"File"]:DesktopFeedback.soundFile(options,source),
            [soundEvent+"Volume"]:options[source+"Volume"]});
    }
    SettingsCard {
        title: root.label
        icon: root.icon
        headerAction: StyledSwitch {
            Accessible.name: root.label
            enabled: DesktopFeedback.ready
            checked: root.options.enabled && (root.sounds || !root.options.paused)
            onToggled: DesktopFeedback.update(root.group,root.sounds ? {enabled:checked} : {enabled:checked,paused:false})
        }
        RowButton {
            text: root.sounds ? Tr.tr("Sound theme") : Tr.tr("Color temperature")
            subtext: root.sounds ? (root.options.schemeName ?? "FreeDesktop") + " · " + Tr.tr("Sound event") : Tr.tr("Use a daily schedule")
            first: true
            last: true
            icon: "tune"
            trailingIcon: "chevron_right"
            disabled: !DesktopFeedback.ready
            onClicked: root.opened = true
        }
        FeatureError { error: DesktopFeedback.error }
    }
    SettingsSheet {
        title: root.label
        requested: root.opened
        onDismissed: root.opened = false
        Loader {
            Layout.fillWidth: true
            active: root.sounds && root.opened
            visible: active
            enabled: DesktopFeedback.ready
            z: 2
            sourceComponent: SoundLibrary {
                choices: root.soundChoices
                eventKey: root.soundEvent
                onChoose: key => root.soundEvent = key
                onCopyFrom: key => root.copySound(key)
            }
        }
        Repeater {
            model: !root.opened ? [] : root.sounds ? root.schema.filter(item =>
                item.key === "quiet" || (root.options.quiet && ["quietStart","quietEnd"].includes(item.key)))
                : root.schema.filter(item=>item.key!=="paused" && (root.options.scheduled || !["startHour","endHour","dayTemperature"].includes(item.key)))
            delegate: GenericSettingRow {
                required property var modelData
                spec: modelData
                value: root.options[modelData.key]
                onEdited: value => DesktopFeedback.update(root.group,{[modelData.key]:value})
            }
        }
        FeatureError { error: DesktopFeedback.error }
    }
}
