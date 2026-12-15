"""Run the installer's unprivileged IPC against an isolated shell, without audio output."""
import os, shutil, subprocess, tempfile, time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
DATA=Path(os.getenv("HICS_TEST_DATA","/usr/share/hics"))
with tempfile.TemporaryDirectory() as directory:
    base=Path(directory)
    shell=base/"shell"
    shutil.copytree(ROOT/"shell",shell,ignore=shutil.ignore_patterns("plugin","plugins","extras","__pycache__"))
    sound=shell/"modules/InterfaceSounds.qml"
    sound.write_text(sound.read_text().replace('        cue.play(path, options[event + "Volume"]);','        console.log("CUE",event,path);'))
    (shell/"shell.qml").write_text("""import QtQuick
import Quickshell
import qs.modules
import qs.services
ShellRoot {
    InterfaceSounds {
        options:Object.assign(DesktopFeedback.validated(DesktopFeedback.soundSchema,{}),{quiet:false})
    }
}""")
    env=dict(os.environ,HOME=directory,XDG_CONFIG_HOME=directory,XDG_CACHE_HOME=directory,XDG_DATA_HOME=directory,XDG_STATE_HOME=directory,
             XDG_RUNTIME_DIR=directory,QT_QPA_PLATFORM="wayland",HYPRSTACK_DATA_DIR=str(DATA),HYPRSTACK_SHELL_DIR=str(shell),
             QML_IMPORT_PATH=str(DATA/"qml"),QML2_IMPORT_PATH=str(DATA/"qml"),LD_LIBRARY_PATH=str(DATA/"qs/lib"),
             DBUS_SESSION_BUS_ADDRESS="unix:path="+directory+"/absent",HYPRLAND_INSTANCE_SIGNATURE="fixture")
    env["WAYLAND_DISPLAY"]=str(Path(os.environ["XDG_RUNTIME_DIR"])/os.environ["WAYLAND_DISPLAY"])
    env.pop("HICS_INSTALL_SILENT",None)
    qs=str(DATA/"qs/bin/hics-qs")
    installer=(ROOT/"install.sh").read_text()
    helper=installer[installer.index("installer_sound()"):installer.index('case "${1:-}"')].replace("/usr/share/hics/qs/bin/hics-qs",qs).replace("/usr/share/hics/shell",str(shell))
    helper+='\ninstaller_sound "$1"\n'
    def notify(stage,**extra):
        subprocess.run(["bash","-c",helper,"fixture",stage],env={**env,**extra},check=True,timeout=3)
    log=base/"output"
    def cues():return [line.split("CUE ")[1] for line in log.read_text().splitlines() if "CUE " in line]
    def wait(check):
        deadline=time.monotonic()+6
        while not check():
            if time.monotonic()>deadline:raise AssertionError(log.read_text()[-1400:])
            time.sleep(.04)
    with log.open("w") as out:
        proc=subprocess.Popen([qs,"-p",shell],env=env,stdout=out,stderr=out)
        try:
            wait(lambda:"Configuration Loaded" in log.read_text())
            notify("start")
            wait(lambda:len(cues())>=1)
            notify("done",HICS_INSTALL_SILENT="1")
            notify("fail")
            notify("done")
            wait(lambda:len(cues())>=3)
            assert [v.split()[0] for v in cues()]==["installStart","installFail","installDone"],cues()
            for cue in cues(): assert Path(cue.split()[1]).is_file()
            print("PASS: installer IPC, muted mode and three local audio selections")
        finally:
            proc.terminate()
            proc.wait(timeout=5)
