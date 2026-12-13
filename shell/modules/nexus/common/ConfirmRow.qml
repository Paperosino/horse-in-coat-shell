pragma ComponentBehavior: Bound
import QtQuick

RowButton {
    id: trigger
    required property string confirmText
    property string detail: subtext
    property bool asking: false
    signal confirmed()
    onClicked: asking = true
    readonly property SettingsSheet prompt: SettingsSheet {
        parent: trigger
        title: trigger.text
        compact: true
        requested: trigger.asking
        onDismissed: trigger.asking = false
        RowButton {
            text: trigger.confirmText
            subtext: trigger.detail
            icon: trigger.icon
            disabled: trigger.disabled
            onClicked: {
                trigger.asking = false;
                trigger.confirmed();
            }
        }
    }
}
