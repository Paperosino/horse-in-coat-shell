pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services
StyledRect {
    id: root
    property string icon: "palette"
    property string title
    property string description
    property list<string> badges: []
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + Tokens.padding.large * 2
    radius: Tokens.rounding.large
    color: Colours.palette.m3secondaryContainer
    ColumnLayout {
        id: content
        anchors { left:parent.left;right:parent.right;top:parent.top;margins:Tokens.padding.large }
        spacing: Tokens.spacing.medium
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.large
            MaterialIcon { text:root.icon; fontStyle:Tokens.font.icon.extraLarge; color:Colours.palette.m3onSecondaryContainer }
            ColumnLayout {
                Layout.fillWidth:true
                StyledText { Layout.fillWidth:true;text:root.title;font:Tokens.font.title.medium;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:Colours.palette.m3onSecondaryContainer }
                StyledText { Layout.fillWidth:true;visible:!!text;text:root.description;font:Tokens.font.body.small;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:Colours.palette.m3onSecondaryContainer }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.badges.length > 0
            text: root.badges.join("   •   ")
            textFormat: Text.PlainText
            font: Tokens.font.label.medium
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSecondaryContainer
        }
    }
}
