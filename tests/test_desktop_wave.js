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
for (const term of ["PiP","картинка в картинке"])
    assert.ok(search.find(term,x=>x).some(row=>row.page===2 && row.target==="pipRemember"),term);
assert.ok(search.find("snap assist",x=>x).some(row=>row.target==="stackSnapAssist"));
assert.ok(search.find("перенос окна",x=>x).some(row=>row.target==="followWorkspaceMove"));
assert.ok(search.find("альт таб",x=>x).some(row=>row.target==="switcherCurrentWorkspace"));
assert.ok(search.find("автоисправления",x=>x).some(row=>row.target==="automaticRepairs"));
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

const weather = load("services/WeatherData.js");
const countries = load("modules/nexus/pages/WeatherCountries.js");
assert.equal(countries.matches("Россия", true)[0].code, "RU");
assert.equal(countries.matches("JP", false)[0].name, "Japan");
assert.equal(countries.selected("RU","",true).name,"Россия");
assert.equal(countries.selected("","Tokyo, Japan",false).code,"JP");
assert.equal(countries.selected("","55.75, 37.61",true).code,"");
assert.deepEqual([...weather.coordinates("-33.87, 151.21")], [-33.87,151.21]);
for (const invalid of ["91,0","0,-181","0,","40,40,40","NaN,0"])
    assert.equal(weather.coordinates(invalid),null);
assert.deepEqual([...weather.pair("wttr.in","wttr.in")],["wttr.in","open-meteo"]);
assert.deepEqual([...weather.pair("bad","bad")],["open-meteo","wttr.in"]);
function forecastOrder(backup, replies, expected) {
    const requests = {}, displayed = [];
    let finished;
    weather.race("open-meteo",backup,(id,callback)=>requests[id]=callback,
        id=>displayed.push(id),winner=>finished=winner);
    assert.equal(Object.keys(requests).length,replies.length);
    for (const [id,data] of replies) {
        assert.equal(finished,undefined);
        requests[id](data);
    }
    assert.deepEqual(displayed,expected);
    assert.equal(finished,expected.at(-1) ?? "");
}
forecastOrder("met.no",[["met.no",{}],["open-meteo",{}]],["met.no","open-meteo"]);
forecastOrder("met.no",[["open-meteo",{}],["met.no",{}]],["open-meteo"]);
forecastOrder("met.no",[["open-meteo",null],["met.no",{}]],["met.no"]);
forecastOrder("met.no",[["met.no",{}],["open-meteo",null]],["met.no"]);
forecastOrder("met.no",[["met.no",null],["open-meteo",null]],[]);
forecastOrder("off",[["open-meteo",{}]],["open-meteo"]);
const sample = {time:"2026-01-01T10:00:00Z",data:{
    instant:{details:{air_temperature:-3, wind_speed:5, relative_humidity:79}},
    next_1_hours:{summary:{symbol_code:"snow"}, details:{}}}};
const met = weather.parse("met.no",{properties:{timeseries:[sample]}},new Date(sample.time));
assert.equal(met.current.windSpeed,18);
assert.equal(met.current.weatherCode,71);
assert.equal(met.hourly[0].precipChance,null);
assert.throws(()=>weather.parse("met.no",{properties:{timeseries:[]}},new Date()));
console.log("PASS weather providers, country search, coordinates and fallback ordering");

{
    const wheel = load("utils/scripts/wheel.js");
    const state = {};
    assert.equal(wheel.step(state, 90, "a", 0), 0);
    assert.equal(wheel.step(state, 40, "a", 10), 1);
    assert.equal(wheel.step(state, 110, "a", 20), 1);
    assert.equal(wheel.step(state, 90, "a", 30), 0);
    assert.equal(wheel.step(state, 60, "b", 40), 0);
    assert.equal(wheel.step(state, 60, "b", 500), 0);
    assert.equal(wheel.step(state, -60, "b", 510), 0);
    assert.equal(wheel.step(state, -60, "b", 520), -1);
    const group = {key:"a", windows:["a","b","c"]};
    const pick = (x,y,active) => wheel.taskWindow(state, {x,y}, group, active);
    assert.equal(pick(0,0,"a"), null);
    assert.equal(pick(0,-120,"other"), "c");
    assert.equal(pick(120,0,"other"), "a");
    assert.equal(pick(0,120,"c"), "a");
    assert.equal(pick(0,-120,"a"), "c");
    group.windows = ["a"];
    assert.equal(pick(0,120,"a"), null);
    const clients = [-1, 2, 0].map(focusHistoryID => ({lastIpcObject:{focusHistoryID}}));
    const [a,b,c] = clients;
    assert.equal(wheel.groupTarget([], null, true), null);
    assert.equal(wheel.groupTarget(clients, null, true), c);
    assert.equal(wheel.groupTarget(clients, b, false), b);
    assert.equal(wheel.groupTarget(clients, b, true), c);
    assert.equal(wheel.groupTarget(clients, c, true), a);
    assert.equal(wheel.groupTarget(clients, a, true), b);
    assert.equal(wheel.groupTarget([a,{}], null, true), a);
    assert.equal(wheel.closeAction([], null), null);
    const pressed = wheel.closeAction(clients, b);
    clients.splice(1,1);
    assert.equal(pressed.window, b);
    const client = {lastIpcObject:{stableId:"a"}};
    const request = wheel.captureAction("activate",client);
    assert.ok(wheel.matchesAction(request));
    client.lastIpcObject = {stableId:"b"};
    assert.ok(!wheel.matchesAction(request));
    assert.ok(!wheel.matchesAction(null));
    const app = {id: "test"};
    assert.equal(wheel.middleAction("none", clients, a, app, false), null);
    assert.equal(wheel.middleAction("launch", clients, a, null, false), null);
    assert.equal(wheel.middleAction("launch", clients, a, app, true).entry, app);
    assert.equal(wheel.middleAction("close", clients, a, app, false).window, a);
    assert.equal(wheel.middleAction("close", [], null, app, false).operation, "launch");
    assert.equal(wheel.closeAction(clients, b).window, c);
    assert.equal(wheel.middleAction("close", clients, null, app, false).window, c);
    assert.equal(wheel.closeAction([a,{}], null).window, a);
    console.log("PASS: stable group rotation and middle-click identity");
    console.log("PASS: fractional wheel input and task group cycling");
}

{
    const layout = load("services/OverviewLayout.js");
    const oldOrder = [8, 41, 2, 1, 3];
    assert.equal(layout.survivingDesktop(oldOrder,[8,41,1,3],2,1),41);
    assert.equal(layout.survivingDesktop(oldOrder,[8,1,3],2,8),1);
    assert.equal(layout.survivingDesktop(oldOrder,[41,3],8,3),41);
    assert.equal(layout.survivingDesktop(oldOrder,[9,10],2,10),10);
    assert.equal(layout.survivingDesktop(oldOrder,[1,2],2,1),2);
    const s = {workspaces:[3,2,1,4],dynamicDesktops:true,windows:[
        {workspace:1,address:"a"},{workspace:1,address:"b",minimized:true},
        {workspace:3,address:"c"},{workspace:4,address:"d"}]};
    assert.equal(layout.cycle(s,"c",3,false),"a");
    assert.equal(layout.cycle(s,"a",1,true),"c");
    assert.equal(layout.cycle(s,"",2,true),"c");
    assert.equal(layout.cycle(s,"",2,false),"a");
    assert.equal(layout.cycle(s,"c",3,true),"d");
    assert.equal(layout.cycle(s,"a",1,false),"b");
    for (const mode of ["stacking","scrolling","tiling"]) {
        s.mode = mode;
        assert.equal(layout.navigate(s,"a",1,"END",[]).address,"b");
        assert.equal(layout.navigate(s,"b",1,"HOME",[]).address,"a");
        assert.equal(layout.navigate(s,"a",1,"bogus",[]).address,"a");
        assert.equal(layout.navigate(s,"c",3,"J",[]).workspace,2);
    }
    console.log("PASS: overview follows reordered desktops and skips empty groups on Tab");
}

{
    const layout = load("services/OverviewLayout.js");
    const previous = [{workspace:1,address:"0x1",identity:"a"}];
    const state = {windows:previous, workspaces:[1,2], input:{workspace:1,address:"0x1"}};
    assert.equal(layout.acceptsClick(state,previous),true);
    state.windows = [{...previous[0],identity:"b"}];
    assert.equal(layout.acceptsClick(state,previous),false);
    state.input.identity = "a";
    assert.equal(layout.acceptsClick(state,state.windows),false);
    state.input = {workspace:2,address:""};
    assert.equal(layout.acceptsClick(state,previous),true);
    state.workspaces = [1];
    assert.equal(layout.acceptsClick(state,previous),false);
    console.log("PASS: stale clicks cannot activate a replacement window or removed desktop");
}

{
    const layout = load("services/OverviewLayout.js");
    const s = {mode:"stacking",workspaces:[1,2],windows:["a","b","c"].map(address=>({workspace:1,address}))};
    // A centred last card must not pull horizontal selection off the first row.
    const frames = [["a",0,0,0],["b",600,0,0],["c",300,80,1]].map(
        ([address,x,y,gridRow])=>({address,x,y,gridRow,width:100,height:50}));
    for (const [from,key,to] of [["a","L","b"],["b","H","a"],["a","DOWN","c"],
                               ["c","DOWN","c"],["c","L","c"],["b","UP","b"]]) {
        const next=layout.navigate(s,from,1,key,frames);
        assert.equal(next.workspace,1);
        assert.equal(next.address,to);
    }
    assert.equal(layout.navigate(s,"c",1,"J",frames).workspace,2);
    console.log("PASS: overview grid edges and centred partial rows");
}

{
    const layout = load("services/OverviewLayout.js");
    const frames = [["a",0,0,500,700],["b",510,0,200,345],["c",510,355,200,345],
                    ["other",501,0,8,700]].map(([address,x,y,width,height])=>({address,x,y,width,height}));
    const s = {mode:"tiling",dynamicDesktops:true,workspaces:[1,2],
               windows:frames.map(f=>({workspace:f.address==="other"?2:1,address:f.address}))};
    for (const [from,key,to] of [["a","L","b"],["a","UP","a"],["a","DOWN","a"],
                                ["b","DOWN","c"],["c","UP","b"],["c","H","a"],["b","L","b"]]) {
        assert.equal(layout.navigate(s,from,1,key,frames).address,to);
    }
    assert.equal(layout.navigate(s,"b",1,"J",frames).address,"other");
    s.mode="scrolling";
    assert.equal(layout.navigate(s,"b",1,"DOWN",frames).workspace,2);
    assert.equal(layout.navigate(s,"other",2,"UP",frames).workspace,1);
    console.log("PASS: split-edge navigation and separate desktop keys in tiling overview");
}

{
    const layout = load("services/OverviewLayout.js");
    for (const mode of ["tiling", "scrolling"]) {
        const s = {mode, dynamicDesktops:true, workspaces:[7,3,8], windows:[
            {workspace:7,address:"origin",column:3},
            {workspace:3,address:"far"},
            {workspace:3,address:"first",column:4},
            {workspace:3,address:"tie",column:2}]};
        assert.equal(layout.navigate(s,"origin",7,"J",[]).address,"first");
        s.windows.push({workspace:3,address:"exact",column:3});
        assert.equal(layout.navigate(s,"origin",7,"J",[]).address,"exact");
        assert.equal(layout.navigate(s,"exact",3,"K",[]).address,"origin");
        assert.equal(layout.navigate(s,"exact",3,"J",[]).address,"");
        assert.equal(layout.navigate(s,"",8,"K",[]).address,"far");
    }
    console.log("PASS: nearest overview column, stable ties and empty desktops");
}

{
    const layout = load("services/OverviewLayout.js");
    const windows = [{address:"a",identity:"first",workspace:4,minimized:true,title:"Private document",appId:"editor"}];
    const frames = [{address:"a",x:1,gridRow:2}];
    const grid = {frames,worldFrames:frames};
    const previews = {a:{width:40}};
    const cached = layout.sceneWindows(null, windows, grid, previews);
    assert.equal(layout.sceneWindows(cached,windows,grid,previews),cached);
    assert.equal(cached.items[0].world,cached.items[0].frame);
    const payload = JSON.parse(JSON.stringify(cached.items))[0];
    assert.deepStrictEqual(payload, {address:"a",identity:"first",workspace:4,minimized:true,
        preview:{width:40},frame:{x:1},world:{x:1}});
    assert.equal(windows[0].title,"Private document");
    assert.equal(frames[0].gridRow,2);
    const moved = {frames:[{address:"a",x:55}],worldFrames:frames};
    const projected = layout.sceneWindows(cached,windows,moved,previews);
    assert.equal(projected.items[0].frame.x,55);
    assert.equal(projected.items[0].world.x,1);
    assert.equal(layout.sceneWindows(cached,windows,grid,{}).items[0].preview,undefined);
    const replaced = [{address:"a",identity:"new"}];
    assert.equal(layout.sceneWindows(cached,replaced,grid,previews).items[0].identity,"new");
    console.log("PASS: overview window reuse and invalidation on projection, strip or client replacement");
}
