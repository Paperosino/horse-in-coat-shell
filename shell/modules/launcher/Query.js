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

// Only diagnose explicit zero divisors. More complex expressions belong to libqalculate.
function zeroDivisor(expr) {
    return /^[\d\s.+*/()-]+$/.test(expr)
        && /\/\s*[+-]?\s*(?:0+(?:\.0*)?|\.0+)(?=\s*(?:$|[+*/)-]))/.test(expr);
}

function completeMath(expr) {
    if (!expr || /[+*/^,(-]$/.test(expr) || /^(sqrt|abs|sin|cos|tan|log|ln|round|exp)$/i.test(expr))
        return false;
    let depth = 0;
    for (const ch of expr) {
        if (ch === "(") ++depth;
        if (ch === ")" && --depth < 0) return false;
    }
    return depth === 0;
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

// Small numeric grammar for failed calculator requests. No script execution,
// identifiers outside the allowlist, unbounded recursion or arbitrary precision.
function numericFallback(input) {
    if (!input || input.length > 512) return "";
    const tokens = input.match(/(?:\d+\.?\d*|\.\d+)|[a-z]+|\*\*|\S/gi) || [];
    const functions = {sqrt:Math.sqrt, abs:Math.abs, ln:Math.log, log:Math.log10,
        round:Math.round, exp:Math.exp};
    let i = 0;
    function parse(min, depth) {
        if (depth > 32) throw Error();
        const token = tokens[i++];
        let value;
        if (token === "-" || token === "+") {
            value = (token === "-" ? -1 : 1) * parse(3, depth + 1);
        } else if (token === "(" || Object.prototype.hasOwnProperty.call(functions, token)) {
            if (token !== "(" && tokens[i++] !== "(") throw Error();
            value = parse(0, depth + 1);
            if (tokens[i++] !== ")") throw Error();
            if (token !== "(") value = functions[token](value);
        } else if (/^[\d.]/.test(token)) value = Number(token);
        else throw Error();
        while (i < tokens.length) {
            const op = tokens[i];
            const power = op === "^" || op === "**";
            const rank = power ? 3 : ["*", "/", "%"].includes(op) ? 2
                : op === "+" || op === "-" ? 1 : 0;
            if (!rank || rank < min) break;
            if (op === "%" && !/^[\d.(]/.test(tokens[i+1] || "")) {
                if (min > 0 && min <= 2) break;
                ++i;
                value /= 100;
                continue;
            }
            ++i;
            let rhs = parse(power ? rank : rank + 1, depth + 1);
            if (rank === 1 && tokens[i] === "%" && !/^[\d.(]/.test(tokens[i+1] || "")) {
                ++i;
                rhs = value * rhs / 100;
            }
            value = power ? Math.pow(value, rhs) : op === "+" ? value + rhs
                : op === "-" ? value - rhs : op === "*" ? value * rhs
                : op === "/" ? value / rhs : value % rhs;
            if (!Number.isFinite(value)) throw Error();
        }
        if (!Number.isFinite(value) || Math.abs(value) > Number.MAX_SAFE_INTEGER) throw Error();
        return value;
    }
    try {
        const result = parse(0, 0);
        return i === tokens.length ? String(Number(result.toPrecision(15))) : "";
    } catch (_) { return ""; }
}
