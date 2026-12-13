"""Exercise surface arbitration in a temporary profile."""
import json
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
    shell = base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules.drawers
ShellRoot {
    component Monitor: SurfaceManager {
        drawers: QtObject {
            property bool dashboard
            property bool sidebar
            property bool launcher
            property bool session
            property bool clipboard
            property bool utilities
        }
        dock: QtObject {
            property bool menuOpen
            property bool listOpen
            function closeMenu() { menuOpen=false; }
        }
        popup: QtObject {
            property bool hasCurrent
            property bool isDetached
            property string currentName
            function close() { hasCurrent=false; isDetached=false; }
        }
        titleMenu: QtObject {
            property var request: null
            readonly property bool visible: !!request
        }
        contextMenu: QtObject { property bool visible }
    }
    Monitor {id:a}
    Monitor {id:b}
    Timer {
        interval:100; running:true
        onTriggered: {
            if (a.toggle("unknown")) throw Error("invalid");
            a.toggle("dashboard");
            b.toggle("sidebar");
            a.toggle("launcher");
            if (a.drawers.dashboard || !a.drawers.launcher || !b.drawers.sidebar) throw Error("monitor isolation");
            a.popup.hasCurrent=true;
            if (a.popupActive || !a.drawers.launcher) throw Error("hover");
            a.dock.menuOpen=true;
            if (a.drawers.launcher || !a.dock.menuOpen) throw Error("dock");
            a.titleMenu.request={id:1};
            if (a.dock.menuOpen || a.owner!=="title") throw Error("title");
            a.contextMenu.visible=true;
            if (a.titleMenu.visible || a.owner!=="context") throw Error("context");
            a.closeAll();
            a.toggle("session");
            a.toggle("session");
            if (a.owner || a.contextMenu.visible || !b.drawers.sidebar) throw Error("toggle");
            console.log("SURFACE_OK"); Qt.quit();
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
    assert result.returncode==0 and "SURFACE_OK" in output,output[-3000:]
    print("PASS: separate monitor state, replacement, toggle and hover priority")
