"""Exercise settings revert and guarded reset on a private configuration."""
import os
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
import qs.modules.nexus.pages
import Hyprstack.Config
ShellRoot {
    Item {
        NexusState { id: nexus }
        SettingsWorkbenchPage { id: page; nState:nexus; width:620; height:460 }
    }
    Timer {
        interval: 350; running:true
        onTriggered: {
            const path="osd.hideDelay";
            function row(){ return GlobalConfig.settingsRows().find(r=>r.path===path); }
            const before=row();
            page.change(before,1700,false);
            if(row().value!==1700) throw Error("edit");
            page.previewReset(path);
            if(row().value!==1700) throw Error("preview");
            page.confirmReset();
            if(row().overridden) throw Error("reset");
            page.revert();
            if(row().value!==1700) throw Error("undo");
            const previous=page.activePreset;
            page.applyPreset(1);
            if(page.activePreset!==1) throw Error("preset");
            page.applyPreset(2);
            page.revert();
            if(page.activePreset!==1) throw Error("group undo");
            page.revert();
            if(page.activePreset!==previous) throw Error("second undo");
            GlobalConfig.editSetting(path,1800);
            page.revert();
            if(row().value!==1700) throw Error("immediate undo");
            page.previewReset(path);
            GlobalConfig.editSetting(path,2100);
            page.confirmReset();
            if(row().value!==2100 || !page.failure) throw Error("stale preview");
            for (let i=0;i<43;++i){ GlobalConfig.editSetting(path,2200+i);GlobalConfig.flushHistory(); }
            if(GlobalConfig.undoDepth!==40) throw Error("history bound");
            for (let i=0;i<40;++i) GlobalConfig.undoSettings();
            if(row().value!==2202 || GlobalConfig.undoDepth!==0) throw Error("history order");
            page.importCard.preview([Quickshell.env("HOME")+"/style.conf"]);
            steps.start();
        }
    }
    Timer {
        id:steps; interval:80; repeat:true
        property int phase:0
        onTriggered: {
            const card=page.importCard;
            if (card.backend.busy) return;
            if (card.backend.error) throw Error(card.backend.error);
            if (phase===0) {
                if (card.plan?.settings["general.gaps_in"]!==11) throw Error("preview");
                card.review();
            } else if (phase===1 || phase===3) {
                if (!card.plan?.token) throw Error("token");
                card.apply();
            } else if (phase===2) card.preview(["--undo"]);
            else { console.log("WORKBENCH_OK"); Qt.quit(); }
            ++phase;
        }
    }
    Timer {interval:5000;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               DBUS_SESSION_BUS_ADDRESS="unix:path="+directory+"/absent",
               DBUS_SYSTEM_BUS_ADDRESS="unix:path="+directory+"/absent",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=8)
    output=result.stdout+result.stderr
    assert result.returncode==0 and "WORKBENCH_OK" in output,output[-3000:]
    assert not (base/"hics/local.lua").exists()
    print("PASS: settings reset, undo and stale preview rejection")
