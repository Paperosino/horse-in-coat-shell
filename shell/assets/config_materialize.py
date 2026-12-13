"""Preview and apply changes only to named hics configuration seeds."""
from __future__ import annotations

import fcntl
import hashlib
import json
import os
import re
from pathlib import Path
import subprocess
import tempfile
import time

from config_owner import roots
from feature_common import atomic_json

MAX_BYTES = 1024 * 1024
ABSENT = object()


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    if path.is_symlink():
        raise ValueError(f"Refusing symbolic link: {path}")
    if not path.exists():
        return None
    if not path.is_file() or path.stat().st_size > MAX_BYTES:
        raise ValueError(f"Not a bounded regular file: {path}")
    with path.open("rb") as stream:
        data = stream.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError(f"File too large: {path}")
    return data


def replace(path, data, expected):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".hics-update-")
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        if read(path) != expected:
            raise ValueError(f"File changed during preview: {path}")
        if expected is None:
            os.link(tmp, path)
        else:
            os.replace(tmp, path)
    finally:
        Path(tmp).unlink(missing_ok=True)


def merge(base, local, incoming):
    def same(left, right):
        if left is ABSENT or right is ABSENT:
            return left is right
        return json.dumps(left,sort_keys=True) == json.dumps(right,sort_keys=True)

    if same(local, base):
        return incoming
    if same(incoming, base) or same(incoming, local):
        return local
    if all(isinstance(value, dict) for value in (base, local, incoming)):
        result = {}
        for key in sorted(base.keys() | local.keys() | incoming.keys()):
            value = merge(base.get(key, ABSENT), local.get(key, ABSENT), incoming.get(key, ABSENT))
            if value is not ABSENT:
                result[key] = value
        return result
    raise ValueError("Overlapping modifications")


def validate(name, data):
    if len(data) > MAX_BYTES:
        raise ValueError(f"Result too large: {name}")
    if name.endswith(".json"):
        obj = json.loads(data)
        if not isinstance(obj, dict):
            raise ValueError(f"Expected a JSON object: {name}")
    else:
        # Parse only. Never run a Lua config to validate it.
        subprocess.run(["luac","-p","-"], input=data, check=True, timeout=3, stderr=subprocess.DEVNULL)


def plan(config, state, shipped, requested, reset=False):
    if (config/"user_edits").is_symlink():
        raise ValueError("Refusing symbolic link for user_edits")
    raw = read(state/"manifest.json")
    manifest = json.loads(raw) if raw else {}
    if not isinstance(manifest,dict):
        raise ValueError("Invalid materialization manifest")
    sources = {f.name:f for f in shipped.iterdir() if f.suffix in (".lua",".json") and f.is_file()}
    names = sorted(sources)
    if requested:
        p = Path(requested).expanduser()
        if p.name not in sources or (p.parent != Path(".") and p.parent.resolve() != config.resolve()):
            raise ValueError("Expected an installed hics default filename")
        names = [p.name]
    entries = []
    for name in names:
        source = read(sources[name])
        current = read(config/name)
        overlay = read(config/"user_edits"/name)
        previous = None
        if name in manifest:
            key = manifest[name]
            if not isinstance(key,str) or not re.fullmatch(r"[a-f0-9]{64}",key):
                raise ValueError(f"Invalid base hash: {name}")
            previous = read(state/"base"/key)
            if previous is None or key != digest(previous):
                raise ValueError(f"Unknown base version: {name}")
        candidate = source
        if not reset:
            if overlay is not None:
                candidate = overlay
            elif current is not None and current != source and current != previous:
                if previous is None or previous == source:
                    candidate = current
                elif name.endswith(".json"):
                    try:
                        merged = merge(json.loads(previous), json.loads(current), json.loads(source))
                        candidate = json.dumps(merged,ensure_ascii=False,indent=2).encode()+b"\n"
                    except (ValueError,RecursionError):
                        candidate = None
                else:
                    candidate = None
        if candidate is None:
            action = "conflict"
        elif candidate == current:
            action = "keep" if candidate == source else "forked"
        else:
            action = "reset" if reset else "install" if current is None else "update"
            validate(name,candidate)
        entries.append((name,action,current,candidate,source,previous,overlay))
    return manifest, entries


def execute(config,state,shipped,requested=None,reset=False,apply=False):
    manifest, entries = plan(config,state,shipped,requested,reset)
    report = [{"name":name,"action":action,"removeOverlay":reset and overlay is not None}
              for name,action,_,_,_,_,overlay in entries]
    if not apply:
        return report
    stamp = str(time.time_ns())
    for name,action,current,candidate,source,previous,overlay in entries:
        if action == "conflict":
            parked = state/"kept-updates"/digest(source)/name
            if read(parked) != source:
                replace(parked,source,None)
            continue
        if candidate != current:
            if current is not None:
                replace(state/"backups"/stamp/name,current,None)
            replace(config/name,candidate,current)
        if reset and overlay is not None:
            path = config/"user_edits"/name
            if read(path) != overlay:
                raise ValueError(f"Overlay changed during reset: {name}")
            replace(state/"backups"/stamp/"user_edits"/name,overlay,None)
            path.unlink()
        if previous != source:
            # The manifest is the commit point. An interrupted base write leaves
            # the previous immutable blob available for the next invocation.
            key = digest(source)
            blob = state/"base"/key
            if read(blob) != source:
                replace(blob,source,None)
            manifest[name] = key
            atomic_json(state/"manifest.json",manifest,private=True)
    return report


def command(args):
    config,state,data = roots()
    state = state/"materialized"
    reset = args.command == "reset"
    if reset and args.apply and not args.path and not args.all:
        raise ValueError("Provide a file or --all to confirm a full reset")
    params = (config,state,data/"defaults/hics",args.path,reset)
    if args.apply:
        state.mkdir(parents=True,exist_ok=True)
        with (state/"lock").open("a") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX | fcntl.LOCK_NB)
            report = execute(*params,apply=True)
    else:
        report = execute(*params)
    print(json.dumps({"preview":not args.apply,"files":report},indent=2))
    return int(any(row["action"]=="conflict" for row in report))
