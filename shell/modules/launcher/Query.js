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
// "in" is inches in libqalculate. Only rewrite a separate conversion operator.
function normalizeMath(input) {
    return input.trim().replace(/×/g, "*").replace(/÷/g, "/")
        .replace(/([0-9)])\s*[xх]\s*(?=[0-9(])/gi, "$1*")
        .replace(/\s+of\s+/gi, " * ")
        .replace(/([a-z])\s+in\s+(?=[a-z])/gi, "$1 to ");
}

function math(text) {
    if (text.length > 512) return false;
    const expr = normalizeMath(text);
    return /^=/.test(expr)
        || (/^[\d\s.()+*/%^,-]+$/.test(expr) && /\d/.test(expr) && /[+*/%^-]/.test(expr))
        || /^(sqrt|abs|sin|cos|tan|log|ln|round|exp)\s*\(/i.test(expr)
        || /^[+-]?(?:\d+\.?\d*|\.\d+)\s*[a-z°]+\s+to\s+[a-z°]+$/i.test(expr);
}

function expandSnippet(pattern, date, clipboard) {
    const pad = n => String(n).padStart(2, "0");
    const fields = {
        date: date.getFullYear() + "-" + pad(date.getMonth()+1) + "-" + pad(date.getDate()),
        time: pad(date.getHours()) + ":" + pad(date.getMinutes()),
        clipboard, cursor: ""
    };
    let cursor = -1;
    let offset = 0;
    const text = pattern.replace(/\{(date|time|clipboard|cursor)\}/g, (token, key, index) => {
        if (key === "cursor" && cursor === -1) cursor = index + offset;
        offset += fields[key].length - token.length;
        return fields[key];
    });
    return {text, cursor};
}

function quicklink(pattern, query) {
    // Placeholders belong to the path/query, never to the scheme or host.
    if (!/^https:\/\/[a-z0-9.-]+(?::\d+)?(?:[/?#]|$)/i.test(pattern)
        || /[\s\\]/.test(pattern) || pattern.includes("{clipboard}")) return "";
    return pattern.split("{query}").join(encodeURIComponent(query));
}
