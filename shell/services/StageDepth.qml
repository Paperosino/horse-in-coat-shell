pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root
    property var outputs: ({})
    function source(output: string): string {
        const config = LiveWallpapers.forScreen(output);
        if (config.kind === "static") return Wallpapers.current;
        const video = LiveWallpapers.videoSource(config);
        return video.toString() ? Paths.toLocalFile(video) : config.source;
    }
    function subject(output: string): string {
        const entry = outputs[output];
        return entry && entry.source === source(output) ? entry.subject : "";
    }
    FileView {
        path: Paths.config + "/stage.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: root.outputs = ({})
        onLoaded: {
            try { root.outputs = JSON.parse(text()) || {}; }
            catch (_) { root.outputs = ({}); }
        }
    }
}
