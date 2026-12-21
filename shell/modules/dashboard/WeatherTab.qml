import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services
import qs.utils

Item {
    id: root

    required property ScreenState screenState
    readonly property var today: Weather.forecast && Weather.forecast.length > 0 ? Weather.forecast[0] : null

    implicitWidth: (Weather.cc ? 860 : 660) * Tokens.scale
    implicitHeight: Weather.cc ? layout.implicitHeight : empty.implicitHeight + 2 * Tokens.padding.large
    Component.onCompleted: Weather.reload()

    ShellSurface {
        anchors.fill: parent
        visible: !Weather.cc
        color: Colours.palette.m3surfaceContainerHigh
        radius: Tokens.rounding.extraLarge
        ColumnLayout {
            id: empty
            anchors.centerIn: parent
            width: parent.width - 2 * Tokens.padding.large
            spacing: Tokens.spacing.medium
            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: Weather.icon
                color: Colours.palette.m3secondary
                fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.6).build()
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Weather.description
                textFormat: Text.PlainText
                font: Tokens.font.title.medium
                wrapMode: Text.Wrap
            }
            GridLayout {
                columns: root.width < 484 * Tokens.scale ? 1 : 2
                Layout.alignment: Qt.AlignHCenter
                IconTextButton {
                    visible: GlobalConfig.services.weatherEnabled
                    disabled: Weather.loading
                    type: IconTextButton.Tonal
                    icon: "refresh"
                    text: Tr.tr("Refresh")
                    onClicked: Weather.reload()
                }
                IconTextButton {
                    icon: "settings"
                    text: Tr.tr("Weather settings")
                    onClicked: {
                        root.screenState.dashboard = false;
                        WindowFactory.openPage("region");
                    }
                }
            }
        }
    }
    ColumnLayout {
        id: layout
        visible: !!Weather.cc

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        GridLayout {
            columns: root.width < 700 * Tokens.scale ? 1 : 3
            Layout.leftMargin: Tokens.padding.large
            Layout.rightMargin: Tokens.padding.large
            Layout.fillWidth: true

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    text: Weather.city || Weather.loc || Tr.tr("Weather")
                    font: Tokens.font.body.builders.large.size(28).weight(Font.DemiBold).build()
                    color: Colours.palette.m3onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    text: Time.date.toLocaleDateString(Tr.locale, Tr.language.startsWith("ru") ? "dddd, d MMMM" : "dddd, MMMM d")
                        + " · " + Weather.providerName + (Weather.usingBackup ? " · " + Tr.tr("Backup forecast") : "")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            RowLayout {
                Layout.maximumWidth: root.width * 0.6
                spacing: Tokens.spacing.small
                MaterialIcon {
                    text: Weather.icon
                    fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.35).build()
                    color: Colours.palette.m3secondary
                }
                ColumnLayout {
                    spacing: 0
                    StyledText {
                        text: Weather.temp
                        font: Tokens.font.title.large
                        color: Colours.palette.m3primary
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        wrapMode: Text.Wrap
                        text: Weather.description
                        font: Tokens.font.body.small
                    }
                }
            }

            Row {
                spacing: Tokens.spacing.largeIncreased

                WeatherStat {
                    icon: "wb_twilight"
                    label: Tr.tr("Sunrise")
                    value: Weather.sunrise
                    colour: Colours.palette.m3tertiary
                }

                WeatherStat {
                    icon: "bedtime"
                    label: Tr.tr("Sunset")
                    value: Weather.sunset
                    colour: Colours.palette.m3tertiary
                }
            }
        }

        StyledText {
            visible: hours.count > 0
            text: Tr.tr("Hourly forecast")
            font: Tokens.font.title.medium
        }
        ForecastStrip { id: hours; hourly: true; visible: count > 0 }
        StyledText {
            text: Tr.tr("%1-day forecast").arg(Weather.forecast.length)
            font: Tokens.font.title.medium
        }
        ForecastStrip { hourly: false; onDayChosen: date => hours.showDate(date) }

        GridLayout {
            Layout.fillWidth: true
            columns: root.width < 650 * Tokens.scale ? 1 : 3
            rowSpacing: Tokens.spacing.medium
            columnSpacing: Tokens.spacing.medium

            DetailCard {
                icon: "water_drop"
                label: Tr.tr("Humidity")
                value: Strings.percent(Weather.humidity)
                colour: Colours.palette.m3secondary
            }
            DetailCard {
                icon: "thermostat"
                label: Tr.trCtx("Feels like", "apparent temperature")
                value: Weather.feelsLike
                colour: Colours.palette.m3primary
            }
            DetailCard {
                icon: "air"
                label: Tr.tr("Wind")
                value: Weather.windSpeed ? Tr.tr("%1 km/h").arg(Weather.windSpeed) : "--"
                colour: Colours.palette.m3tertiary
            }
        }

    }

    component DetailCard: StyledRect {
        id: detailRoot

        property string icon
        property string label
        property string value
        property color colour

        Layout.fillWidth: true
        implicitHeight: Math.max(60 * Tokens.scale, detailRow.implicitHeight + Tokens.padding.medium * 2)
        radius: Tokens.rounding.medium
        color: Colours.palette.m3surfaceContainerHigh

        RowLayout {
            id: detailRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: detailRoot.icon
                color: detailRoot.colour
                fontStyle: Tokens.font.icon.large
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    text: detailRoot.label
                    font: Tokens.font.body.small
                    opacity: 0.7
                    horizontalAlignment: Text.AlignLeft
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    text: detailRoot.value
                    font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                    horizontalAlignment: Text.AlignLeft
                }
            }
        }
    }

    component WeatherStat: Row {
        id: weatherStat

        property string icon
        property string label
        property string value
        property color colour

        spacing: Tokens.spacing.small

        MaterialIcon {
            text: weatherStat.icon
            fontStyle: Tokens.font.icon.extraLarge
            color: weatherStat.colour
        }

        Column {
            StyledText {
                text: weatherStat.label
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
            StyledText {
                text: weatherStat.value
                font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                color: Colours.palette.m3onSurface
            }
        }
    }
}
