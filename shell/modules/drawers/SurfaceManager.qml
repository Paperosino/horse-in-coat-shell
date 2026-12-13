pragma ComponentBehavior: Bound
import QtQuick

// One instance per ContentWindow. The launcher mirrors the dock list and
// the sidebar embeds utilities. Passive notifications and OSD never claim focus.
Item {
    id: root
    required property var drawers
    required property var dock
    required property var popup
    required property var contextMenu
    required property var titleMenu
    readonly property var names: ["launcher","dashboard","sidebar","session","clipboard","utilities"]
    readonly property var catalogue: names.concat(["dock","popup","context","title"])
    property string owner: ""
    property point dashboardAnchor: Qt.point(-1,-1)
    function fromTrigger(id, trigger) {
        if (!names.includes(id)) return false;
        if (id==="dashboard" && !drawers.dashboard)
            dashboardAnchor=trigger.mapToItem(null,trigger.width/2,trigger.height/2);
        return toggle(id);
    }
    property bool changing: false
    readonly property bool popupActive: popup.hasCurrent || popup.isDetached

    function dismiss(id) {
        if (id==="dock" && dock.menuOpen) dock.closeMenu();
        else if (id==="popup" && (popup.hasCurrent || popup.isDetached)) popup.close();
        else if (id==="title") titleMenu.request=null;
        else if (id==="context") contextMenu.visible=false;
        else if (names.includes(id)) {
            drawers[id]=false;
            if (id==="launcher" && dock.listOpen) dock.listOpen=false;
        }
    }
    function closeAll() {
        changing=true;
        for (const id of catalogue) dismiss(id);
        owner="";
        changing=false;
    }
    function changed(id, open) {
        if (changing || !catalogue.includes(id)) return;
        if (!open) {
            if (owner===id) owner="";
            return;
        }
        if (id==="utilities" && drawers.sidebar) return;
        if (id==="popup" && !popup.isDetached && popup.currentName!=="wirelesspassword"
            && owner && owner!=="popup") {
            popup.close();
            return;
        }
        changing=true;
        for (const other of catalogue) {
            if (other===id || (id==="sidebar" && other==="utilities")) continue;
            dismiss(other);
        }
        // A launcher teardown may synchronously release a dashboard hover.
        if (names.includes(id) && !drawers[id]) drawers[id]=true;
        owner=id;
        changing=false;
    }
    function toggle(id) {
        if (!names.includes(id)) return false;
        drawers[id]=!drawers[id];
        return true;
    }
    Connections {
        target: root.popup
        function onHasCurrentChanged() { root.changed("popup",root.popup.hasCurrent || root.popup.isDetached); }
        function onIsDetachedChanged() { root.changed("popup",root.popup.hasCurrent || root.popup.isDetached); }
    }
    Connections {
        target: root.drawers
        function onLauncherChanged() { root.changed("launcher",root.drawers.launcher || root.dock.listOpen); }
        function onDashboardChanged() { root.changed("dashboard",root.drawers.dashboard); }
        function onSidebarChanged() { root.changed("sidebar",root.drawers.sidebar); }
        function onSessionChanged() { root.changed("session",root.drawers.session); }
        function onClipboardChanged() { root.changed("clipboard",root.drawers.clipboard); }
        function onUtilitiesChanged() { root.changed("utilities",root.drawers.utilities); }
    }
    Connections {
        target: root.dock
        function onListOpenChanged() { root.changed("launcher",root.drawers.launcher || root.dock.listOpen); }
        function onMenuOpenChanged() { root.changed("dock",root.dock.menuOpen); }
    }
    Connections {
        target: root.contextMenu
        function onVisibleChanged() { root.changed("context",root.contextMenu.visible); }
    }
    Connections {
        target: root.titleMenu
        function onVisibleChanged() { root.changed("title",root.titleMenu.visible); }
    }
    Component.onCompleted: {
        for (const id of names)
            if (drawers[id]) { changed(id,true); return; }
    }
}
