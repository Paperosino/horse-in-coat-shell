pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus

ColumnLayout {
    id: root
    required property NexusState stateModel
    required property var rows
    required property var source
    property var capabilities: ({})
    property var hostCapabilities: ({})
    Layout.fillWidth: true
    spacing: Tokens.spacing.small

    function allows(keys, available) {
        return (keys ?? []).every(key => !!available[key]);
    }
    function write(row, value) {
        if (row.set) row.set(source, value);
        else source[row.key] = row.pct ? value / 100 : value;
    }
    ToggleRow {
        visible: root.rows.some(row => row.adv)
        text: Tr.tr("Advanced")
        checked: root.stateModel.showAdvanced
        onToggled: root.stateModel.showAdvanced = checked
    }
    Repeater {
        model: root.rows
        GenericSettingRow {
            required property var modelData
            readonly property var row: modelData
            readonly property var types: ({sw:"bool", step:"int", slid:"slider", pick:"choice", text:"text"})
            objectName: row.key
            readonly property bool available: root.allows(row.caps, root.capabilities)
                && root.allows(row.hostCaps, root.hostCapabilities)
            visible: available && !!types[row.ctl] && (!row.when || row.when(root.source))
                && (!row.adv || root.stateModel.showAdvanced || root.stateModel.searchTarget === row.key)
            spec: ({type:types[row.ctl], label:row.label, desc:row.desc,
                    min:row.lo, max:row.hi, step:row.step, choices:row.opts})
            value: row.get ? row.get(root.source) : row.pct
                ? Math.round(root.source[row.key]*100) : root.source[row.key]
            onEdited: value => root.write(row, value)
        }
    }
}
