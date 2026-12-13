pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Hyprstack.Config
import qs.services

// The corners always follow the crop. Only the span between them flexes.
Item {
    id: root
    required property bool reverseX
    required property bool reverseY
    readonly property bool motion: visible && !GlobalConfig.appearance.reducedMotion
    property real bendX: 0
    property real bendY: 0
    property real vx: 0
    property real vy: 0
    property bool settling: false
    function tug(dx:real,dy:real):void {
        if (!motion) return;
        bendX=Math.max(-30,Math.min(30,bendX-dx*0.55));
        bendY=Math.max(-30,Math.min(30,bendY-dy*0.55));
        settling=true;
    }
    function reset():void {
        settling=false;
        bendX=bendY=vx=vy=0;
    }
    onMotionChanged:if (!motion) reset()
    FrameAnimation {
        running:root.settling && root.motion
        onTriggered:{
            let left=Math.min(frameTime,0.05);
            let x=root.bendX,y=root.bendY,dx=root.vx,dy=root.vy;
            while(left>0) {
                const dt=Math.min(left,0.008);
                dx-=dt*(520*x+26*dx);
                dy-=dt*(520*y+26*dy);
                x+=dx*dt;
                y+=dy*dt;
                left-=dt;
            }
            root.bendX=x;root.bendY=y;
            root.vx=dx;root.vy=dy;
            if (Math.abs(x)+Math.abs(y)<0.12 && Math.abs(dx)+Math.abs(dy)<2) root.reset();
        }
    }
    readonly property string curve: {
        const w=width,h=height;
        const limit=Math.min(w,h)*0.18;
        const bx=Math.max(-limit,Math.min(limit,bendX));
        const by=Math.max(-limit,Math.min(limit,bendY));
        return "M0 0 Q"+w/2+" "+(reverseY?by:0)+" "+w+" 0 Q"+(w+(reverseX?0:bx))+" "+h/2+" "+w+" "+h+
            " Q"+w/2+" "+(h+(reverseY?0:by))+" 0 "+h+" Q"+(reverseX?bx:0)+" "+h/2+" 0 0 Z";
    }
    Shape {
        anchors.fill:parent
        preferredRendererType:Shape.CurveRenderer
        ShapePath {
            fillColor:"transparent"
            strokeColor:"#ba101014"
            strokeWidth:5
            joinStyle:ShapePath.RoundJoin
            PathSvg {path:root.curve}
        }
        ShapePath {
            fillColor:"transparent"
            strokeColor:Colours.palette.m3primary
            strokeWidth:3
            PathSvg {path:root.curve}
        }
        ShapePath {
            fillColor:"transparent"
            strokeColor:Colours.palette.m3onPrimary
            strokeWidth:2
            strokeStyle:ShapePath.DashLine
            dashPattern:[1.5,3]
            PathSvg {path:root.curve}
        }
    }
    Repeater {
        model:4
        Rectangle {
            required property int index
            readonly property bool rightSide:index%2===1
            readonly property bool bottomSide:index>=2
            readonly property bool handle:rightSide!==root.reverseX && bottomSide!==root.reverseY
            width:handle?13:9
            height:width
            radius:width/2
            x:(rightSide?root.width:0)-radius
            y:(bottomSide?root.height:0)-radius
            color:Colours.palette.m3primary
            border.color:Colours.palette.m3onPrimary
            border.width:2
        }
    }
}
