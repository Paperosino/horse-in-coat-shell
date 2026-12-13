"""Verify software fallback with a nested output and simulated DDC bus only."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from PIL import Image
from integration_support import require_wayland_session

require_wayland_session()
ROOT = Path(__file__).resolve().parents[1]


def wait_for(check):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        value = check()
        if value:
            return value
        time.sleep(.08)
    raise AssertionError("Brightness transition timed out")


with tempfile.TemporaryDirectory(prefix="hics-dimming-") as directory:
    base = Path(directory)
    shell = base / "shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","__pycache__"))
    (shell/"shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
ShellRoot {
    PanelWindow {
        color: "white"
        anchors {top:true;bottom:true;left:true;right:true}
        WlrLayershell.layer: WlrLayer.Background
    }
    Timer {
        interval: 80; repeat: true; running: true
        onTriggered: {
            const m = Brightness.monitors[0];
            if (!m?.ready || m.connector !== "WAYLAND-1") return;
            if (m.pending || m.io.running) return;
            if (m.brightness > 0.6) m.setBrightness(0.4);
        }
    }
}''')
    config = base/"test.lua"
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1024x720@60",position="0x0",scale=1})\n')
    fake = base/"ddcutil"
    fake.write_text("""#!/bin/sh
echo "$*" >> "$TRACE"
case "$*" in
  detect*) if [ "$MODE" != missing ]; then printf 'Display 1\\n   I2C bus: /dev/i2c-9876\\n   DRM connector: card7-WAYLAND-1\\n'; fi;;
  *getvcp*) echo 'VCP 10 C 180 200';;
  *setvcp*) [ "$MODE" = working ];;
esac
""")
    fake.chmod(0o700)
    env = dict(os.environ,AQ_BACKEND="wayland",XDG_CONFIG_HOME=str(base/"config"),
               XDG_STATE_HOME=str(base/"state"),XDG_DATA_HOME=str(base/"data"),XDG_CACHE_HOME=str(base/"cache"))
    env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
    with (base/"log").open("w") as log:
        compositor = subprocess.Popen(["Hyprland","--config",config],env=env,stdout=log,stderr=subprocess.STDOUT)
        try:
            instance = wait_for(lambda:next((i for i in json.loads(subprocess.check_output(["hyprctl","instances","-j"]))
                                              if i["pid"] == compositor.pid),None))
            env.update(WAYLAND_DISPLAY=instance["wl_socket"],HYPRLAND_INSTANCE_SIGNATURE=instance["instance"],
                       PATH=str(base)+":"+env["PATH"],QML_IMPORT_PATH="/usr/share/hics/qml",
                       QML2_IMPORT_PATH="/usr/share/hics/qml")
            for mode in ("missing","rejected","working"):
                trace = base/mode
                proc = subprocess.Popen(["dbus-run-session","--","env","LD_LIBRARY_PATH=/usr/share/hics/qs/lib",
                                         "/usr/share/hics/qs/bin/hics-qs","-p",shell],
                                        env=dict(env,TRACE=str(trace),MODE=mode),stdout=log,stderr=subprocess.STDOUT)
                try:
                    def dimmed():
                        return b"hics-dimmer" in subprocess.check_output(["hyprctl","-i",instance["instance"],"layers"])
                    if mode == "working":
                        wait_for(lambda:trace.exists() and "setvcp 10 80" in trace.read_text())
                        assert not dimmed()
                    else:
                        wait_for(dimmed)
                        def sample():
                            subprocess.run(["grim",base/"frame.png"],env=env,check=True,timeout=3)
                            with Image.open(base/"frame.png") as frame:
                                value=frame.convert("RGB").getpixel((frame.width//2,frame.height//2))[0]
                            return 60 < value < 210
                        wait_for(sample)
                    assert trace.read_text().count("detect")==1
                    print("PASS",mode,trace.read_text().splitlines(),flush=True)
                finally:
                    subprocess.run(["/usr/share/hics/qs/bin/hics-qs","-p",shell,"kill"],
                                   env=dict(env,LD_LIBRARY_PATH="/usr/share/hics/qs/lib"),timeout=4,capture_output=True)
                    try: proc.wait(timeout=4)
                    except subprocess.TimeoutExpired: proc.terminate();proc.wait(timeout=3)
                    wait_for(lambda:not dimmed())
        except Exception:
            print((base/"log").read_text()[-1800:])
            raise
        finally:
            compositor.terminate()
            try: compositor.wait(timeout=5)
            except subprocess.TimeoutExpired: compositor.kill();compositor.wait()
