.pragma library

function delay(failures) {
    return Math.min(30000, 5000 * Math.pow(2, Math.min(3, Math.max(0, failures - 1))));
}

function fingerprintDelay(failures) {
    return failures < 3 ? 800 : delay(failures - 2);
}
