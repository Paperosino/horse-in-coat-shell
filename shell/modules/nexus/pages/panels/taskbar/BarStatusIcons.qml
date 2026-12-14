pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var builtinIcons: ({
            lockStatus: Tr.tr("Lock keys"),
            kbLayout: Tr.tr("Keyboard layout"),
            audio: Tr.tr("Speakers"),
            microphone: Tr.tr("Microphone"),
            network: Tr.tr("Network"),
            bluetooth: Tr.tr("Bluetooth"),
            battery: Tr.tr("Battery")
        })

    title: Tr.tr("Status icons")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large
        SettingsHero {
            objectName: "hero-BarStatusIcons"
            visible: !root.compactHeader
            heading: Tr.tr("Status area")
            hint: Tr.tr("Drag a row to reorder the icons. Turn it off to hide it without losing its place.")
            illustration: WidgetSample {
                readonly property var glyphs: ({lockStatus:"lock",kbLayout:"keyboard",audio:"volume_up",microphone:"mic",network:"wifi",bluetooth:"bluetooth",battery:"battery_full"})
                symbols: Config.bar.statusIcons.values.filter(item => item.enabled).map(item => glyphs[item.id] ?? "circle")
                monochrome: true
                compact: true
                caption: symbols.length ? "" : Tr.tr("Status icons")
            }
        }

        // Visible icons
        SettingsCard {
            title: Tr.tr("Visible icons")
            icon: "tune"

            ListEditor {
                function labelFor(item: var): string {
                    const prettyName = root.builtinIcons[item.id];
                    if (prettyName)
                        return prettyName;
                    const label = item.id.replace(/([A-Z])/g, " $1");
                    return label.charAt(0).toUpperCase() + label.slice(1).toLowerCase();
                }

                function toggledFor(item: var): bool {
                    return item.enabled;
                }

                z: 1
                first: true
                values: Config.bar.statusIcons.values
                onItemMoved: (from, to) => GlobalConfig.bar.statusIcons.move(from, to)
                onItemRemoved: index => GlobalConfig.bar.statusIcons.remove(index)
                onItemToggled: (index, checked) => GlobalConfig.bar.statusIcons.at(index).enabled = checked
            }

            DialogSelectButton {
                id: addItemContainer

                rootParent: root.flickable
                icon: "add"
                label: Tr.tr("Add entry")
                header: Tr.tr("Add new entry")
                acceptLabel: Tr.trCtx("Add", "button")

                model: {
                    const builtins = Object.keys(root.builtinIcons).filter(id => !Config.bar.statusIcons.values.some(entry => entry.id === id)).map(k => ({
                                id: k,
                                label: root.builtinIcons[k]
                            }));
                    return builtins;
                }

                onAccepted: {
                    if (!selectedItem || Config.bar.statusIcons.values.some(entry => entry.id === selectedItem))
                        return;

                    GlobalConfig.bar.statusIcons.insert({
                        id: selectedItem,
                        enabled: true
                    });
                }
            }

            // Behaviour
        }
        SettingsCard {
            title: Tr.tr("Behaviour")
            icon: "tune"

            ToggleRow {
                first: true
                last: true
                text: Tr.tr("Popout on hover")
                subtext: Tr.tr("Show a details popout when hovering the status icons")
                checked: Config.bar.popouts.statusIcons
                onToggled: GlobalConfig.bar.popouts.statusIcons = checked
            }
        }
    }
}
