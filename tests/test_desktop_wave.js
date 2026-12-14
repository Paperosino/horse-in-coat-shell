// Run with node tests/test_desktop_wave.js
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
function load(path) {
    const context = {};
    vm.runInNewContext(fs.readFileSync(__dirname + "/../shell/" + path, "utf8")
        .replace(/^\.pragma library/, ""), context);
    return context;
}
const night = load("modules/Schedule.js");
const overnight = {scheduled:true, startHour:21, endHour:7, temperature:3900};
for (const hour of [0, 6, 21, 23]) assert.equal(night.temperature(overnight,hour),3900);
for (const hour of [7, 12, 20]) assert.equal(night.temperature(overnight,hour),0);
assert.equal(night.temperature({...overnight,dayTemperature:5900},7),5900);
assert.equal(night.temperature({...overnight,paused:true},22),0);
assert.equal(night.temperature({...overnight,startHour:1},0),0);
assert.equal(night.temperature({...overnight,startHour:1},1),3900);
assert.equal(night.temperature({},12),4500);

const q = load("modules/launcher/Query.js");
for (const expr of ["1/0", "6 ÷ 0.0", "(-3 / -0)", "2 / .0 + 3"])
    assert.equal(q.zeroDivisor(q.normalizeMath(expr)),true,expr);
for (const expr of ["1/0.5", "0/10", "3/(0+2)", "1/0x10", "1/0!", "1/0^0"])
    assert.equal(q.zeroDivisor(expr),false,expr);
for (const [source,expected] of [["4+3x43","4+3*43"],["2x3x4","2*3*4"],["6×7","6*7"],
    ["10÷2","10/2"],["10% of 200","10% * 200"],["5 ft in cm","5 ft to cm"],
    ["7 % 3","7 % 3"],["100 usd to eur","100 usd to eur"]]) {
    assert.equal(q.math(source),true,source);
    assert.equal(q.normalizeMath(source),expected);
}
for (const name of ["sine","firefox","3D Viewer","MP3","xterm"]) assert.equal(q.math(name),false);
assert.equal(q.quicklink("https://example.org/?q={query}", "a & b"),"https://example.org/?q=a%20%26%20b");
for (const url of ["file:///tmp","https://{query}.com","https://a/?q={clipboard}","javascript:alert(1)"])
    assert.equal(q.quicklink(url,"abc"),"");
const snippet = q.expandSnippet("{date} {time}{cursor} {clipboard}",new Date(2026,11,13,8,5),"{date}");
assert.equal(snippet.text,"2026-12-13 08:05 {date}");
assert.equal(snippet.cursor,16);

const search = load("utils/scripts/settings-search.js");
for (const typo of ["wallpaer","walplaper","wallpapper","wallpapar"])
    assert.ok(search.find(typo,x=>x).some(x=>x.label==="Display wallpaper"),typo);
assert.ok(!search.find("скринсейвер",x=>x).some(row=>row.label==="Clock"));
assert.equal(search.nearWord("звку","звук"),true);
assert.equal(search.nearWord("abc","abd"),false);
console.log("PASS schedule, calculator, links, snippets and settings search");

const retries = load("modules/lock/RetryPolicy.js");
assert.deepEqual([1,2,3,4,5,6,7].map(retries.fingerprintDelay),[800,800,5000,10000,20000,30000,30000]);
assert.deepEqual([1,2,3,4,5].map(retries.delay),[5000,10000,20000,30000,30000]);

for (const [expr,value] of [["2^3^2","512"],["-2^2","-4"],["2^-3","0.125"],
    ["10% of 200","20"],["100 + 12%","112"],["7 % 3","1"],["sqrt(9)+abs(-5)","8"],
    ["2×(3+4)","14"],["0.1+0.2","0.3"]])
    assert.equal(q.numericFallback(q.normalizeMath(expr)),value,expr);
for (const expr of ["1+","sqrt","2e","1/0","sqrt(-1)","eval('1+1')","constructor(1)",
    "(".repeat(40)+"1"+")".repeat(40),"2^50000","1 2","2+3)"])
    assert.equal(q.numericFallback(expr),"",expr);
for (const incomplete of ["1+", "sqrt", "sqrt(3", "2)(", "2^"])
    assert.equal(q.completeMath(incomplete),false);
for (const complete of ["sqrt(2)", "7 % 3", "3!", "5 ft to cm"])
    assert.equal(q.completeMath(complete),true);

const russian = text => ({"Keyboard layouts":"Раскладки клавиатуры","Plugins":"Расширения","Night light":"Ночной свет",
    "Taskbar":"Панель задач","Battery warnings":"Предупреждения батареи"}[text] || text);
assert.equal(search.find("раскладки клавиатуры",russian)[0].target,"keyboardLayouts");
assert.equal(search.find("профили мониторов",russian)[0].target,"displayProfileName");
assert.equal(search.find("confirmation timeout",russian)[0].target,"displayTimeout");
assert.equal(search.find("ночной свет",russian)[0].score,0);
assert.equal(search.find("ночной свет",russian)[0].target,"nightLight");
assert.ok(search.find("звуки интерфейса",russian).some(row=>row.target==="interfaceSounds"));
assert.ok(search.find("панлеь задач край",russian).some(row=>row.target==="taskbarBehaviour"));
assert.equal(search.find("ldac",russian)[0].target,"bluetoothCodecs");

assert.ok(search.find("виджеты рабочего стола",russian).some(row=>row.target==="desktopWidgets" && row.page===0));

const searchIndex = search.createIndex(russian);
assert.equal(search.find("yjxyjq cdtn", null, searchIndex)[0].target, "nightLight");
assert.equal(search.find("тшпре дшпре", null, searchIndex)[0].target, "nightLight");
assert.equal(search.find("vpn", null, searchIndex).filter(x => x.target === "networkVpnSection").length, 1);
assert.ok(search.find("буфер", text => text).some(row => row.page === 29));
