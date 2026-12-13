"""Exercise the independent fallback and rescue map on two nested compositors."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT=Path(__file__).resolve().parents[1]
DATA=Path(os.getenv("HICS_TEST_DATA",ROOT))
lua=DATA/"shell/assets/hyprland"
for standalone in (True,False):
    with tempfile.TemporaryDirectory() as home:
        base=Path(home)
        conf=base/"hypr"
        conf.mkdir()
        (conf/"hyprland.lua").write_text('error("broken user config")')
        entry=lua/"plain.lua"
        if not standalone:
            entry=base/"normal.lua"
            entry.write_text('package.path='+json.dumps(str(lua/"config/?.lua;"))+'..package.path\n'
                'hics_shortcuts=dofile('+json.dumps(str(lua/"shortcuts.lua"))+').install()\n'
                'hl.bind("SUPER + D",hl.dsp.exec_cmd("true"),{description="Original"})\n'
                'hl.define_submap("hyprstack-switcher",function() hl.bind("TAB",hl.dsp.exec_cmd("true")) end)\n'
                'hics_shortcuts.finish()\n')
        env=dict(os.environ,HOME=home,XDG_CONFIG_HOME=home,XDG_CACHE_HOME=home,XDG_STATE_HOME=home,
                 HICS_DATA_DIR=str(DATA),AQ_BACKEND="wayland",DBUS_SESSION_BUS_ADDRESS="unix:path="+home+"/absent")
        env.pop("HYPRLAND_INSTANCE_SIGNATURE",None)
        with (base/"log").open("w") as log:
            proc=subprocess.Popen(["Hyprland","--config",entry],env=env,stdout=log,stderr=subprocess.STDOUT)
        try:
            for _ in range(120):
                inst=next((v for v in json.loads(subprocess.check_output(["hyprctl","instances","-j"])) if v["pid"]==proc.pid),None)
                if inst:break
                if proc.poll() is not None:break
                time.sleep(.1)
            assert inst,(base/"log").read_text()[-1200:]
            env.update(WAYLAND_DISPLAY=inst['wl_socket'],HYPRLAND_INSTANCE_SIGNATURE=inst['instance'])
            def ctl(*args):
                return subprocess.check_output(["hyprctl","-i",inst["instance"],*args],env=env,timeout=4,text=True).strip()
            assert not ctl("configerrors"),ctl("configerrors")
            bindings=json.loads(ctl("-j","binds"))
            plain=[b for b in bindings if b["description"].startswith("Plain:")]
            assert len(plain)==(51 if standalone else 52),(len(plain),(base/"log").read_text()[-900:])
            assert all(b["submap"]==("" if standalone else "hics-plain") for b in plain)
            if standalone:
                assert not any(b["dispatcher"]=="global" for b in bindings)
                assert "hics" not in ctl("plugin","list")
                ctl("eval",'hl.dispatch(hl.dsp.focus({workspace=3}))')
                assert json.loads(ctl("-j","activeworkspace"))["id"]==3
            else:
                def mode(action):
                    ctl("eval",'hics_shortcuts.plain("'+action+'")')
                    return ctl("submap")
                default=ctl("submap")
                def cli(action):
                    return json.loads(subprocess.check_output([sys.executable,DATA/"shell/assets/hics_cli.py","plain",action],env=env,timeout=6))
                assert cli("status")==dict(enabled=False,available=True)
                assert cli("toggle")["enabled"]
                assert not cli("off")["enabled"]
                assert mode("toggle")=="hics-plain"
                assert mode("ready")=="hics-plain"
                assert mode("off")==default
                ctl("eval",'hl.dispatch(hl.dsp.submap("hyprstack-switcher"))')
                assert ctl("submap")=="hyprstack-switcher"
                subprocess.run([sys.executable,"-c","import session_runner;session_runner.activate_plain_shortcuts()"],
                               env=dict(env,PYTHONPATH=str(DATA/"shell/assets")),check=True,timeout=5)
                assert ctl("submap")=="hics-plain"
                assert mode("ready")==default
                ctl("eval",'hl.dispatch(hl.dsp.submap("hics-record"))')
                assert mode("crash")=="hics-record"
                assert any(b["description"]=="Original" and not b["submap"] for b in bindings)
            print("PASS", "standalone" if standalone else "in-session rescue",len(plain))
        finally:
            proc.terminate()
            try:proc.wait(timeout=4)
            except subprocess.TimeoutExpired:proc.kill();proc.wait()
