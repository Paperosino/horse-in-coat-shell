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
            page.previewReset(path);
            GlobalConfig.editSetting(path,2100);
            page.confirmReset();
            if(row().value!==2100 || !page.failure) throw Error("stale preview");
            console.log("WORKBENCH_OK"); Qt.quit();
        }
    }
    Timer {interval:3000;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=8)
    output=result.stdout+result.stderr
    assert result.returncode==0 and "WORKBENCH_OK" in output,output[-3000:]
    print("PASS: settings reset, undo and stale preview rejection")
