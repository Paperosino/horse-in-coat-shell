// All providers use the same units and WMO condition codes inside the shell.
function number(value) {
    if (value === null || value === undefined || value === "" || !Number.isFinite(Number(value)))
        throw new Error("invalid weather measurement");
    return Number(value);
}

function parseOpenMeteo(json, now) {
    if (!json.current || !json.daily || !json.hourly || !json.daily.time?.length
        || !json.daily.sunrise?.length || !json.daily.sunset?.length)
        throw new Error("incomplete weather response");
    const current = {
        weatherCode: number(json.current.weather_code),
        tempC: number(json.current.temperature_2m),
        feelsLikeC: number(json.current.apparent_temperature),
        humidity: number(json.current.relative_humidity_2m),
        windSpeed: number(json.current.wind_speed_10m),
        isDay: number(json.current.is_day),
        sunrise: json.daily.sunrise[0].replace("T", " "),
        sunset: json.daily.sunset[0].replace("T", " ")
    };
    const forecast = json.daily.time.map((date, i) => ({
        date: date.replace(/-/g, "/"),
        maxTempC: number(json.daily.temperature_2m_max[i]),
        minTempC: number(json.daily.temperature_2m_min[i]),
        weatherCode: number(json.daily.weather_code[i])
    }));
    const hourly = [];
    const localNow = json.current.time ? new Date(json.current.time) : now;
    for (let i = 0; i < json.hourly.time.length; i++) {
        const timestamp = json.hourly.time[i];
        const time = new Date(timestamp.replace("T", " "));
        if (!Number.isFinite(time.getTime()))
            throw new Error("invalid forecast time");
        if (time < localNow)
            continue;
        hourly.push({timestamp, hour: time.getHours(),
            tempC: Math.round(number(json.hourly.temperature_2m[i])),
            precipChance: number(json.hourly.precipitation_probability[i]),
            weatherCode: number(json.hourly.weather_code[i])});
    }
    return {current, forecast, hourly};
}

function wttrCode(value) {
    const codes = {
        113:0, 116:2, 119:3, 122:3, 143:45, 176:61, 179:71, 182:66, 185:56,
        200:95, 227:75, 230:75, 248:45, 260:48, 263:51, 266:51, 281:56, 284:57,
        293:61, 296:61, 299:63, 302:63, 305:65, 308:65, 311:66, 314:67,
        317:66, 320:67, 323:71, 326:71, 329:73, 332:73, 335:75, 338:75, 350:77,
        353:80, 356:81, 359:82, 362:66, 365:67, 368:85, 371:86, 374:77, 377:77,
        386:95, 389:95, 392:95, 395:95
    };
    return codes[value] ?? -1;
}

function astronomyTime(date, value) {
    const match = /^(\d{1,2}):(\d{2})\s*(AM|PM)$/i.exec(value ?? "");
    if (!match)
        return null;
    const hour = Number(match[1]) % 12 + (match[3].toUpperCase() === "PM" ? 12 : 0);
    return date + " " + String(hour).padStart(2, "0") + ":" + match[2];
}

function parseWttr(json, now) {
    if (!json.current_condition?.length || !json.weather?.length)
        throw new Error("incomplete weather response");
    const observation = json.current_condition[0], today = json.weather[0];
    const sunrise = astronomyTime(today.date, today.astronomy?.[0]?.sunrise);
    const sunset = astronomyTime(today.date, today.astronomy?.[0]?.sunset);
    const current = {
        weatherCode: wttrCode(observation.weatherCode),
        tempC: number(observation.temp_C), feelsLikeC: number(observation.FeelsLikeC),
        humidity: number(observation.humidity), windSpeed: number(observation.windspeedKmph),
        isDay: sunrise && sunset && now >= new Date(sunrise) && now < new Date(sunset) ? 1 : 0,
        sunrise, sunset
    };
    const forecast = [], hourly = [];
    for (const day of json.weather) {
        if (!day.hourly?.length || !/^\d{4}-\d{2}-\d{2}$/.test(day.date))
            throw new Error("incomplete daily forecast");
        // A midday sample represents the day without depending on the first midnight interval.
        const noon = day.hourly.reduce((best, sample) =>
            Math.abs(Number(sample.time) - 1200) < Math.abs(Number(best.time) - 1200) ? sample : best);
        forecast.push({date:day.date.replace(/-/g,"/"), maxTempC:number(day.maxtempC),
            minTempC:number(day.mintempC), weatherCode:wttrCode(noon.weatherCode)});
        for (const sample of day.hourly) {
            const hour = Math.floor(number(sample.time) / 100);
            if (hour < 0 || hour > 23)
                throw new Error("invalid forecast hour");
            const timestamp = day.date + "T" + String(hour).padStart(2,"0") + ":00";
            if (new Date(timestamp.replace("T"," ")) < now)
                continue;
            hourly.push({timestamp, hour, tempC:Math.round(number(sample.tempC)),
                precipChance:Math.max(number(sample.chanceofrain),number(sample.chanceofsnow)),
                weatherCode:wttrCode(sample.weatherCode)});
        }
    }
    return {current, forecast, hourly};
}

function parse(provider, json, now) {
    if (provider === "met.no") return parseMet(json, now);
    return provider === "wttr.in" ? parseWttr(json, now) : parseOpenMeteo(json, now);
}

// MET Norway Locationforecast returns UTC instants and variable 1/6 hour steps.
// Group by the desktop clock, including local daylight saving transitions.
function metCode(symbol) {
    if (!symbol) throw new Error("missing weather symbol");
    if (symbol.includes("thunder")) return 95;
    if (symbol.includes("sleet")) return 66;
    if (symbol.includes("snow")) return symbol.includes("heavy") ? 75 : 71;
    if (symbol.includes("rain")) return symbol.includes("heavy") ? 65 : 61;
    return ({clearsky:0, fair:1, partlycloudy:2, cloudy:3, fog:45})[symbol.split("_")[0]] ?? -1;
}

function parseMet(json, now) {
    const rows = json.properties.timeseries;
    const days = new Map(), hourly = [];
    let current = null;
    for (let i = 0; i < rows.length; i++) {
        const time = new Date(rows[i].time);
        if (!Number.isFinite(time.getTime())) throw new Error("invalid MET time");
        const data = rows[i].data;
        const step = data.next_1_hours ?? data.next_6_hours;
        if (!step) continue;
        const symbol = step.summary.symbol_code;
        const weatherCode = metCode(symbol);
        const info = data.instant.details;
        const tempC = number(info.air_temperature);
        const hour = time.getHours();
        const date = [time.getFullYear(), String(time.getMonth()+1).padStart(2,"0"), String(time.getDate()).padStart(2,"0")].join("/");
        if (time.toDateString() === now.toDateString() || time > now) {
            const day = days.get(date) ?? {date, minTempC:tempC, maxTempC:tempC, weatherCode, distance:24};
            day.minTempC = Math.min(day.minTempC, tempC);
            day.maxTempC = Math.max(day.maxTempC, tempC);
            if (Math.abs(hour-12) < day.distance) {
                day.distance = Math.abs(hour-12);
                day.weatherCode = weatherCode;
            }
            days.set(date, day);
        }
        if (i+1 < rows.length && new Date(rows[i+1].time) <= now) continue;
        if (!current) {
            current = {tempC, weatherCode, humidity:Math.round(number(info.relative_humidity)),
                feelsLikeC:info.apparent_air_temperature ?? null, windSpeed:Math.round(number(info.wind_speed)*3.6),
                isDay:symbol.endsWith("_night") ? 0 : 1, sunrise:null, sunset:null};
        }
        hourly.push({timestamp:rows[i].time, hour, tempC:Math.round(tempC), weatherCode,
            precipChance:step.details.probability_of_precipitation ?? null});
    }
    if (!current || !days.size) throw new Error("empty MET forecast");
    return {current, hourly, forecast:Array.from(days.values()).slice(0,7)};
}

function coordinates(value) {
    const parts = value.trim().split(/\s*,\s*/);
    if (parts.length !== 2 || !parts.every(s => /^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(s))) return null;
    const [lat, lon] = parts.map(Number);
    return Math.abs(lat)<=90 && Math.abs(lon)<=180 ? [lat,lon] : null;
}

function pair(primary, backup) {
    const choices = ["open-meteo", "wttr.in", "met.no"];
    if (!choices.includes(primary)) primary = choices[0];
    if (backup !== "off" && (!choices.includes(backup) || primary === backup))
        backup = choices.find(id => id !== primary);
    return [primary, backup];
}

// Each refresh has its own winner. A losing response cannot displace the primary.
function race(primary, backup, request, publish, finish) {
    let pending = backup === "off" ? 1 : 2;
    let winner = "";
    for (const id of [primary, backup]) {
        if (id === "off") continue;
        request(id, data => {
            if (data && winner !== primary) {
                winner = id;
                publish(id, data);
            }
            if (--pending === 0) finish(winner);
        });
    }
}
