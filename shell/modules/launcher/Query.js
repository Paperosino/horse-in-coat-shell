.pragma library
// Tokenise arguments only. No shell evaluation, expansion or pipelines.
function argv(input) {
    var result=[], word="", quote="", started=false;
    for (var i=0;i<input.length;i++) {
        var c=input[i];
        if (c==="\\" && quote!=="'") {
            if (++i===input.length) return [];
            word+=input[i]; started=true;
        } else if (quote) {
            if (quote===c) quote="";
            else word+=c;
        } else if (c==="'" || c==='"') {
            started=true; quote=c;
        } else if (/\s/.test(c)) {
            if (started) result.push(word);
            word=""; started=false;
        } else { word+=c; started=true; }
    }
    if (quote) return [];
    if (started) result.push(word);
    return result[0] ? result : [];
}
function math(text) {
    return /^=/.test(text) || (/^[\d\s.()+*/%^,-]+$/.test(text) && /\d/.test(text) && /[+*/%^-]/.test(text))
        || /^(sqrt|abs|sin|cos|tan|log|ln|round|exp)\s*\(/i.test(text);
}
