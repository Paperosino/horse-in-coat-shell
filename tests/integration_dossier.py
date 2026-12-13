"""Check dossier visibility and export on a private configuration."""
import os, json,base64
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    (base/"hics").mkdir()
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
        AboutPage { id:page; nState:nexus; width:560; height:430 }
    }
    Timer {
        interval:100;running:true;repeat:true
        property int phase:0
        onTriggered:{
            if (page.backend.busy) return;
            if (page.backend.error || !page.profile.barcode) throw Error(page.backend.error || "barcode");
            if (phase===0) { page.editing=true; page.toggleBlock("identity"); }
            else if (phase===1) page.exportFile(Quickshell.env("HOME")+"/report.json");
            else { console.log("ABOUT_OK"); Qt.quit(); }
            ++phase;
        }
    }
    Timer {interval:12000;running:true;onTriggered:Qt.exit(1)}
}""")
    env = dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_STATE_HOME=directory,
               XDG_CACHE_HOME=directory,XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",
               HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
               QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),
               LD_LIBRARY_PATH=str(DATA/"qs/lib"))
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run([DATA/"qs/bin/hics-qs","-p",shell],env=env,capture_output=True,text=True,timeout=16)
    output=result.stdout+result.stderr
    assert "TypeError:" not in output and "ReferenceError:" not in output,output[-2000:]
    assert result.returncode==0 and "ABOUT_OK" in output,output[-3000:]

    report=json.loads((base/"report.json").read_text())
    assert "identity" not in report and "hardware" in report
    snap=json.loads(subprocess.check_output(["python3",shell/"assets/machine_dossier.py","snapshot"],env=env))
    assert snap["codename"]==(base/"hics/codename").read_text().strip() and snap["hidden"]==["identity"]
    png=base/"barcode.png"
    png.write_bytes(base64.b64decode(snap["barcode"]))
    assert subprocess.check_output(["zbarimg","-q","--raw",png],text=True).strip()==snap["identifier"]
    print("PASS: visible-only export, persistence and barcode roundtrip")
