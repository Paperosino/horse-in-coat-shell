pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root
    objectName: "tourActions"
    spacing: Tokens.spacing.small
    readonly property var scenes: [
        {id:"launcher", title:Tr.tr("Launcher"), action:"Open launcher", icon:"apps"},
        {id:"clipboard", title:Tr.tr("Clipboard history"), action:"Open clipboard history", icon:"content_paste"},
        {id:"settings", title:Tr.tr("Settings"), gesture:Tr.tr("Open settings"), icon:"settings"},
        {id:"overview", title:Tr.tr("Window overview"), action:"Open overview", icon:"view_quilt"},
        {id:"desktop", title:Tr.tr("Desktop menu"), gesture:Tr.tr("Right-click"), icon:"mouse"}
    ]
    property int selected: 0
    readonly property var scene: scenes[selected]
    readonly property string shortcut: {
        if (scene.gesture) return scene.gesture;
        const match = Keybinds.bindings.find(b=>!b.submap && b.action===scene.action);
        return match?.shortcuts[0] ?? Tr.tr("No shortcut assigned");
    }
    readonly property bool motion: visible && !PerformancePolicy.locked &&
        !GlobalConfig.appearance.reducedMotion && (Onboarding.data.settings.showDemos ?? true)
    property real progress: 1
    readonly property real reveal: Math.max(0,Math.min(1,(progress-0.18)*4))
    readonly property string query: scene.id==="launcher"
        ? Tr.tr("Calculator").slice(0,Math.max(0,Math.min(4,Math.floor((progress-0.43)*9)))) : ""
    readonly property var rows: {
        switch (scene.id) {
        case "launcher":
            return [[Tr.tr("Files"),"folder"],[Tr.tr("Calculator"),"calculate"],[Tr.tr("Clock"),"schedule"]]
                .filter(row=>row[0].toLocaleLowerCase().startsWith(query.toLocaleLowerCase()));
        case "clipboard":
            return [["hics","push_pin"],["example.org","link"],["2026-01-01","content_copy"]];
        case "settings":
            return [[Tr.tr("System"),"computer"],[Tr.tr("Personalisation"),"palette"],[Tr.tr("Applications"),"apps"]];
        case "desktop":
            return [[Tr.tr("Desktop settings"),"wallpaper"],[Tr.tr("Display settings"),"monitor"],[Tr.tr("Panel settings"),"view_week"]];
        default: return [];
        }
    }
    function play(index: int): void {
        playback.stop();
        selected=index;
        if (motion) playback.restart();
        else progress=1;
    }
    onMotionChanged: if (!motion) { playback.stop(); progress=1; }
    Component.onCompleted: play(0)
    NumberAnimation {
        id: playback
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.scene.id==="launcher" ? 2450 : 1250
    }
    StyledText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: Tr.tr("Choose an example to replay it. The preview uses sample data and does not open apps.")
        color: Colours.palette.m3onSurfaceVariant
    }
    Flow {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small
        Repeater {
            model: root.scenes
            TextButton {
                required property var modelData
                required property int index
                objectName: "demo-"+modelData.id
                text: modelData.title
                width: Math.min(implicitWidth,root.width)
                type: root.selected===index ? TextButton.Filled : TextButton.Tonal
                onClicked: root.play(index)
            }
        }
    }
    StyledRect {
        id: stage
        Layout.fillWidth: true
        Layout.maximumWidth: 580*Tokens.scale
        Layout.alignment: Qt.AlignHCenter
        implicitHeight: 272*Tokens.scale
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerHighest
        // This is an illustration. Never dispatch the demonstrated chord or use clipboard contents.
        Row {
            id: chord
            anchors.top:parent.top
            anchors.topMargin:Tokens.spacing.medium
            anchors.horizontalCenter:parent.horizontalCenter
            spacing:Tokens.spacing.small
            scale:Math.min(1,(parent.width-16)/Math.max(1,implicitWidth))
            transformOrigin: Item.Top
            Repeater {
                model:root.shortcut.split(" + ")
                StyledRect {
                    required property int index
                    required property string modelData
                    readonly property bool down:root.progress>=index*0.06 && root.progress<0.29
                    implicitWidth:keyLabel.implicitWidth+24*Tokens.scale
                    implicitHeight:36*Tokens.scale
                    color:down ? Colours.palette.m3primary : Colours.palette.m3surface
                    radius:down ? Tokens.rounding.small : Tokens.rounding.large
                    scale:down ? 0.9 : 1
                    Behavior on scale { enabled:root.motion; NumberAnimation {duration:90} }
                    StyledText {
                        id:keyLabel
                        anchors.centerIn:parent
                        text:parent.modelData
                        textFormat:Text.PlainText
                        color:parent.down ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        font:Tokens.font.label.large
                    }
                }
            }
        }
        MaterialIcon {
            visible:root.scene.gesture!==undefined && root.motion && root.progress<0.4
            text:root.scene.icon
            color:Colours.palette.m3primary
            anchors.centerIn:parent
            fontStyle:Tokens.font.icon.large
            scale:1-0.25*Math.sin(Math.min(root.progress/0.25,1)*Math.PI)
            opacity:1-root.reveal
        }
        Item {
            id: result
            anchors.top:chord.bottom
            anchors.topMargin:Tokens.spacing.medium
            anchors.bottom:parent.bottom
            anchors.bottomMargin:Tokens.spacing.medium
            anchors.horizontalCenter:parent.horizontalCenter
            width:Math.min(parent.width-24*Tokens.scale,420*Tokens.scale)
            opacity:root.reveal
            scale:0.86+0.14*root.reveal
            Rectangle {
                anchors.centerIn:parent
                visible:root.scene.id==="desktop"
                width:Math.min(parent.width,parent.height)*0.98
                height:width
                radius:width/2
                color:Colours.palette.m3secondaryContainer
                border.color:Colours.palette.m3primary
                border.width:2*Tokens.scale
            }
            StyledRect {
                visible:root.scene.id!=="overview"
                anchors.centerIn:parent
                width:root.scene.id==="desktop" ? Math.min(parent.width,310*Tokens.scale) : parent.width
                height:Math.min(parent.height,content.implicitHeight+20*Tokens.scale)
                radius:Tokens.rounding.large
                color:Colours.palette.m3surface
                ColumnLayout {
                    id:content
                    anchors.fill:parent
                    anchors.margins:10*Tokens.scale
                    spacing:Tokens.spacing.extraSmall
                    RowLayout {
                        Layout.fillWidth:true
                        MaterialIcon {text:root.scene.icon;color:Colours.palette.m3primary}
                        StyledText {
                            Layout.fillWidth:true
                            text:root.query || root.scene.title
                            font:Tokens.font.title.medium
                            elide:Text.ElideRight
                        }
                    }
                    Repeater {
                        model:root.rows
                        StyledRect {
                            id: demoRow; required property var modelData
                            required property int index
                            Layout.fillWidth:true
                            Layout.preferredHeight:38*Tokens.scale
                            radius:Tokens.rounding.medium
                            color:index===0 ? Colours.palette.m3secondaryContainer : "transparent"
                            RowLayout {
                                anchors.fill:parent
                                anchors.leftMargin:Tokens.padding.medium
                                anchors.rightMargin:Tokens.padding.medium
                                MaterialIcon {text:demoRow.modelData[1];color:Colours.palette.m3onSurface}
                                StyledText {
                                    Layout.fillWidth:true
                                    text:demoRow.modelData[0]
                                    fontSizeMode:Text.HorizontalFit
                                    minimumPixelSize:Math.max(11,Math.round(12*Tokens.scale))
                                    elide:Text.ElideRight
                                    font:Tokens.font.body.medium
                                }
                            }
                        }
                    }
                }
            }
            Item {
                visible:root.scene.id==="overview"
                anchors.fill:parent
                Row {
                    anchors.top:parent.top
                    anchors.horizontalCenter:parent.horizontalCenter
                    spacing:Tokens.spacing.small
                    Repeater {
                        model:3
                        StyledRect {
                            required property int index
                            width:result.width*0.19
                            height:width*0.53
                            color:index===0 ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
                            radius:Tokens.rounding.small
                        }
                    }
                }
                Repeater {
                    model:["folder","calculate","settings"]
                    StyledRect {
                        required property string modelData
                        required property int index
                        width:result.width*0.31
                        height:result.height*0.56
                        readonly property real spread: Math.min(1,Math.max(0,(root.progress-0.3)*1.65))
                        x:(result.width-width)/2+(index-1)*result.width*0.34*spread
                        y:result.height*(0.32+0.05*index*(1-spread))
                        radius:Tokens.rounding.medium
                        color:index===1 ? Colours.palette.m3secondaryContainer : Colours.palette.m3surface
                        MaterialIcon {anchors.centerIn:parent;text:parent.modelData;color:Colours.palette.m3primary}
                    }
                }
            }
        }
    }
}
