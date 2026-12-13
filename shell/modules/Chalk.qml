pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.components
import qs.components.controls
import Hyprstack.Config
import Hyprstack.I18n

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
    property bool interactive:false
    function finishDrawing():void {
        drawing=false;
        interactive=false;
    }
    Connections {
        target:ShellState
        function onLauncherTool(key:string):void {
            if (root.blocked) return;
            if (key==="draw") root.interactive=true;
            else if (key==="undo") root.undo();
            else if (key==="clear") root.clear();
        }
    }
    onBlockedChanged: if (blocked) {finishDrawing();clear()}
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
        model: root.count || root.interactive ? Quickshell.screens : []
        PanelWindow {
            id: overlay
            required property var modelData
            screen:modelData
            color:"transparent"
            anchors { top:true; bottom:true; left:true; right:true }
            WlrLayershell.exclusionMode:ExclusionMode.Ignore
            WlrLayershell.layer:WlrLayer.Overlay
            WlrLayershell.namespace:"hics-chalk"
            WlrLayershell.keyboardFocus:root.interactive && screen.name===(Hypr.focusedMonitor?.name??Quickshell.screens[0]?.name)
                ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask:root.interactive ? null : empty
            Region {id:empty}
            MouseArea {
                id:pad
                anchors.fill:parent
                visible:root.interactive
                focus:visible
                cursorShape:Qt.CrossCursor
                acceptedButtons:Qt.LeftButton|Qt.RightButton
                function sample(kind:string,x:real,y:real):void {
                    root.handle(kind+","+(overlay.screen.x+x)+","+(overlay.screen.y+y));
                }
                onPressed:event=>{
                    if(event.button===Qt.RightButton) root.finishDrawing();
                    else sample("start",event.x,event.y);
                }
                onPositionChanged:event=>{if(pressed)sample("move",event.x,event.y)}
                onReleased:event=>sample("end",event.x,event.y)
                onCanceled:root.drawing=false
                onWheel:event=>{
                    if (!event.angleDelta.y) return;
                    if(root.drawing) sample(event.angleDelta.y>0?"prev":"next",event.x,event.y);
                    else root.colour=(root.colour+(event.angleDelta.y>0?-1:1)+root.inks.length)%root.inks.length;
                }
                Keys.onEscapePressed:root.finishDrawing()
                Keys.onPressed:event=>{
                    if (event.key===Qt.Key_Z && event.modifiers&Qt.ControlModifier) {root.undo();event.accepted=true;}
                }
            }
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
            Rectangle {
                visible:root.interactive
                anchors.horizontalCenter:parent.horizontalCenter
                anchors.top:parent.top
                anchors.topMargin:Tokens.spacing.large
                color:Colours.palette.m3surfaceContainer
                radius:Tokens.rounding.large
                width:Math.min(parent.width,tools.implicitWidth+Tokens.padding.medium*2)
                height:tools.implicitHeight+Tokens.padding.small*2
                scale:Math.min(1,(parent.width-Tokens.padding.medium*2)/Math.max(1,tools.implicitWidth))
                Row {
                    id:tools
                    anchors.centerIn:parent
                    spacing:Tokens.spacing.small
                    Repeater {
                        model:root.inks
                        Rectangle {
                            required property int index
                            required property var modelData
                            anchors.verticalCenter:parent.verticalCenter
                            width:28*Tokens.scale;height:width;radius:width/2
                            color:modelData
                            border.color:Colours.palette.m3onSurface
                            border.width:index===root.colour?3:0
                            StateLayer {anchors.fill:parent;radius:parent.radius;onClicked:root.colour=parent.index}
                        }
                    }
                    TextButton {text:Tr.tr("Undo stroke");onClicked:root.undo()}
                    TextButton {text:Tr.tr("Clear drawing");onClicked:root.clear()}
                    TextButton {text:Tr.tr("Done");onClicked:root.finishDrawing()}
                }
            }
        }
    }
}
