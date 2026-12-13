#!/usr/bin/env python3
"""Exercise real smart routing on an isolated WirePlumber graph with no hardware."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
BINARY = Path(os.getenv("HICS_EQ_BINARY",ROOT/"build/native/desktop/hics-equalizer"))


def wait(test):
    deadline = time.monotonic()+6
    while time.monotonic()<deadline:
        if value := test():
            return value
        time.sleep(.05)
    raise AssertionError(test)


with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp)
    env=dict(os.environ,HOME=tmp,XDG_RUNTIME_DIR=tmp,PIPEWIRE_RUNTIME_DIR=tmp,
             PIPEWIRE_REMOTE="pipewire-0",XDG_CONFIG_HOME=tmp,XDG_DATA_HOME=tmp,
             XDG_STATE_HOME=tmp,XDG_CACHE_HOME=tmp)
    config=d/"wireplumber/wireplumber.conf.d"
    config.mkdir(parents=True)
    (config/"test.conf").write_text("wireplumber.profiles = { main = { monitor.alsa = disabled monitor.bluez = disabled monitor.v4l2 = disabled monitor.libcamera = disabled } }")
    (d/"hics").mkdir()
    processes=[]

    def start(*argv,**kw):
        with (d/(Path(argv[0]).name+".log")).open("w") as log:
            proc=subprocess.Popen(argv,env=env,stderr=log,**kw)
        processes.append(proc)
        return proc

    def read(*argv):
        return subprocess.check_output(argv,env=env,text=True,timeout=3)

    def settings(volume=0,bypass=False,enabled=True):
        new=d/"hics/temp"
        new.write_text(json.dumps(dict(enabled=enabled,bypass=bypass,gains=[0]*5+[volume]+[0]*4)))
        new.replace(d/"hics/equalizer.json")

    def nodes():
        return {o["info"]["props"].get("node.name"):o for o in json.loads(read("pw-dump"))
                if o["type"].endswith(":Node")}

    def linked(destination):
        dump=read("pw-link","-l")
        return dump.count("|-> "+destination+":playback_FL")==2

    def gains():
        for obj in nodes()["hics.eq.input"]["info"]["params"]["Props"]:
            params=obj.get("params",[])
            if "eq5:Gain" in params:
                return [params[params.index(f"eq{i}:Gain")+1] for i in range(10)]

    try:
        bus=start("dbus-daemon","--session","--nofork","--print-address=1",stdout=subprocess.PIPE,text=True)
        env["DBUS_SESSION_BUS_ADDRESS"]=env["DBUS_SYSTEM_BUS_ADDRESS"]=bus.stdout.readline().strip()
        start("pipewire")
        wait(lambda:(d/"pipewire-0").is_socket())
        start("wireplumber")
        wait(lambda:'metadata.name = "filters"' in read("pw-cli","list-objects","Metadata"))
        read("pw-cli","create-node","adapter","{ factory.name = support.null-audio-sink node.name = hics-test media.class = Audio/Sink object.linger = true audio.position = [ FL FR ] }")
        with open("/dev/zero","rb") as zero:
            for target in ([],["--target","hics-test"]):
                start("pw-cat","--playback","--raw",*target,"--rate","48000","--channels","2","--format","s16","-",stdin=zero)
        wait(lambda:linked("hics-test"))
        settings()
        eq=start(BINARY)
        wait(lambda:linked("hics.eq.input"))
        node=nodes()["hics.eq.input"]["id"]
        assert "hics-test" in read("wpctl","inspect","@DEFAULT_AUDIO_SINK@")
        settings(6)
        wait(lambda:gains()==[0]*5+[6]+[0]*4)
        assert nodes()["hics.eq.input"]["id"]==node
        settings(6,True)
        wait(lambda:linked("hics-test"))
        settings(-4)
        wait(lambda:linked("hics.eq.input"))
        settings(enabled=False)
        assert eq.wait(timeout=4)==0
        wait(lambda:linked("hics-test") and "hics.eq.input" not in nodes())
        settings(13)
        assert start(BINARY).wait(timeout=3)==0
        print("PASS: default and explicit streams, live gains, bypass, resume and graph removal")
    except Exception:
        for log in d.glob("*.log"):
            print(log.name,log.read_text()[-500:])
        raise
    finally:
        for p in reversed(processes):
            if p.poll() is None:
                p.terminate()
                try:p.wait(timeout=2)
                except subprocess.TimeoutExpired:p.kill();p.wait()
