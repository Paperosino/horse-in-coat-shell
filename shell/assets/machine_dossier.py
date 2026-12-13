"""On-demand local system profile. Only the derived edition leaves this helper."""
import base64
import datetime
import fcntl
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys

from feature_common import atomic_json

WORDS = """ALDER AMBER ANCHOR APEX ARBOR ARCTIC ARROW ASPEN ATLAS AURORA
BASALT BAY BEACON BIRCH BLOOM BREEZE BROOK CANYON CEDAR CIRRUS
CLOUD COBALT COMET CORAL CRANE CREST CYPRESS DAWN DELTA DUNE
EAGLE ECHO ELM EMBER FALCON FERN FIELD FINCH FLINT FOREST
FROST GALE GLEN GRANITE GROVE HARBOR HAZEL HERON HILL INDIGO
IRIS IVY JADE JUNIPER KESTREL LAKE LARCH LARK LEAF LIME
LUNA LYNX MAPLE MARBLE MEADOW MICA MIST MOSS NEBULA NORTH
NOVA OAK OCEAN OLIVE ONYX OPAL ORBIT OTTER PEAK PEARL
PINE QUARTZ RAVEN REED RIDGE RIVER ROBIN SAGE SKY""".split()
BLOCKS = ("identity", "system", "hardware", "desktop", "software", "plugins")


def read(path, limit=65536):
    try:
        with open(path, encoding="utf-8", errors="replace") as stream:
            return stream.read(limit).strip()
    except OSError:
        return ""


def output(*args):
    try:
        return subprocess.check_output(args, stderr=subprocess.DEVNULL, timeout=3)
    except (OSError, subprocess.SubprocessError):
        return b""


def edition(machine, date):
    number = 2166136261
    for byte in (machine + date).encode():
        number = ((number ^ byte) * 16777619) & 0xffffffff
    return f"{number:08X}"


def identity(state):
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state/"dossier.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        path = state/"codename"
        if not path.exists():
            with path.open("x") as file:
                file.write(secrets.choice(WORDS)+"\n")
        name = read(path, 128)
        if not re.fullmatch("[A-Z]{2,24}", name):
            raise ValueError("Invalid hics codename")
        marker = state/"dossier-date.json"
        if not marker.exists():
            log = read("/var/log/pacman.log")
            match = re.search(r"^\[(\d{4}-\d\d-\d\d).*?\[ALPM\] installed ", log, re.M)
            date = match[1] if match else datetime.date.today().isoformat()
            atomic_json(marker, {"date":date, "origin":"pacman" if match else "profile"}, private=True)
        stamp = json.loads(read(marker))
        date = datetime.date.fromisoformat(stamp["date"]).isoformat()
    identifier = f"HICS-{name}-{date.replace('-', '')}"
    machine = read("/etc/machine-id", 128)
    image = output("zint", "-b", "20", "--quietzones", "--notext", "--height", "32",
                   "--filetype=PNG", "--direct", "-d", identifier)
    return dict(codename=name, date=date, origin=stamp["origin"], identifier=identifier,
                edition=edition(machine,date) if machine else "",
                barcode=base64.b64encode(image).decode())


def snapshot(state):
    result = identity(state)
    cpu = read("/proc/cpuinfo")
    model = re.search(r"^model name\s*:\s*(.+)$", cpu, re.M)
    if model:
        result["cpu"] = " ".join(re.sub(r"\([^)]*\)", "", model[1].split("@")[0]).split())[:26]
    result["threads"] = os.cpu_count()
    pairs = set()
    for core in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/topology/core_id"):
        value = read(core)
        if value:
            pairs.add((read(core.with_name("physical_package_id")), value))
    if pairs:
        result["cores"] = len(pairs)
    result["gpu"] = "\n".join(line.split(": ",1)[1] for line in output("lspci").decode(errors="replace").splitlines()
                              if re.search(r"(VGA compatible|3D|Display) controller: ",line))
    result["memory"] = round(os.sysconf("SC_PHYS_PAGES")*os.sysconf("SC_PAGE_SIZE")/2**30,1)
    result["disk"] = round(shutil.disk_usage("/").total/2**30,1)
    if shutil.which("pacman"):
        for key, flag in (("packages","-Qq"),("foreign","-Qmq")):
            data = output("pacman",flag)
            if data:
                result[key] = data.count(b"\n")
    result["cursor"] = os.getenv("HYPRCURSOR_THEME") or os.getenv("XCURSOR_THEME")
    data = Path(os.getenv("HYPRSTACK_DATA_DIR","/usr/share/hics"))
    from hics_cli import VERSION
    result["cli"] = VERSION
    versions = output(data/"qs/bin/hics-qs","--version").decode(errors="replace").split()
    if len(versions)>1:
        result["qs"] = versions[1]
    result["compositor"] = output("pacman","-Q","hics-hyprland").decode().strip()
    result["hidden"] = json.loads(read(state/"dossier.json") or "[]")
    return result


def command(state, action):
    if action=="snapshot":
        return snapshot(state)
    payload = json.loads(sys.stdin.read(65536))
    if action=="visibility":
        hidden = [key for key in BLOCKS if key in payload["hidden"]]
        atomic_json(state/"dossier.json",hidden,private=True)
        return {"hidden":hidden}
    if action=="export":
        path = Path(payload["path"])
        if not path.is_absolute() or path.suffix.lower()!=".json" or path.is_symlink():
            raise ValueError("Choose a local JSON file")
        atomic_json(path,{k:v for k,v in payload["blocks"].items() if k in BLOCKS},private=True)
        return {"path":str(path)}
    raise ValueError("Unknown action")


if __name__=="__main__":
    try:
        state = Path(os.getenv("XDG_STATE_HOME",Path.home()/".local/state"))/"hics"
        print(json.dumps(command(state,sys.argv[1]),ensure_ascii=False))
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(json.dumps({"error":str(error)}))
