import QtQuick
import QtMultimedia
import Quickshell.Services.UPower
import qs.services
import Hyprstack.I18n
import Hyprstack.Services

Item {
    id: root
    required property var pluginApi
    readonly property var options: pluginApi.settings
    property double lastSound: 0
    readonly property bool suppressed: Notifs.dnd || Presentation.active || Recorder.running || NotificationPolicy.paused
    onSuppressedChanged: if (suppressed) player.stop()

    function play(event: string): void {
        if (startup.running || suppressed || !options[event]) return;
        const today = new Date();
        const hour = today.getHours();
        const start = options.quietStart, end = options.quietEnd;
        if (options.quiet && (start < end ? hour >= start && hour < end : hour >= start || hour < end)) return;
        if (event !== "volume" && event !== "capture" && Notifs.hasFullscreen()) return;
        const elapsed = today.getTime() - lastSound;
        if (elapsed >= 0 && elapsed < 140) return;
        const path = options[event + "File"];
        if (typeof path !== "string" || !path.startsWith("/") || !/\.(ogg|oga|wav|flac|mp3)$/i.test(path)) {
            Notifs.lastError = Tr.tr("Select a local audio file");
            return;
        }
        lastSound = today.getTime();
        player.stop();
        output.volume = Math.max(0, Math.min(1, options[event + "Volume"] / 100));
        player.source = "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
        player.play();
        limit.restart();
    }

    Timer { id: startup; interval: 1500; running: true }
    Timer { id: limit; interval: 4000; onTriggered: player.stop() }
    MediaPlayer {
        id: player
        audioOutput: AudioOutput { id: output }
        onErrorOccurred: Notifs.lastError = Tr.tr("Unable to play the interface sound")
    }
    Connections {
        target: Audio
        function onVolumeChanged() { if (!Audio.muted) root.play("volume"); }
        function onSourceMutedChanged() { root.play("microphone"); }
    }
    Connections {
        target: UPower
        function onOnBatteryChanged() { root.play(UPower.onBattery ? "unplug" : "plug"); }
    }
    Connections {
        target: Notifs
        function onPopupArrived() { root.play("message"); }
        function onScreenshotTaken() { root.play("capture"); }
    }
}
