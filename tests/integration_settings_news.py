"""Check settings news across restarts on a private configuration."""
import os, json
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    (base/"hics").mkdir()
    (base/"hics/hypr-user.lua").write_text('dofile("local.lua")')
    (base/"style.conf").write_text("general:gaps_in=11")
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.nexus
import qs.modules.nexus.navpane
ShellRoot {
    NexusState { id: state }
    Item {
        width: 940; height: 700
        NavPane { id:nav; nState:state; width:220; height:700 }
        Pages { id: pages; nState:state; width:700; height:700 }
    }
    Timer {
        interval:60; running:true; repeat:true
        property int phase:0
        onTriggered: {
            if (!SettingsNews.ready || SettingsNews.writing || !SettingsUsage.ready || SettingsUsage.writing || SettingsUsage.dirty || !pages.currentItem) return;
            if (!phase) {
                if (Quickshell.env("REOPEN")==="yes") {
                    if (SettingsUsage.recent.length!==5 || SettingsUsage.recent[0]!=="display 2"
                        || SettingsUsage.frequent[0].id!=="display" || SettingsUsage.visits.display!==2) throw Error("daily persistence");
                    nav.reuseSearch(0);
                    if (state.searchQuery!=="display 2") throw Error("history replay");
                    SettingsUsage.clear();
                    if (SettingsUsage.frequent.length || SettingsUsage.recent.length) throw Error("clear");
                    if (SettingsNews.has("settings-workbench") || !SettingsNews.has("panels")) throw Error("bad persisted news");
                    phase=3; return;
                }
                if (SettingsNews.unread.length!==SettingsNews.announcements.length || !SettingsNews.has("appearance") || !SettingsNews.has("audio") || !SettingsNews.has("shortcuts") || !SettingsNews.has("file-integration") || SettingsNews.announcements.some(a=>PageRegistry.indexOf(a.page)<0) || !SettingsNews.inSection("maintenance")) throw Error("unexpected baseline");
                phase=1;
                state.openPage("settings-workbench");
            } else if (phase===3) { console.log("NEWS_OK"); Qt.quit(); } else if (phase===1 && !SettingsNews.has("settings-workbench")) {
                if (!SettingsNews.has("appearance") || SettingsNews.inSection("maintenance")) throw Error("wrong group");
                SettingsUsage.record("never store this");
                if (SettingsUsage.recent.length) throw Error("opt in");
                SettingsUsage.remember=true;
                for(let n=0;n<8;n++) SettingsUsage.record("display "+n);
                SettingsUsage.record("display 2");
                SettingsUsage.visit("display");
                SettingsUsage.visit("display");
                phase=2;
                state.openPage("daily");
            } else if (phase===2 && pages.currentItem.currentItem?.objectName==="dailyPage") {
                console.log("NEWS_OK"); Qt.quit();
            }
        }
    }
    Timer {interval:4500;running:true;onTriggered:{console.log("TIMEOUT",SettingsNews.ready,SettingsNews.writing,SettingsNews.error,SettingsNews.unread.length,pages.currentItem,state.currentPageIdx);Qt.exit(1)}}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    for run in ("no", "yes"):
        result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=dict(env,REOPEN=run),capture_output=True,text=True,timeout=8)
        output=result.stdout+result.stderr
        output="\n".join(line for line in output.splitlines() if "accessed without a screen" not in line)
        assert result.returncode==0 and "NEWS_OK" in output,output[-2200:]
        assert not any(msg in output for msg in ("TypeError:", "ReferenceError:", "Binding loop")),output[-2200:]
        marker=base/"hics/settings-news.json"
        if run=="no":
            known=json.loads(marker.read_text())
            known.remove("key/bar.persistent")
            marker.write_text(json.dumps(known))
    usage=json.loads((base/"hics/settings-usage.json").read_text())
    assert usage["recent"]==[] and usage["visits"]=={}
    print("PASS: news, new schema key, daily navigation, visits, search opt-in, limit, restart and clear")
