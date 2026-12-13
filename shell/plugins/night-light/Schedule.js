.pragma library

// Equal boundaries mean the night profile is active all day.
function temperature(settings, hour) {
    if (settings.paused) return 0;
    const start = settings.startHour ?? 21;
    const end = settings.endHour ?? 7;
    const night = !settings.scheduled || (start < end
        ? hour >= start && hour < end : hour >= start || hour < end);
    const value = night ? settings.temperature ?? 4500 : settings.dayTemperature ?? 6500;
    return Number.isInteger(value) && value >= 1000 && value < 6500 ? value : 0;
}
