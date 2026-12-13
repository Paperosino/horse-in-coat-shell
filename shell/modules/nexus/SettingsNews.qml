pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Config
import Hyprstack.I18n
import qs.utils

Singleton {
    id: root
    property bool ready: false
    property bool writing: false
    property bool dirty: false
    property string error: ""
    property var visited: []
    property var seen: []
    property var keys: []
    readonly property var announcements: [
        {id:"desktop-180", page:"appearance", title:Tr.tr("Add a clock and system resources directly to the desktop")},
        {id:"audio-179", page:"audio", title:Tr.tr("Choose sounds for installation, completion and errors")},
        {id:"tools-179", page:"file-integration", title:Tr.tr("Search for drawing, recording and screenshots in the app menu")},
        {id:"profiles-177", page:"shortcuts", title:Tr.tr("Switch between hics, Windows and macOS keyboard shortcuts")},
        {id:"stage-173", page:"appearance", title:Tr.tr("Resize widgets in 5% steps and undo layout changes")},
        {id:"palette-173", page:"appearance", title:Tr.tr("Share desktop colours with local apps")},
        {id:"presets-173", page:"settings-workbench", title:Tr.tr("Switch settings presets and undo up to 40 changes")}
    ]
    readonly property var unread: {
        if (!ready) return [];
        const done = new Set(seen);
        return announcements.concat(keys).filter(entry => !done.has(entry.id));
    }
    function has(page: string): bool {
        return unread.some(entry => entry.page === page);
    }
    function inSection(section: string): bool {
        return unread.some(entry => PageRegistry.sectionFor(entry.page).id === section);
    }
    function load(previous): void {
        if (ready) return;
        const pages = {bar:"panels", appearance:"appearance", background:"appearance",
            notifs:"notifications", lock:"accounts", utilities:"accessibility"};
        // The dynamic output map has a dedicated human-readable announcement.
        keys = GlobalConfig.settingsRows().filter(row=>!row.path.startsWith("background.widgetLayouts")).map(row => {
            const target = pages[row.path.split(".")[0]];
            return {id:"key/"+row.path, page:target && PageRegistry.indexOf(target)>=0 ? target : "settings-workbench", title:row.path};
        });
        // Existing keys are a baseline, not hundreds of first-launch alerts.
        const saved = new Set(previous ?? keys.map(entry=>entry.id));
        seen = announcements.concat(keys).filter(entry=>saved.has(entry.id) || visited.includes(entry.page)).map(entry=>entry.id);
        ready = true;
        if (!previous || visited.length || seen.length !== previous.length) save();
    }
    function read(page: string): void {
        if (!ready) {
            if (!visited.includes(page)) visited = visited.concat(page);
            return;
        }
        const ids = unread.filter(entry=>entry.page===page).map(entry=>entry.id);
        if (!ids.length) return;
        seen = seen.concat(ids);
        save();
    }
    function save(): void {
        if (writing) { dirty = true; return; }
        writing = true;
        dirty = false;
        Qt.callLater(() => file.setText(JSON.stringify(root.seen)));
    }
    FileView {
        id: file
        path: Paths.state+"/settings-news.json"
        printErrors: false
        atomicWrites: true
        blockWrites: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (!Array.isArray(data)) throw Error();
                root.load(data);
            } catch (_) { root.error = Tr.tr("Cannot read settings news"); }
        }
        onLoadFailed: reason => {
            if (reason === FileViewError.FileNotFound) root.load(null);
            else root.error = Tr.tr("Cannot read settings news");
        }
        onSaved: {
            root.writing = false;
            root.error = "";
            if (root.dirty) root.save();
        }
        onSaveFailed: {
            root.writing = false;
            root.error = Tr.tr("Cannot save read markers");
        }
    }
}
