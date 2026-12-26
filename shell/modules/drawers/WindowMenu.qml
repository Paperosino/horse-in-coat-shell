pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

Item {
    id: root
    objectName:"windowMenu"
    required property ShellScreen screen
    property var request: null
    readonly property var monitor: Hypr.monitorFor(screen)
    readonly property var activeWorkspace: monitor?.activeWorkspace
    readonly property string specialWorkspace: monitor?.lastIpcObject?.specialWorkspace?.name ?? ""
    onSpecialWorkspaceChanged: request = null
    onActiveWorkspaceChanged: request = null
    readonly property var window: request && Hypr.stacking
        ? Hypr.toplevels.values.find(w => w.lastIpcObject?.mapped && w.lastIpcObject.monitor === monitor?.id && w.lastIpcObject.address === request.address && w.lastIpcObject.stableId === request.stableId) ?? null
        : null
    visible: !!window
    focus: visible
    onWindowChanged: if (!window) request = null
    Connections {
        target: root.window
        function onWorkspaceChanged(): void { root.request = null; }
    }
    Keys.onEscapePressed: request = null
    function act(operation: string): void {
        const target = window;
        request = null;
        if (!target) return;
        if (operation === "overview") Overview.toggle();
        else Hypr.windowAction(operation,target);
    }
    Connections {
        target: Hypr
        function onTitlebarMenuRequested(data): void {
            if (!data?.address || !data.stableId || data.monitor !== root.monitor?.name || !Hypr.stacking) { root.request=null; return; }
            root.request=data;
            // A late event can arrive when the client has already disappeared.
            // null -> null does not emit windowChanged.
            if (!root.window) { root.request = null; return; }
            ShellState.closeDrawers();
            viewport.cancelFlick();
            viewport.contentY = 0;
            firstAction.focusAction();
        }
    }
    MouseArea { anchors.fill:parent; acceptedButtons:Qt.AllButtons; onClicked:root.request=null }
    StyledRect {
        id: menu
        objectName: "titlebarContextMenu"
        x: Math.max(0,Math.min(root.width-width,(root.request?.x??0)-(root.monitor?.lastIpcObject?.x??0)))
        y: Math.max(0,Math.min(root.height-height,(root.request?.y??0)-(root.monitor?.lastIpcObject?.y??0)))
        width: Math.min(root.width,340*Tokens.scale)
        height: Math.min(root.height,rows.implicitHeight+Tokens.padding.small*2)
        radius:Tokens.rounding.large
        color:Colours.palette.m3surfaceContainer

        MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons;onWheel:event=>event.accepted=true}
        Flickable {
            id: viewport
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            anchors.fill:parent;anchors.margins:Tokens.padding.small
            contentHeight:rows.implicitHeight;clip:true
            Column {
                id:rows;width:parent.width;spacing:2*Tokens.scale
                StyledText {
                    width: parent.width
                    leftPadding: Tokens.padding.medium
                    rightPadding: Tokens.padding.medium
                    topPadding: Tokens.padding.small
                    bottomPadding: Tokens.padding.small
                    textFormat: Text.PlainText
                    text: Presentation.privateOn(root.screen) ? Tr.tr("Presentation mode") : root.window?.title ?? ""
                    elide: Text.ElideRight
                    font: Tokens.font.title.small
                    color: Colours.palette.m3primary
                }
                Action {id:firstAction;text:Hypr.windowState(root.window).keep_above?Tr.tr("Allow other windows above"):Tr.tr("Keep above other windows");icon:"keep";trailingIcon:Hypr.windowState(root.window).keep_above?"check":"";operation:"keep-above"}
                Action {text:Tr.tr("Minimize");icon:"minimize";operation:"minimize"}
                Action {
                    readonly property bool maximized: Hypr.isMaximized(root.window)
                    text: maximized ? Tr.tr("Restore") : Tr.tr("Maximize")
                    icon: maximized ? "filter_none" : "crop_square"
                    operation: "maximize"
                }
                Action {text:Tr.tr("Fullscreen");icon:"fullscreen";operation:"fullscreen"}
                Action {text:Tr.tr("Decrease window size");icon:"zoom_out";operation:"size-down"}
                Action {text:Tr.tr("Restore window size");icon:"restart_alt";operation:"size-reset"}
                Action {text:Tr.tr("Increase window size");icon:"zoom_in";operation:"size-up"}
                Action {text:Tr.tr("Center window");icon:"center_focus_strong";operation:"center"}
                Action {text:Tr.tr("Show all windows");icon:"overview";operation:"overview"}
                Action {text:Tr.tr("Close");icon:"close";operation:"close"}
            }
        }
    }
    component Action: RowButton {
        required property string operation
        menuView: viewport
        label.color: operation === "close" ? Colours.palette.m3error : Colours.palette.m3onSurface
        iconLabel.color: operation === "close" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        objectName:"windowAction_"+operation
        width:parent.width
        onClicked:root.act(operation)
    }
}
