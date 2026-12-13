"""Exercise the actual night light QML with an isolated renderer substitute."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    for name in ("NightLight.qml", "Schedule.js"):
        shutil.copy(ROOT / "shell/modules" / name, base)
    renderer = base / "hyprsunset"
    renderer.write_text("""#!/usr/bin/env python3
import os, signal, sys
from pathlib import Path
def stop(*args):
    raise SystemExit
signal.signal(signal.SIGTERM, stop)
with open(os.environ['RENDER_LOG'], 'a') as log:
    print(*sys.argv[1:],file=log)
signal.pause()
""")
    renderer.chmod(0o700)
    (base / "shell.qml").write_text("""import QtQuick
import Quickshell
ShellRoot {
    QtObject { id: api; property var settings: ({temperature:4300}) }
    NightLight { id: renderer; settings: api.settings }
    Timer {
        interval: 650; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (renderer.failed) Qt.exit(2);
            if (step === 0) api.settings = {temperature:4200};
            if (step === 1) api.settings = {paused:true};
            if (step === 2) api.settings = {temperature:4400};
            if (step === 3) api.settings = {temperature:6500};
            if (step === 4) Qt.quit();
            step++;
        }
    }
}""")
    env = dict(os.environ, PATH=str(base)+":"+os.environ["PATH"], QT_QPA_PLATFORM="offscreen",
               XDG_RUNTIME_DIR=directory, RENDER_LOG=str(base/"events"))
    env.pop("WAYLAND_DISPLAY",None)
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    result = subprocess.run(["/usr/share/hics/qs/bin/hics-qs","-p",directory],env=env,
                            capture_output=True,text=True,timeout=7)
    assert not result.returncode,result.stderr
    events = (base/"events").read_text().splitlines()
    assert events == ["--temperature 4300","--temperature 4200","--temperature 4400"],events
    print("PASS night light reconfiguration, pause and neutral profile")
