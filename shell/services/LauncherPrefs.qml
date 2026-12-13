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
