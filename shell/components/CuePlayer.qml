pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import Hyprstack.I18n
import qs.services
import qs.utils

Item {
    id: root
    property string error: ""
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property string sinkName: Audio.sink?.name ?? ""
    readonly property string sinkLabel: Audio.sink?.description ?? ""
    function play(path: string, level: int): void {
        stop();
        error = "";
        if (!path.startsWith("/") || !/\.(ogg|oga|wav|flac|mp3)$/i.test(path)) {
            error = Tr.tr("Select a local audio file");
            return;
        }
        if (!level) return;
        output.volume = Math.max(0, Math.min(1, level / 100));
        player.source = Paths.fileUrl(path);
        player.play();
        limit.restart();
    }
    function stop(): void {
        limit.stop();
        player.stop();
    }
    onSinkNameChanged: if (playing) stop()
    MediaDevices { id: devices }
    MediaPlayer {
        id: player
        audioOutput: AudioOutput {
            id: output
            device: {
                const available = devices.audioOutputs;
                const current = devices.defaultAudioOutput;
                if (!root.sinkName) return current;
                const match = available.find(d => d.id.toString() === root.sinkName);
                if (match) return match;
                if (root.sinkLabel && current.description !== root.sinkLabel)
                    return available.find(d => d.description === root.sinkLabel) ?? current;
                return current;
            }
        }
        onErrorOccurred: root.error = Tr.tr("Unable to play the interface sound")
    }
    Timer { id: limit; interval: 4000; onTriggered: player.stop() }
}
