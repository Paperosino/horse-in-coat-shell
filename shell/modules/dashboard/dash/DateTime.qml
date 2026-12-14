pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

Column {
    anchors.centerIn: parent
    width: Math.max(1, parent.width - 2 * Tokens.padding.medium)
    spacing: Tokens.spacing.extraSmall
    StyledText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        color: Colours.palette.m3onPrimaryContainer
        font: Tokens.font.clock.size(40).weight(Font.DemiBold).build()
        fontSizeMode: Text.HorizontalFit
        minimumPointSize: 16
        text: Time.hourStr + ":" + Time.minuteStr + (Config.dashboard.showClockSeconds ? ":" + Time.format("ss") : "")
            + (Units.twelveHourClock ? " " + Time.amPmStr : "")
    }
    StyledText {
        width: parent.width
        text: Time.format("dddd, d MMMM")
        horizontalAlignment: Text.AlignHCenter
        font: Tokens.font.title.small
        color: Colours.palette.m3onPrimaryContainer
        wrapMode: Text.Wrap
    }
}
