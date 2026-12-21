pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import qs.utils
import "WeatherData.js" as WeatherData

Singleton {
    id: root

    property string city
    property string loc
    property var cc
    property list<var> forecast
    property list<var> hourlyForecast

    property bool locationRequestPending: false
    property bool citiesLoaded: false
    property string pendingCoords
    property string error
    property bool weatherRequestPending: false
    property bool cityRequestPending: false
    property int locationGeneration: 0
    readonly property bool loading: locationRequestPending || weatherRequestPending || cityRequestPending
    readonly property var providers: WeatherData.pair(GlobalConfig.services.weatherProvider, GlobalConfig.services.weatherBackupProvider)
    readonly property string provider: providers[0]
    readonly property string backup: providers[1]
    property string activeProvider: ""
    readonly property string providerName: providerTitle(activeProvider || provider)
    readonly property bool usingBackup: activeProvider !== "" && activeProvider === backup
    readonly property var cache: new Map()
    readonly property var inFlight: new Map()
    function providerTitle(id: string): string {
        return id === "met.no" ? "MET Norway" : id === "wttr.in" ? "wttr.in" : "Open-Meteo";
    }
    function chooseProvider(id: string): void {
        const previous = provider;
        const swap = id === backup;
        GlobalConfig.services.weatherProvider = id;
        if (swap) GlobalConfig.services.weatherBackupProvider = previous;
    }

    readonly property string icon: cc ? Icons.getWeatherIcon(cc.weatherCode) : "cloud_alert"
    readonly property string description: cc ? getWeatherCondition(cc.weatherCode)
        : loading ? Tr.tr("Loading weather…") : error || Tr.tr("No weather")
    readonly property string temp: formatTemp(cc?.tempC)
    readonly property string feelsLike: formatTemp(cc?.feelsLikeC)
    readonly property int humidity: cc?.humidity ?? 0
    readonly property real windSpeed: cc?.windSpeed ?? 0
    readonly property string sunrise: cc?.sunrise ? Qt.formatDateTime(new Date(cc.sunrise), Units.twelveHourClock ? "h:mm A" : "h:mm") : "--:--"
    readonly property string sunset: cc?.sunset ? Qt.formatDateTime(new Date(cc.sunset), Units.twelveHourClock ? "h:mm A" : "h:mm") : "--:--"

    readonly property var cachedCities: new Map()

    Component.onCompleted: { if (GlobalConfig.services.weatherEnabled) hourly.start(); reload(); }

    function formatTemp(temp: var, compact = false): string {
        const unit = GlobalConfig.services.weatherUnits;
        const value = temp !== undefined && temp !== null && Number.isFinite(temp) ? Math.round(Units.toTemperature(temp, unit)) : "--";
        return Units.formatTemp(value, unit, compact);
    }

    IpcHandler {
        target: "weather"
        function refresh(): void { root.reload(); }
        function status(): string {
            return JSON.stringify({enabled:GlobalConfig.services.weatherEnabled,loading:root.loading,
                city:root.city,coordinates:root.loc,temperature:root.cc?.tempC ?? null,
                provider:root.provider,backup:root.backup,activeProvider:root.activeProvider,locationMode:GlobalConfig.services.weatherLocation.trim() ? "city" : "ip",
                error:root.error,forecastDays:root.forecast.length});
        }
    }

    function reload(): void {
        if (!GlobalConfig.services.weatherEnabled)
            return;
        const configLocation = GlobalConfig.services.weatherLocation.trim();

        if (configLocation) {
            if (configLocation.indexOf(",") !== -1 && !isNaN(parseFloat(configLocation.split(",")[0]))) {
                const parts = configLocation.split(",").map(s => s.trim());
                const [lat, lon] = parts.map(Number);
                if (parts.length !== 2 || parts.some(s => !s) || !Number.isFinite(lat) || !Number.isFinite(lon)
                    || Math.abs(lat) > 90 || Math.abs(lon) > 180) {
                    error = Tr.tr("Invalid weather coordinates");
                    return;
                }
                loc = `${lat},${lon}`;
                if (GlobalConfig.services.weatherLocationName)
                    city = GlobalConfig.services.weatherLocationName;
                else
                    fetchCityFromCoords(loc);
                fetchWeatherData();
            } else {
                fetchCoordsFromCity(configLocation);
            }
        } else if (locationRequestPending || weatherRequestPending) {
            return;
        } else if (!loc || timer.elapsed() > 900) {
            locationRequestPending = true;
            const generation = locationGeneration;

            fetchIpLocation(generation);
        } else if (loc) {
            fetchWeatherData();
        }
    }

    function obsoleteRequest(generation: int): bool {
        if (generation === locationGeneration && GlobalConfig.services.weatherEnabled)
            return false;
        if (GlobalConfig.services.weatherEnabled)
            Qt.callLater(() => root.reload());
        return true;
    }

    function fail(message: string): void {
        error = message;
        retryTimer.restart();
    }

    function fetchIpLocation(generation: int): void {
        locationRequestPending = true;
        Requests.get("https://ipwho.is/", text => {
            locationRequestPending = false;
            if (obsoleteRequest(generation))
                return;
            try {
                const response = JSON.parse(text);
                const lat = response.latitude, lon = response.longitude;
                if (!response.success || !Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat) > 90 || Math.abs(lon) > 180)
                    throw new Error("invalid location");
                if (loc !== `${lat},${lon}`) resetForecast();
                city = fixCityName(response.city ?? "");
                loc = `${lat},${lon}`;
                timer.restart();
                fetchWeatherData();
            } catch (err) {
                root.fail(Tr.tr("Unable to determine weather location"));
            }
        }, err => {
            locationRequestPending = false;
            if (!obsoleteRequest(generation))
                root.fail(Tr.tr("Unable to determine weather location"));
        });
    }

    function fixCityName(cityName: string): string {
        if (!cityName)
            return "";
        const mapping = {
            // Polish
            "Poznan": "Poznań",
            "Wroclaw": "Wrocław",
            "Krakow": "Kraków",
            "Gdansk": "Gdańsk",
            "Lodz": "Łódź",
            "Rzeszow": "Rzeszów",
            "Torun": "Toruń",
            "Bialystok": "Białystok",
            "Czestochowa": "Częstochowa",
            "Plock": "Płock",
            "Ruda Slaska": "Ruda Śląska",
            "Dabrowa Gornicza": "Dąbrowa Górnicza",
            "Elblag": "Elbląg",
            "Gorzow Wielkopolski": "Gorzów Wielkopolski",
            "Zielona Gora": "Zielona Góra",
            "Slupsk": "Słupsk",

            // German
            "Munchen": "München",
            "Koln": "Köln",
            "Dusseldorf": "Düsseldorf",
            "Nurnberg": "Nürnberg",

            // French & Spanish & Portuguese
            "Sao Paulo": "São Paulo",
            "Montreal": "Montréal",
            "Quebec": "Québec",
            "Bogota": "Bogotá",
            "Medellin": "Medellín",
            "Cordoba": "Córdoba",

            // Turkish
            "Istanbul": "İstanbul",
            "Izmir": "İzmir",

            // Scandinavian & others
            "Malmo": "Malmö",
            "Goteborg": "Göteborg",
            "Zurich": "Zürich",
            "Geneve": "Genève"
        };
        return mapping[cityName] || cityName;
    }

    function cacheCity(coords: string, cityName: string): void {
        cachedCities.set(coords, cityName);
        citiesSaveTimer.restart();
    }

    function citySearchLanguage(query: string): string {
        if (/ў/i.test(query))
            return "be";
        if (/[іїєґ]/i.test(query))
            return "uk";
        if (/[а-яё]/i.test(query))
            return "ru";
        const language = (Tr.language || Qt.locale().name).split("_")[0].toLowerCase();
        return /^[a-z]{2}$/.test(language) ? language : "en";
    }

    function searchCities(query: string, onSuccess: var, onError: var, country = ""): void {
        if (/^[+-]?[\d.]+\s*,/.test(query.trim())) {
            const point = WeatherData.coordinates(query);
            if (!point) onError(Tr.tr("Invalid weather coordinates"));
            else onSuccess([{name:point.join(", "),label:Tr.tr("Coordinates"),latitude:point[0],longitude:point[1]}]);
            return;
        }
        const filter = /^[A-Z]{2}$/.test(country) ? "&countryCode=" + country : "";
        const lang = citySearchLanguage(query);
        const url = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(query.trim())}&count=100&language=${lang}&format=json${filter}`;
        Requests.get(url, text => {
            try {
                const json = JSON.parse(text);
                if (json.error)
                    throw new Error("city search failed");
                const results = (json.results ?? []).filter(result => typeof result.name === "string" && result.name.trim()
                    && Number.isFinite(result.latitude)
                    && Number.isFinite(result.longitude) && Math.abs(result.latitude) <= 90
                    && Math.abs(result.longitude) <= 180).map(result => ({
                        name:fixCityName(result.name), countryCode:result.country_code ?? "",
                        label:[fixCityName(result.name), result.admin1, result.country]
                            .filter((value, index, values) => value && values.indexOf(value) === index).join(", "),
                        latitude:result.latitude, longitude:result.longitude
                    }));
                onSuccess(results);
            } catch (err) {
                onError(Tr.tr("Unable to search for cities"));
            }
        }, err => onError(Tr.tr("Unable to search for cities")));
    }

    function selectCity(result: var): void {
        if (!result?.name || !Number.isFinite(result.latitude) || !Number.isFinite(result.longitude)
            || Math.abs(result.latitude) > 90 || Math.abs(result.longitude) > 180)
            return;
        GlobalConfig.services.weatherCountryCode = result.countryCode || "";
        GlobalConfig.services.weatherLocationName = result.name;
        GlobalConfig.services.weatherLocationLabel = result.label || result.name;
        GlobalConfig.services.weatherLocation = `${result.latitude},${result.longitude}`;
    }

    function useAutomaticLocation(): void {
        GlobalConfig.services.weatherCountryCode = "";
        GlobalConfig.services.weatherLocationName = "";
        GlobalConfig.services.weatherLocationLabel = "";
        GlobalConfig.services.weatherLocation = "";
    }

    function fetchCityFromCoords(coords: string): void {
        if (cachedCities.has(coords)) {
            city = cachedCities.get(coords);
            return;
        }

        // Defer until cache is loaded
        if (!citiesLoaded) {
            pendingCoords = coords;
            return;
        }

        const [lat, lon] = coords.split(",").map(s => s.trim());
        const lang = citySearchLanguage("");

        const nominatimUrl = `https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lon}&format=geocodejson&accept-language=${lang}`;
        const nominatimHeaders = {
            "User-Agent": `hics-shell/${CUtils.version}`
        };

        Requests.get(nominatimUrl, text => {
            if (coords !== loc || !GlobalConfig.services.weatherEnabled)
                return;
            let geo;
            try {
                geo = JSON.parse(text).features?.[0]?.properties.geocoding;
            } catch (error) {
                console.warn(lc, `Unable to parse response from nominatim: ${error}`);
                city = Tr.trCtx("Unknown city", "weather location unavailable");
                return;
            }

            if (geo) {
                const geoCity = geo.type === "city" ? geo.name : geo.city;
                if (geoCity) {
                    city = fixCityName(geoCity);
                    cacheCity(coords, city);
                    return;
                }
            }

            console.warn(lc, "No locality in nominatim response");
            city = Tr.trCtx("Unknown city", "weather location unavailable");
        }, error => {
            if (coords !== loc || !GlobalConfig.services.weatherEnabled)
                return;
            console.warn(lc, `Nominatim request failed: ${error}`);
            city = Tr.trCtx("Unknown city", "weather location unavailable");
        }, nominatimHeaders);
    }

    function fetchCoordsFromCity(cityName: string): void {
        if (cityRequestPending)
            return;
        cityRequestPending = true;
        const generation = locationGeneration;
        const lang = citySearchLanguage(cityName);
        const url = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(cityName)}&count=1&language=${lang}&format=json`;

        Requests.get(url, text => {
            cityRequestPending = false;
            if (obsoleteRequest(generation))
                return;
            try {
                const json = JSON.parse(text);
                if (json.results && json.results.length > 0) {
                    const result = json.results[0];
                    if (!Number.isFinite(result.latitude) || !Number.isFinite(result.longitude))
                        throw new Error("invalid coordinates");
                    loc = result.latitude + "," + result.longitude;
                    city = fixCityName(result.name);
                    fetchWeatherData();
                } else {
                    error = Tr.tr("Weather location not found");
                }
            } catch (err) {
                root.fail(Tr.tr("Unable to determine weather location"));
            }
        }, err => {
            cityRequestPending = false;
            if (!obsoleteRequest(generation))
                root.fail(Tr.tr("Unable to determine weather location"));
        });
    }

    function fetchWeatherData(): void {
        if (!GlobalConfig.services.weatherEnabled || !loc || weatherRequestPending) return;
        const generation = locationGeneration, point = loc;
        weatherRequestPending = true;
        WeatherData.race(provider, backup, root.requestForecast, (id, data) => {
            if (generation !== locationGeneration || point !== loc || !GlobalConfig.services.weatherEnabled) return;
            activeProvider = id;
            cc = data.current;
            forecast = data.forecast.map(day => Object.assign({icon:Icons.getWeatherIcon(day.weatherCode)}, day));
            hourlyForecast = data.hourly.map(hour => Object.assign({icon:Icons.getWeatherIcon(hour.weatherCode)}, hour));
            error = "";
            retryTimer.stop();
        }, winner => {
            if (generation !== locationGeneration) return;
            weatherRequestPending = false;
            if (!winner) root.fail(Tr.tr("Unable to load weather"));
        });
    }

    function requestForecast(id: string, done: var): void {
        const url = getWeatherUrl(id);
        const key = locationGeneration + ":" + url;
        const saved = cache.get(url);
        function decode(text) {
            try { return WeatherData.parse(id, JSON.parse(text), new Date()); }
            catch (err) { return null; }
        }
        if (saved && saved.until > Date.now() && saved.day === localDay) {
            done(decode(saved.body));
            return;
        }
        if (inFlight.has(key)) {
            inFlight.get(key).push(done);
            return;
        }
        inFlight.set(key, [done]);
        const day = localDay;
        function complete(data) {
            const callbacks = root.inFlight.get(key);
            root.inFlight.delete(key);
            for (const callback of callbacks) callback(data);
        }
        Requests.get(url, (text, meta) => {
            const data = decode(text);
            if (data && id === "met.no" && day === root.localDay) {
                const expires = Date.parse(meta?.headers?.expires ?? "");
                if (root.cache.size >= 8) root.cache.delete(root.cache.keys().next().value);
                root.cache.set(url, {day, body:text, until:Number.isFinite(expires) ? expires : Date.now()+600000});
            }
            complete(data);
        }, () => complete(null), {"User-Agent":"hics/" + CUtils.version + " (https://github.com/Paperosino/horse-in-coat-shell)"});
    }

    function getWeatherUrl(provider: string): string {
        const [lat, lon] = loc.split(",").map(Number);
        if (provider === "met.no")
            return `https://api.met.no/weatherapi/locationforecast/2.0/complete?lat=${lat.toFixed(4)}&lon=${lon.toFixed(4)}`;
        if (provider === "wttr.in")
            return `https://wttr.in/${lat},${lon}?format=j1`;
        const baseUrl = "https://api.open-meteo.com/v1/forecast";
        const params = ["latitude=" + lat, "longitude=" + lon, "hourly=weather_code,temperature_2m,precipitation_probability", "daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset", "current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m", "timezone=auto", "forecast_days=7"];

        return baseUrl + "?" + params.join("&");
    }

    function resetForecast(): void {
        root.activeProvider = "";
        root.cc = null;
        root.forecast = [];
        root.hourlyForecast = [];
        root.error = "";
    }

    function getWeatherCondition(code: string): string {
        const conditions = {
            "0": Tr.tr("Clear"),
            "1": Tr.tr("Clear"),
            "2": Tr.tr("Partly cloudy"),
            "3": Tr.tr("Overcast"),
            "45": Tr.tr("Fog"),
            "48": Tr.tr("Fog"),
            "51": Tr.tr("Drizzle"),
            "53": Tr.tr("Drizzle"),
            "55": Tr.tr("Drizzle"),
            "56": Tr.tr("Freezing drizzle"),
            "57": Tr.tr("Freezing drizzle"),
            "61": Tr.tr("Light rain"),
            "63": Tr.tr("Rain"),
            "65": Tr.tr("Heavy rain"),
            "66": Tr.tr("Light rain"),
            "67": Tr.tr("Heavy rain"),
            "71": Tr.tr("Light snow"),
            "73": Tr.tr("Snow"),
            "75": Tr.tr("Heavy snow"),
            "77": Tr.tr("Snow"),
            "80": Tr.tr("Light rain"),
            "81": Tr.tr("Rain"),
            "82": Tr.tr("Heavy rain"),
            "85": Tr.tr("Light snow showers"),
            "86": Tr.tr("Heavy snow showers"),
            "95": Tr.tr("Thunderstorm"),
            "96": Tr.tr("Thunderstorm with hail"),
            "99": Tr.tr("Thunderstorm with hail")
        };
        return conditions[code] || Tr.trCtx("Unknown", "weather condition");
    }

    onCitiesLoadedChanged: {
        if (!citiesLoaded || !pendingCoords)
            return;

        const coords = pendingCoords;
        pendingCoords = "";
        fetchCityFromCoords(coords);
    }

    onLocationGenerationChanged: weatherRequestPending = false
    function reloadProviders(): void {
        locationGeneration++;
        resetForecast();
        reload();
    }
    Connections {
        function onWeatherEnabledChanged(): void {
            root.locationGeneration++;
            hourly.running = GlobalConfig.services.weatherEnabled;
            if (!GlobalConfig.services.weatherEnabled) root.resetForecast();
            root.reload();
        }
        function onWeatherLocationChanged(): void {
            root.locationGeneration++;
            root.loc = "";
            root.city = "";
            root.resetForecast();
            retryTimer.restart();
            root.reload();
        }
        function onWeatherProviderChanged(): void { Qt.callLater(root.reloadProviders); }
        function onWeatherBackupProviderChanged(): void { Qt.callLater(root.reloadProviders); }
        function onWeatherLocationNameChanged(): void {
            if (GlobalConfig.services.weatherLocation.trim() && GlobalConfig.services.weatherLocationName)
                root.city = GlobalConfig.services.weatherLocationName;
        }

        target: GlobalConfig.services
    }

    readonly property string localDay: Time.date.toDateString()
    onLocalDayChanged: {
        if (GlobalConfig.services.weatherEnabled) {
            // Forecast slot zero is labelled "Today" on the dashboard and lock screen.
            resetForecast();
            Qt.callLater(refreshAfterTimeChange);
        }
    }
    Connections {
        target: SessionManager
        function onResumed(): void { Qt.callLater(root.refreshAfterTimeChange); }
    }
    function refreshAfterTimeChange(): void {
        if (!GlobalConfig.services.weatherEnabled) return;
        // Midnight and resume can coincide. Discard replies started before the change.
        locationGeneration++;
        retryTimer.stop();
        hourly.restart();
        reload();
    }

    Timer {
        id: hourly
        interval: 3600000 // 1 hour
        repeat: true
        onTriggered: reload()
    }

    Timer {
        id: retryTimer
        interval: 60000
        onTriggered: root.reload()
    }

    Timer {
        id: citiesSaveTimer

        interval: 1000
        onTriggered: {
            if (!root.citiesLoaded)
                return;

            const data = {};
            root.cachedCities.forEach((cityName, coords) => data[coords] = cityName);
            citiesStorage.setText(JSON.stringify(data));
        }
    }

    ElapsedTimer {
        id: timer
    }

    FileView {
        id: citiesStorage

        printErrors: false
        path: `${Paths.cache}/cities.json`
        onLoaded: {
            try {
                const data = JSON.parse(text());
                for (const [coords, cityName] of Object.entries(data))
                    if (!root.cachedCities.has(coords))
                        root.cachedCities.set(coords, cityName);
            } catch (error) {
                console.warn(lc, `Unable to parse cached cities: ${error}`);
            }

            root.citiesLoaded = true;
        }
        onLoadFailed: err => {
            root.citiesLoaded = true;
            if (err === FileViewError.FileNotFound)
                Qt.callLater(() => setText("{}"));
            else
                console.warn(lc, `Unable to load cached cities: ${err}`);
        }
    }

    LoggingCategory {
        id: lc

        name: "hyprstack.qml.services.weather"
        defaultLogLevel: LoggingCategory.Info
    }
}
