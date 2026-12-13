pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Hyprstack.I18n
import Hyprstack

Singleton {
    id: root
    readonly property var stations: [
        {name:"Наше Радио",genre:"Рок",url:"https://nashe1.hostingradio.ru/nashe-128.mp3"},
        {name:"FIP",genre:"Jazz · Pop",url:"https://icecast.radiofrance.fr/fip-midfi.mp3"},
        {name:"Radio Paradise",genre:"Mix",url:"https://stream.radioparadise.com/mp3-128"},
        {name:"Radio Paradise Rock",genre:"Rock",url:"https://stream.radioparadise.com/rock-128"},
        {name:"Radio Paradise Mellow",genre:"Chill",url:"https://stream.radioparadise.com/mellow-128"}
    ]
    property var selected: null
    property var current: null
    property bool aside: false
    property bool live: false
    property bool stopping: false
    property bool failed: false
    readonly property bool fellBack: !!current && current !== selected
    readonly property bool wanted: !!selected && !aside && !failed
    readonly property var playing: wanted ? Mpris.players.values.filter(p=>p.isPlaying &&
        !(p.dbusName.includes(".mpv") && p.trackTitle==="LIVE · "+current?.name)) : []
    function yieldToPlayer(): void { if (playing.length && !grace.running && wanted) stop(true); }
    onPlayingChanged: if (playing.length) Qt.callLater(yieldToPlayer)

    function play(station): void {
        grace.restart();
        selected=station;
        failed=false;
        aside=false;
        for (const p of playing) if (p.canPause) p.pause();
        restart();
    }
    function stop(keep): void {
        aside=keep;
        if (!keep) { selected=null; failed=false; }
        grace.stop();
        restart();
    }
    function restart(): void {
        live=false;
        deadline.stop();
        if (player.running || stopping) {
            stopping=true;
            if (player.running) player.signal(15);
            forceStop.restart();
        } else { current=null; launch(); }
    }
    function launch(): void {
        if (!wanted || stopping || player.running) return;
        current=selected;
        connectStation();
    }
    function connectStation(): void {
        deadline.restart();
        player.command=["mpv","--no-config","--load-scripts=no","--ytdl=no","--no-video","--no-input-terminal","--no-msg-color","--term-status-msg=",
            "--network-timeout=8","--cache-secs=4","--demuxer-max-bytes=2MiB",
            "--force-media-title=LIVE · "+current.name,"--term-playing-msg=HICS_RADIO_READY","--",current.url];
        player.running=true;
    }
    function ended(): void {
        forceStop.stop();
        deadline.stop();
        live=false;
        if (stopping) {
            stopping=false;
            current=null;
            Qt.callLater(launch);
        } else if (wanted && !fellBack) {
            current=selected===stations[2]?stations[1]:stations[2];
            Qt.callLater(function(){if(root.wanted && !player.running && root.fellBack) root.connectStation()});
        } else if (wanted) {
            failed=true;
            Toaster.toast("Radio",Tr.tr("Radio stream unavailable"),"radio");
        }
    }
    Timer {id:grace;interval:2500;onTriggered:if(root.playing.length && root.wanted)root.stop(true)}
    Timer {id:forceStop;interval:1500;onTriggered:if(player.running && root.stopping)player.signal(9)}
    Timer {id:deadline;interval:12000;onTriggered:{
        if(player.running)player.signal(9);
        else root.ended();
    }}
    Process {
        id:player
        onStarted:if(root.stopping)signal(15)
        onExited:root.ended()
        stdout: SplitParser {
            onRead: line=>{
                if (line.trim()!=="HICS_RADIO_READY" || root.stopping) return;
                deadline.stop();
                root.live=true;
                Toaster.toast(root.fellBack?Tr.tr("Fallback station"):Tr.tr("On air"),root.current.name,"radio");
            }
        }
    }
    function results(text):var {
        const q=text.slice(1).trim().toLowerCase();
        const rows=[];
        if(selected && !q) {
            const status=failed?Tr.tr("Radio stream unavailable"):aside?Tr.tr("Resume radio"):
                live?(fellBack?Tr.tr("Fallback station"):Tr.tr("On air")):Tr.tr("Connecting…");
            rows.push({name:wanted?Tr.tr("Stop radio"):Tr.tr("Resume radio"),desc:status+" · "+(wanted?current??selected:selected).name,
                icon:wanted?"stop":"play_arrow",onClicked:list=>{if(wanted)stop(false);else play(selected);list.screenState.launcher=false}});
            if(!wanted) rows.push({name:Tr.tr("Stop radio"),desc:selected.name,icon:"stop",
                onClicked:list=>{stop(false);list.screenState.launcher=false}});
        }
        for(const station of stations) {
            if(!(station.name+" "+station.genre).toLowerCase().includes(q))continue;
            rows.push({name:station.name,desc:station.genre,icon:"radio",onClicked:list=>{play(station);list.screenState.launcher=false}});
        }
        return rows;
    }
}
