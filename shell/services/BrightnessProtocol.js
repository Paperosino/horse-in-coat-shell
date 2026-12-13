.pragma library

// Some DRM drivers expose the bus only through ddcutil's EDID association.
function detected(text) {
    const rows = [];
    let bus = "", valid = false;
    for (const line of text.slice(0,65536).split(/\r?\n/)) {
        if (/^\S/.test(line)) {
            valid = /^Display\s+\d+\s*$/.test(line);
            bus = "";
        }
        if (!valid) continue;
        const i2c = line.match(/^\s*I2C bus:\s*\/dev\/i2c-(\d+)\s*$/);
        if (i2c) bus = i2c[1];
        const drm = line.match(/^\s*DRM connector:\s*card\d+-([A-Za-z0-9-]+)\s*$/);
        if (drm && bus) rows.push({connector:drm[1],busNum:bus});
    }
    return rows;
}

function level(text, apple) {
    const fields = apple ? text.trim().match(/^(\d+)$/)
        : text.trim().match(/^VCP\s+(?:0x)?10\s+C\s+(\d+)\s+(\d+)$/i);
    if (!fields) return null;
    const maximum = apple ? 100 : Number(fields[2]);
    const current = Number(fields[1]);
    if (maximum < 1 || maximum > 65535 || current > maximum) return null;
    return {maximum, value:current/maximum};
}
