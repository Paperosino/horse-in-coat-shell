pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root
    readonly property string layout: settings.layout
    readonly property int columns: Math.min(10,Math.max(2,settings.columns))
    readonly property int size: Math.max(28,Math.min(72,settings.iconSize))
    readonly property bool labels: settings.labels
    readonly property bool suggestFiles: settings.suggestFiles
    readonly property bool autoCalc: settings.autoCalc
    readonly property bool favoritesFirst: settings.favoritesFirst
    component Entries: FileView {
        property var entries: []
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: entries = []
        onLoaded: {
            try {
                const raw = text();
                if (raw.length > 262144) throw new Error("File too large");
                const data = JSON.parse(raw);
                if (!Array.isArray(data)) throw new Error("Expected a list");
                entries = data.slice(0, 256).filter(row => typeof row?.name === "string" &&
                    row.name.length > 0 && row.name.length <= 100 && typeof row.keyword === "string" &&
                    /^[^\s]{1,48}$/.test(row.keyword));
            } catch (e) {
                entries = [];
                console.warn("Invalid launcher configuration", path);
            }
        }
    }
    readonly property Entries scripts: Entries { path: Paths.config + "/launcher-scripts.json" }
    readonly property Entries snippets: Entries { path: Paths.config + "/launcher-snippets.json" }
    readonly property Entries quicklinks: Entries { path: Paths.config + "/launcher-quicklinks.json" }

    function set(key: string, value: var): void {
        settings[key] = value;
        storage.writeAdapter();
    }
    FileView {
        id: storage
        path: Paths.config + "/launcher-view.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        adapter: JsonAdapter {
            id: settings
            property string layout: "minimal"
            property int columns: 6
            property int iconSize: 44
            property bool labels: true
            property bool suggestFiles: true
            property bool autoCalc: true
            property bool favoritesFirst: false
        }
    }
}
