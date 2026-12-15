"""Route one hics player between two synthetic outputs in a private PipeWire graph."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.getenv("HICS_TEST_DATA", "/usr/share/hics"))
with tempfile.TemporaryDirectory(prefix="sound-output-") as directory:
    base = Path(directory)
    runtime = base/"rt"
    runtime.mkdir(mode=0o700)
    config = base/"config"
    wp = config/"wireplumber/wireplumber.conf.d"
    wp.mkdir(parents=True)
    (wp/"90-test.conf").write_text("wireplumber.profiles = { main = { monitor.alsa = disabled, monitor.bluez = disabled, monitor.v4l2 = disabled, monitor.libcamera = disabled } }")
    shell = base/"shell"
    shutil.copytree(ROOT/"shell", shell, ignore=shutil.ignore_patterns("plugin","extras","__pycache__"))
    env = dict(os.environ, HOME=directory, XDG_RUNTIME_DIR=str(runtime), PIPEWIRE_RUNTIME_DIR=str(runtime),
               PIPEWIRE_REMOTE="pipewire-0", PULSE_SERVER="unix:"+str(runtime/"pulse/native"),
               XDG_CONFIG_HOME=str(config), XDG_CACHE_HOME=str(base/"cache"), XDG_STATE_HOME=str(base/"state"),
               XDG_DATA_HOME=str(base/"data"), HICS_NO_ONBOARDING="1", HYPRSTACK_SHELL_DIR=str(shell),
               HYPRSTACK_DATA_DIR=str(DATA), QT_QPA_PLATFORM="wayland", GIO_USE_VFS="local", QML_IMPORT_PATH=str(DATA/"qml"))
    env["WAYLAND_DISPLAY"] = str(Path(os.environ["XDG_RUNTIME_DIR"]) / os.environ["WAYLAND_DISPLAY"])
    for name in ("HYPRLAND_INSTANCE_SIGNATURE","DISPLAY"):
        env.pop(name,None)
    processes = []
    def wait(check):
        deadline = time.monotonic()+9
        while not check():
            if time.monotonic()>deadline:
                raise AssertionError((base/"shell.log").read_text()[-2000:] if (base/"shell.log").exists() else "test server timeout")
            time.sleep(.06)

    def pactl(*args):
        return subprocess.check_output(["pactl",*args],env=env,text=True,timeout=4)
    try:
        bus = subprocess.Popen(["dbus-daemon","--session","--nofork","--print-address=1"],stdout=subprocess.PIPE,text=True)
        processes.append(bus)
        address = bus.stdout.readline().strip()
        env.update(DBUS_SESSION_BUS_ADDRESS=address,DBUS_SYSTEM_BUS_ADDRESS=address)
        for program in ("pipewire","wireplumber","pipewire-pulse"):
            with (base/(program+".log")).open("w") as log:
                processes.append(subprocess.Popen([program],env=env,stdout=log,stderr=log))
            if program=="pipewire":
                wait(lambda:(runtime/"pipewire-0").is_socket())
        wait(lambda:(runtime/"pulse/native").is_socket())
        names = ["hics-a","hics-b"]
        for name in names:
            pactl("load-module","module-null-sink","sink_name="+name,"sink_properties=device.description="+name)
        wait(lambda:all(n in pactl("list","short","sinks") for n in names))
        sinks = {row["name"]:row["index"] for row in json.loads(pactl("-f","json","list","sinks"))}
        assert set(sinks) == set(names), sinks
        (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.components
import qs.services
import qs.utils
ShellRoot {
    CuePlayer { id: cue; onErrorChanged: console.log(error) }
    Timer {
        interval: 180; repeat: true; running: true
        property string last: ""
        onTriggered: {
            if (!cue.sinkName || cue.sinkName===last) return;
            last=cue.sinkName;
            console.log("CUE",last, cue.sinkLabel);
            cue.play(Paths.toLocalFile(Qt.resolvedUrl("assets/sounds/dew/login.wav")),50);
        }
    }
}""")
        pactl("set-default-sink",names[0])
        wait(lambda:pactl("get-default-sink").strip()==names[0])
        with (base/"shell.log").open("w") as log:
            processes.append(subprocess.Popen([DATA/"qs/bin/hics-qs","-p",shell],env=dict(env,LD_LIBRARY_PATH=str(DATA/"qs/lib")),stdout=log,stderr=log))
        for name in [*names,names[0]]:
            pactl("set-default-sink",name)
            def routed():
                rows = json.loads(pactl("-f","json","list","sink-inputs"))
                return any(row["sink"]==sinks[name] and not row["corked"] for row in rows)
            wait(routed)
            print("PASS: hics stream routed to",name,flush=True)
        print((base/"shell.log").read_text()[-950:])
    finally:
        for proc in reversed(processes):
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=5)
