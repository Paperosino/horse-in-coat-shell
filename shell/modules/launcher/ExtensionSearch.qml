pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Item {
    id: root
    visible: false
    required property string text
    required property bool searching
    property var rows: []
    readonly property var providers: Plugins.providers
    readonly property var matching: providers.filter(p=>matches(p,text))
    function matches(provider, value): bool {
        const prefix = provider?.prefix;
        return typeof prefix==="string" && !!prefix && (value===prefix || value.startsWith(prefix+" "));
    }
    function schedule(): void {
        rows=[];
        if (searching && text && providers.length) delay.restart();
        else delay.stop();
    }
    onTextChanged:schedule()
    onSearchingChanged:schedule()
    onProvidersChanged:schedule()
    Connections {target:Plugins;function onResultsChanged():void {root.schedule();}}
    Timer {id:delay;interval:65;onTriggered:root.run()}
    function run(): void {
        if (!searching || !text || Plugins.querying) return;
        const found=[];
        for (const p of matching.length ? matching : providers) {
            if (!p || (!matching.length && !p.global)) continue;
            try {
                const prefixed=matching.length>0;
                Plugins.querying=true;
                const values=p.query(prefixed ? text.slice(p.prefix.length).replace(/^\s+/, "") : text,prefixed);
                if (!Array.isArray(values)) continue;
                for (const row of values.slice(0,12)) {
                    if (!row || row.id===undefined || !(row.name || row.title)) continue;
                    found.push({name:String(row.name || row.title).slice(0,200),
                        desc:String(row.desc ?? row.subtitle ?? "").slice(0,300),
                        icon:String(row.icon ?? "extension").slice(0,64),
                        onClicked:list=>{
                            if (!p || !root.providers.includes(p)) return;
                            try {
                                if (p.activate(row.id,row)!==false) list.screenState.launcher=false;
                            } catch (e) { console.warn("Extension activation failed",e); }
                        }});
                    if (found.length===24) break;
                }
            } catch(e) { console.warn("Extension query failed",e); }
            finally { Plugins.querying=false; }
            if (found.length===24) break;
        }
        rows=found;
    }
}
