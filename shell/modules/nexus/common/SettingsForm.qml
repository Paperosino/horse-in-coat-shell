pragma ComponentBehavior: Bound
import QtQuick

RowButton {
    id: trigger
    property alias title: trigger.text
    property alias description: trigger.subtext
    property bool expanded: false
    property var expansionHandler: null
    default property alias fields: form.entries
    trailingIcon: "chevron_right"
    function changeExpansion(value: bool): void {
        if (expansionHandler) expansionHandler(value);
        else expanded = value;
    }
    function expandForSearch(): bool {
        if (expanded) return false;
        changeExpansion(true);
        return true;
    }
    onClicked: changeExpansion(true)
    readonly property SettingsSheet dialog: SettingsSheet {
        id: form
        parent: trigger
        title: trigger.text
        requested: trigger.expanded
        onDismissed: trigger.changeExpansion(false)
    }
}
