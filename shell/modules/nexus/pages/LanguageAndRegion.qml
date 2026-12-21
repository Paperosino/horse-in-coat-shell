pragma ComponentBehavior: Bound
import QtQuick
import "WeatherCountries.js" as Countries
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "language"

    property bool cityMode: GlobalConfig.services.weatherLocation.trim().length > 0
    property int resultLimit: 8
    property string countryCode
    property string countryQuery
    property string countryName
    property string cityQuery
    property string searchedCityQuery
    property var cityResults: []
    property bool citySearchLoading
    property string citySearchError
    property int citySearchGeneration

    readonly property list<MenuItem> weatherProviderItems: [
        MenuItem {
            text: "Open-Meteo"
            value: "open-meteo"
        },
        MenuItem {
            text: "wttr.in"
            value: "wttr.in"
        },
        MenuItem { text: "MET Norway"; value: "met.no" }
    ]
    readonly property MenuItem noBackup: MenuItem { text: Tr.tr("Disabled"); value: "off" }
    readonly property list<MenuItem> backupItems: [...weatherProviderItems.filter(item => item.value !== Weather.provider), noBackup]
    readonly property list<MenuItem> weatherLocationItems: [
        MenuItem {
            text: Tr.tr("Automatic by IP")
            value: "ip"
        },
        MenuItem {
            text: Tr.tr("City")
            value: "city"
        }
    ]

    function updateCityQuery(value: string): void {
        resultLimit = 8;
        cityQuery = value;
        searchedCityQuery = "";
        citySearchGeneration++;
        cityResults = [];
        citySearchError = "";
        citySearchLoading = false;
        if (value.trim().length >= 2)
            citySearchTimerObject.restart();
        else
            citySearchTimerObject.stop();
    }

    function searchCities(): void {
        const query = cityQuery.trim();
        if (query.length < 2 || query === searchedCityQuery)
            return;
        searchedCityQuery = query;
        citySearchLoading = true;
        citySearchError = "";
        const generation = ++citySearchGeneration;
        Weather.searchCities(query, results => {
            if (!root || generation !== root.citySearchGeneration)
                return;
            root.citySearchLoading = false;
            root.cityResults = results;
            root.citySearchError = results.length ? "" : Tr.tr("No matching cities");
        }, error => {
            if (!root || generation !== root.citySearchGeneration)
                return;
            root.citySearchLoading = false;
            root.searchedCityQuery = "";
            root.citySearchError = error;
        }, root.countryCode);
    }

    function chooseCity(result: var): void {
        citySearchTimerObject.stop();
        citySearchGeneration++;
        citySearchLoading = false;
        cityResults = [];
        citySearchError = "";
        Weather.selectCity(result);
        cityField.clear();
        cityQuery = "";
    }

    readonly property Timer citySearchTimer: Timer {
        id: citySearchTimerObject
        interval: 400
        onTriggered: root.searchCities()
    }

    readonly property Connections weatherLocationConnection: Connections {
        target: GlobalConfig.services
        function onWeatherLocationChanged(): void {
            root.cityMode = GlobalConfig.services.weatherLocation.trim().length > 0;
        }
    }

    Component.onDestruction: citySearchGeneration++

    // Temperature units (there must be one for each value of the TemperatureUnit enum)
    readonly property list<MenuItem> tempItems: [
        MenuItem {
            text: Tr.tr("Auto")
            value: TemperatureUnit.Auto
        },
        MenuItem {
            text: Tr.tr("°C")
            value: TemperatureUnit.Celsius
        },
        MenuItem {
            text: Tr.tr("°F")
            value: TemperatureUnit.Fahrenheit
        },
        MenuItem {
            text: Tr.tr("K")
            value: TemperatureUnit.Kelvin
        }
    ]

    // Data size units (there must be one for each value of the DataUnit enum)
    readonly property list<MenuItem> dataItems: [
        MenuItem {
            text: Tr.tr("Binary (KiB, MiB)")
            value: DataUnit.Binary
        },
        MenuItem {
            text: Tr.tr("Decimal (KB, MB)")
            value: DataUnit.Decimal
        }
    ]

    // Clock formats (there must be one for each value of the ClockFormat enum)
    readonly property list<MenuItem> clockItems: [
        MenuItem {
            text: Tr.tr("Auto")
            value: ClockFormat.Auto
        },
        MenuItem {
            text: Tr.tr("12-hour")
            value: ClockFormat.TwelveHour
        },
        MenuItem {
            text: Tr.tr("24-hour")
            value: ClockFormat.TwentyFourHour
        }
    ]

    title: Tr.tr("Language & region")

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth


        SettingsHero {
            id: formatPreview
            objectName: "formatPreview"
            visible: !root.compactHeader
            readonly property string formatName: (region.allFormats ? region.selected : "") || region.currentLocale || Tr.language || Qt.locale().name
            readonly property var locale: Qt.locale(formatName.split(".")[0])
            readonly property date example: new Date(2026, 10, 24, 16, 35)
            heading: Tr.tr("Format preview") + "  ·  " + example.toLocaleDateString(locale, Locale.LongFormat)
            hint: Number(12345.67).toLocaleString(locale, "f", 2) + "  ·  " + formatName
            illustration: Item {
                StyledText {
                    anchors.centerIn: parent
                    color: formatPreview.ink
                    font: Tokens.font.headline.medium
                    text: formatPreview.example.toLocaleTimeString(formatPreview.locale,
                        GlobalConfig.services.clockFormat === ClockFormat.TwelveHour ? "h:mm AP"
                        : GlobalConfig.services.clockFormat === ClockFormat.TwentyFourHour ? "HH:mm"
                        : formatPreview.locale.timeFormat(Locale.ShortFormat))
                }
            }
        }
        SettingsCard {
            title: Tr.tr("Language")
            icon: "language"

            SelectRow {
                objectName: "uiLanguage"
                first: true
                last: true
                label: Tr.tr("UI language")
                subtext: Tr.tr("The language used in the shell UI")
                active: GlobalConfig.general.language ? menuItems.find(i => i.modelData === Tr.language) ?? autoLang : autoLang
                onSelected: item => {
                    Tr.language = item.value ?? "";
                }

                menuItems: [autoLang, ...langItems.instances]

                MenuItem {
                    id: autoLang
                    value: ""

                    text: Tr.tr("System language")
                }

                Variants {
                    id: langItems

                    model: Tr.supportedLanguages

                    MenuItem {
                        required property string modelData
                        value: modelData

                        text: {
                            if (modelData === "ru_RU")
                                return "Русский";
                            if (modelData === "en_US")
                                return "English";
                            const locale = Qt.locale(modelData);
                            return locale.name === "C" ? modelData : locale.nativeLanguageName || locale.name;
                        }
                    }
                }
            }

        }
        RegionSection { id: region }

        SettingsCard {
            title: Tr.tr("Units")
            icon: "language"

            SelectRow {
                first: true
                label: Tr.tr("Temperature")
                subtext: Tr.tr("Units for weather temperatures")
                menuItems: root.tempItems
                active: root.tempItems.find(i => i.value === GlobalConfig.services.weatherUnits)
                onSelected: item => GlobalConfig.services.weatherUnits = item.value
            }

            SelectRow {
                label: Tr.tr("System temperatures")
                subtext: Tr.tr("Units for CPU and GPU temperatures")
                menuItems: root.tempItems
                active: root.tempItems.find(i => i.value === GlobalConfig.services.sensorUnits)
                onSelected: item => GlobalConfig.services.sensorUnits = item.value
            }

            SelectRow {
                last: true
                label: Tr.tr("Data sizes")
                subtext: Tr.tr("Units for data sizes and network speeds")
                menuItems: root.dataItems
                active: root.dataItems.find(i => i.value === GlobalConfig.services.dataUnits)
                onSelected: item => GlobalConfig.services.dataUnits = item.value
            }

            // Time & date
        }
        SettingsCard {
            title: Tr.tr("Time & date")
            icon: "language"

            SelectRow {
                first: true
                last: true
                label: Tr.tr("Clock format")
                subtext: Tr.tr("How times are shown across the shell")
                menuOnTop: true
                menuItems: root.clockItems
                active: root.clockItems.find(i => i.value === GlobalConfig.services.clockFormat)
                onSelected: item => GlobalConfig.services.clockFormat = item.value
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Weather")
            icon: "language"

            ToggleRow {
                objectName: "weatherEnabled"
                first: true
                text: Tr.tr("Enable weather")
                checked: GlobalConfig.services.weatherEnabled
                onToggled: GlobalConfig.services.weatherEnabled = checked
            }

            SelectRow {
                objectName: "weatherProvider"
                label: Tr.tr("Weather provider")
                subtext: Weather.provider === "met.no" ? Tr.tr("Up to 7 days, device time") : Weather.provider === "wttr.in" ? Tr.tr("3-day forecast, every 3 hours") : Tr.tr("7-day forecast, hourly")
                menuItems: root.weatherProviderItems
                active: root.weatherProviderItems.find(item => item.value === Weather.provider)
                updateActiveOnSelection: false
                onSelected: item => Weather.chooseProvider(item.value)
            }

            SelectRow {
                objectName: "weatherBackupProvider"
                label: Tr.tr("Backup weather provider")
                subtext: Tr.tr("Both services receive the same coordinates. The primary forecast takes priority when ready.")
                menuItems: root.backupItems
                active: root.backupItems.find(item => item.value === Weather.backup) ?? root.noBackup
                updateActiveOnSelection: false
                onSelected: item => GlobalConfig.services.weatherBackupProvider = item.value
            }

            InfoRow {
                visible: GlobalConfig.services.weatherEnabled && !!Weather.activeProvider
                label: Tr.tr("Showing forecast from")
                value: Weather.providerName + (Weather.usingBackup ? " · " + Tr.tr("Backup forecast") : "")
            }

            SelectRow {
                objectName: "weatherLocation"
                label: Tr.tr("Weather location")
                subtext: root.cityMode ? Tr.tr("Choose a city below") : Tr.tr("Determine the city from your public IP address")
                menuItems: root.weatherLocationItems
                active: root.weatherLocationItems.find(item => item.value === (root.cityMode ? "city" : "ip"))
                onSelected: item => {
                    root.cityMode = item.value === "city";
                    if (!root.cityMode) {
                        citySearchTimerObject.stop();
                        root.citySearchGeneration++;
                        root.citySearchLoading = false;
                        root.cityResults = [];
                        root.citySearchError = "";
                        root.cityQuery = "";
                        cityField.clear();
                        Weather.useAutomaticLocation();
                    } else {
                        cityField.field.forceActiveFocus();
                    }
                }
            }

            InfoRow {
                visible: root.cityMode && GlobalConfig.services.weatherLocation.trim().length > 0
                label: Tr.tr("Selected city")
                value: GlobalConfig.services.weatherLocationLabel || GlobalConfig.services.weatherLocationName || Weather.city || GlobalConfig.services.weatherLocation
            }

            TextFieldRow {
                id: countryField
                objectName: "weatherCountry"
                visible: root.cityMode && !root.countryCode
                label: Tr.tr("Filter by country")
                placeholderText: Tr.tr("All countries")
                subtext: Tr.tr("Enter a country name or ISO code")
                onValueEdited: value => root.countryQuery = value
            }

            Repeater {
                model: root.cityMode ? Countries.matches(root.countryQuery, Tr.language.startsWith("ru")) : []
                RowButton {
                    required property var modelData
                    text: modelData.name + " · " + modelData.code
                    icon: "public"
                    onClicked: {
                        root.countryCode = modelData.code;
                        root.countryName = modelData.name;
                        countryField.clear();
                        root.countryQuery = "";
                        root.updateCityQuery(root.cityQuery);
                        cityField.field.forceActiveFocus();
                    }
                }
            }

            RowButton {
                visible: root.cityMode && !!root.countryCode
                text: root.countryName + " · " + Tr.tr("Clear country filter")
                icon: "close"
                onClicked: {
                    root.countryCode = "";
                    root.updateCityQuery(root.cityQuery);
                }
            }

            TextFieldRow {
                id: cityField
                objectName: "weatherCitySearch"
                visible: root.cityMode
                label: Tr.tr("Weather city")
                subtext: Tr.tr("Enter a city or coordinates, e.g. 55.7558, 37.6173")
                placeholderText: Tr.tr("City name")
                onValueEdited: value => root.updateCityQuery(value)
                onEditingFinished: value => {
                    citySearchTimerObject.stop();
                    root.searchCities();
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.largeIncreased
                Layout.rightMargin: Tokens.padding.largeIncreased
                Layout.topMargin: Tokens.padding.small
                Layout.bottomMargin: Tokens.padding.small
                visible: root.cityMode && (root.citySearchLoading || root.citySearchError || root.cityQuery.trim().length < 2)
                text: root.citySearchLoading ? Tr.tr("Searching for cities…") : root.citySearchError || Tr.tr("Enter at least two characters to search")
                color: root.citySearchError ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.cityMode ? root.cityResults.slice(0, root.resultLimit) : []

                RowButton {
                    required property var modelData
                    required property int index
                    objectName: "weatherCityResult_" + index
                    text: modelData.name
                    subtext: modelData.label
                    icon: "location_city"
                    onClicked: root.chooseCity(modelData)
                }
            }

            RowButton {
                visible: root.cityMode && root.resultLimit < root.cityResults.length
                text: Tr.tr("More cities")
                icon: "expand_more"
                onClicked: root.resultLimit += 8
            }

            InfoRow {
                label: Tr.tr("Current weather location")
                value: Weather.loading && !Weather.cc ? Tr.tr("Loading weather…") : Weather.error || Weather.city || Tr.tr("Automatic by IP")
            }

            RowButton {
                objectName: "weatherRefresh"
                last: true
                text: Tr.tr("Refresh weather")
                disabled: !GlobalConfig.services.weatherEnabled || Weather.loading
                onClicked: Weather.reload()
            }

            // Units
        }
    }
}
