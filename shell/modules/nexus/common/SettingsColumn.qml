pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config

// A page uses one row gap. Section headings add one more gap above them,
// except at the top. Keep these independent of the height of translated text.
ColumnLayout {
    id: column
    readonly property real rowGap: Tokens.spacing.small
    readonly property real sectionGap: Tokens.spacing.large
    readonly property Item firstEntry: {
        for (const item of children)
            if (item.visible && !(item instanceof Repeater)) return item;
        return null;
    }
    function beforeSection(section: Item): real {
        return section === firstEntry ? 0 : Math.max(0, sectionGap - spacing);
    }
    spacing: rowGap
}
