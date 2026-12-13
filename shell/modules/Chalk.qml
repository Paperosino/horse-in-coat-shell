pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services

Scope {
    id: root
    required property bool blocked
    readonly property int count: segments.count
    // High contrast marker ink is independent of the wallpaper and app theme.
    readonly property var inks: [Colours.palette.m3primary,"#ff5757","#ffdb49","#4ae89a","#42caff","#ffffff"]
    property int colour: 0
    property int stroke: 0
    property int points: 0
    property bool drawing: false
    property point last: Qt.point(0,0)
    ListModel { id: segments }
    onBlockedChanged: if (blocked) clear()
    function clear(): void {
        drawing=false;
        segments.clear();
    }
    function undo(): void {
        drawing=false;
        if (!count) return;
        const id=segments.get(count-1).strokeId;
        let i=count-1;
        while (i>0 && segments.get(i-1).strokeId===id) --i;
        segments.remove(i,count-i);
    }
    function beginSegment(x:real,y:real): void {
        // Bound both retained history and the amount retessellated per move.
        if (count>=128) {
            const oldest=segments.get(0).strokeId;
            let n=1;
            while(n<count && segments.get(n).strokeId===oldest && oldest!==stroke) ++n;
            segments.remove(0,n);
        }
        segments.append({strokeId:stroke,ink:String(inks[colour]),line:"M"+x+" "+y+"l0.1 0"});
        last=Qt.point(x,y);
        points=1;
    }
    function handle(data:string): void {
        if (blocked) return;
        if (data==="clear") { clear(); return; }
        if (data==="undo") { undo(); return; }
        const [kind,a,b]=data.split(",");
        const x=Number(a),y=Number(b);
        if (!Number.isFinite(x) || !Number.isFinite(y)) return;
        if (kind==="start") {
            drawing=true;
            ++stroke;
            beginSegment(x,y);
        } else if (drawing && count>0) {
            if (x!==last.x || y!==last.y) {
                if (points>=64) beginSegment(last.x,last.y);
                segments.setProperty(count-1,"line",segments.get(count-1).line+"L"+x+" "+y);
                last=Qt.point(x,y);
                ++points;
            }
            if (kind==="next" || kind==="prev") {
                colour=(colour+(kind==="next"?1:-1)+inks.length)%inks.length;
                beginSegment(x,y);
            }
            if (kind==="end") drawing=false;
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event:HyprlandEvent): void {
            if (event.name==="hics_chalk") root.handle(event.data);
            else if (event.name==="custom" && event.data.startsWith("hics-chalk:")) root.handle(event.data.slice(11));
        }
    }
    Variants {
        model: root.count ? Quickshell.screens : []
        PanelWindow {
            id: overlay
            required property var modelData
            screen:modelData
            color:"transparent"
            anchors { top:true; bottom:true; left:true; right:true }
            WlrLayershell.exclusionMode:ExclusionMode.Ignore
            WlrLayershell.layer:WlrLayer.Overlay
            WlrLayershell.namespace:"hics-chalk"
            WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
            mask:Region {}
            Item {
                x:-overlay.screen.x
                y:-overlay.screen.y
                width:overlay.width
                height:overlay.height
                Repeater {
                    model:segments
                    Shape {
                        id: chunk
                        required property string line
                        required property string ink
                        anchors.fill:parent
                        preferredRendererType:Shape.CurveRenderer
                        ShapePath {
                            strokeWidth:7
                            strokeColor:"#99000000"
                            fillColor:"transparent"
                            capStyle:ShapePath.RoundCap
                            joinStyle:ShapePath.RoundJoin
                            PathSvg { path:chunk.line }
                        }
                        ShapePath {
                            strokeWidth:4
                            strokeColor:chunk.ink
                            fillColor:"transparent"
                            capStyle:ShapePath.RoundCap
                            joinStyle:ShapePath.RoundJoin
                            PathSvg { path:chunk.line }
                        }
                    }
                }
            }
        }
    }
}
