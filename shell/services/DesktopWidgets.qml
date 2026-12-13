pragma Singleton
import Quickshell
import Hyprstack.Config

Singleton {
    property bool editing: false
    readonly property var ids: [":clock", ":resources"]

    function layout(output:string):var {
        return GlobalConfig.background.widgetLayouts[output] ?? {};
    }
    function store(output:string,id:string,value:var):void {
        if (!output || !ids.includes(id)) return;
        const next=Object.assign({},layout(output));
        if (value===null) delete next[id];
        else next[id]=value;
        GlobalConfig.background.widgetLayouts=Object.assign({},GlobalConfig.background.widgetLayouts,{[output]:next});
    }
    function initial(id:string,width:real,scale:real):var {
        return {x:Math.max(0,Math.round(width-280*scale)),y:Math.round((id===":clock"?128:280)*scale)};
    }
}
