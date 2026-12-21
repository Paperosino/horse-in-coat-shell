pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ListView {
    id: root
    required property bool hourly
    signal dayChosen(string date)
    objectName: hourly ? "forecastHours" : "forecastDays"
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredHeight: Math.ceil(Math.max(96 * Tokens.scale, metrics.height * 2 + Tokens.font.icon.large.pointSize * 1.5 + Tokens.padding.medium * 2))
    FontMetrics { id: metrics; font: Tokens.font.body.small }
    model: hourly ? Weather.hourlyForecast : Weather.forecast
    orientation: ListView.Horizontal
    boundsBehavior: Flickable.StopAtBounds
    spacing: Tokens.spacing.small
    readonly property real minimumCell: Math.max((hourly ? 104 : 148) * Tokens.scale,
        metrics.advanceWidth(hourly ? "−22° · 100%" : "−22°C / −15°C") + Tokens.padding.large)
    readonly property int columns: Math.max(1, Math.floor((width + spacing) / (minimumCell + spacing)))
    readonly property real cellWidth: Math.max(1, (width + spacing) / columns - spacing)
    snapMode: ListView.SnapToItem
    onDraggingChanged: if (dragging) {
        settle.stop();
        snap.stop();
    }
    Anim {
        id: snap
        target: root
        property: "contentX"
        type: Anim.FastEffects
    }
    Timer {
        id: settle
        interval: 120
        onTriggered: if (!root.dragging) {
            const step = root.cellWidth + root.spacing;
            snap.to = Math.round(root.contentX / step) * step;
            snap.start();
        }
    }
    clip: true
    reuseItems: true
    function showDate(date: string): void {
        const index = Weather.hourlyForecast.findIndex(h => Qt.formatDate(new Date(h.timestamp),"yyyy/MM/dd") === date);
        if (index >= 0) {
            settle.stop();
            snap.stop();
            positionViewAtIndex(index, ListView.Beginning);
        }
    }
    MouseArea {
        parent: root
        anchors.fill: parent
        z: 2
        acceptedButtons: Qt.NoButton
        onWheel: event => {
            const delta = event.pixelDelta.x || event.pixelDelta.y || (event.angleDelta.x || event.angleDelta.y) * Tokens.scale;
            const next = Math.max(0, Math.min(root.contentWidth - root.width, root.contentX - delta));
            event.accepted = next !== root.contentX;
            if (event.accepted) {
                snap.stop();
                root.cancelFlick();
                root.contentX = next;
                settle.restart();
            }
        }
    }
    delegate: StyledRect {
        id: card
        required property int index
        required property var modelData
        width: root.cellWidth
        height: root.height
        color: index === 0 ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
        readonly property color ink: index === 0 ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
        radius: Tokens.rounding.large
        Column {
            id: dataColumn
            anchors.centerIn: parent
            width: parent.width - Tokens.padding.medium
            spacing: Tokens.spacing.extraSmall
            StyledText {
                width: parent.width
                fontSizeMode: Text.HorizontalFit
                horizontalAlignment: Text.AlignHCenter
                text: root.hourly ? Qt.formatDateTime(new Date(card.modelData.timestamp), Units.twelveHourClock ? "h AP" : "hh:mm")
                    : card.index === 0 ? Tr.trCtx("Today", "forecast column") : new Date(card.modelData.date).toLocaleDateString(Tr.locale, "ddd d MMM")
                color: card.ink
                font: Tokens.font.label.medium
            }
            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.modelData.icon
                fontStyle: Tokens.font.icon.large
                color: card.ink
            }
            StyledText {
                width: parent.width
                fontSizeMode: Text.HorizontalFit
                horizontalAlignment: Text.AlignHCenter
                text: root.hourly ? Weather.formatTemp(card.modelData.tempC, true)
                    + (card.modelData.precipChance == null ? "" : " · " + Strings.percent(card.modelData.precipChance))
                    : Tr.trCtx("%1 / %2", "min/max temperature").arg(Weather.formatTemp(card.modelData.minTempC,true)).arg(Weather.formatTemp(card.modelData.maxTempC,true))
                color: card.ink
                font: Tokens.font.body.small
            }
        }
        TapHandler {
            enabled: !root.hourly
            onTapped: root.dayChosen(card.modelData.date)
        }
    }
}
