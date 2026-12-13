"""Manage per-app Hyprland capture rules without reloading the compositor."""
import argparse
import fcntl
import json
import re
import subprocess
import sys

from config_materialize import read, replace
from feature_common import CONFIG, run, lua

FILE = CONFIG / "cast-privacy.json"


def ctl(*args):
    return run(["hyprctl", *args], timeout=5)


def valid(value):
    return isinstance(value, str) and bool(re.fullmatch(r"[\w .@+:/()-]{1,160}", value)) and bool(value.strip())


def load(raw):
    data = json.loads(raw) if raw is not None else {"enabled": True, "apps": {}}
    if (not isinstance(data, dict) or not isinstance(data.get("enabled"), bool)
            or not isinstance(data.get("apps"), dict) or len(data["apps"]) > 128
            or not all(valid(k) and isinstance(v, bool) for k,v in data["apps"].items())):
        raise ValueError("Invalid cast-privacy.json")
    return data


def apply(shown):
    code = "return hics_cast_sync(" + lua(shown) + ")"
    if ctl("repl",code) != "true":
        raise ValueError("Hyprland rejected capture rules. Check your hics session.")
    errors = ctl("configerrors")
    if errors not in ("", "ok"):
        raise ValueError(errors[:512])


def update(action, operation=None, app=None):
    CONFIG.mkdir(parents=True, exist_ok=True)
    with (CONFIG/"cast-privacy.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX | fcntl.LOCK_NB)
        raw = read(FILE)
        data = load(raw)
        apps = data["apps"]
        previous = ctl("repl", 'return hics_cast_sync and (hics_cast_shown or "!") or "?"')
        if previous=="?":
            raise ValueError("Sign out and back in to load hics capture rules")
        if previous!="!" and not valid(previous):
            raise ValueError("Unexpected Hyprland capture status")
        clients = json.loads(ctl("-j","clients"))
        current = {c["class"] for c in clients if valid(c.get("class"))}
        shown = "" if previous == "!" else previous
        if action != "status":
            if ctl("configerrors") not in ("","ok"):
                raise ValueError("Fix existing Hyprland config errors before changing capture rules")
            if action in ("app","show"):
                if not app:
                    app = json.loads(ctl("-j","activewindow")).get("class")
                if not valid(app):
                    raise ValueError("Select an application with a supported window class")
                if action == "show":
                    if not data["enabled"] or not apps.get(app):
                        raise ValueError("This app is not hidden")
                    shown = "" if shown == app else app
                elif operation == "forget":
                    apps.pop(app,None)
                elif operation in ("add","remove","toggle"):
                    apps[app] = not apps.get(app,False) if operation=="toggle" else operation=="add"
                else:
                    raise ValueError("Unknown app operation")
            elif action in ("on","off","toggle"):
                data["enabled"] = not data["enabled"] if action=="toggle" else action=="on"
            else:
                raise ValueError("Unknown action")
            if action != "show":
                shown = ""
            new = json.dumps(data,ensure_ascii=False,sort_keys=True).encode()
            load(new)
            if action != "show":
                replace(FILE,new,raw)
            try:
                apply(shown)
            except Exception as error:
                if action != "show":
                    if raw is None:
                        if read(FILE)!=new:
                            raise ValueError("File changed during rollback") from error
                        FILE.unlink()
                    else:
                        replace(FILE,raw,new)
                try:
                    apply("" if previous=="!" else previous)
                except Exception as rollback:
                    raise ValueError(f"Capture protection unconfirmed. Stop sharing. {rollback}") from error
                raise
        return dict(enabled=data["enabled"],shown=shown,
                    apps=[dict(id=k,hidden=apps.get(k,False),saved=k in apps,running=k in current)
                          for k in sorted(current | apps.keys(),key=str.casefold)])


def arguments(parser):
    parser.add_argument("action",nargs="?",default="status",choices=["status","on","off","toggle","app","show"])
    parser.add_argument("params",nargs="*")


def command(args):
    params=args.params
    if args.action=="app" and len(params)<=2:
        result=update("app",params[0] if params else "toggle",params[1] if len(params)==2 else None)
    elif args.action=="show" and len(params)<=1:
        result=update("show",app=params[0] if params else None)
    elif not params:
        result=update(args.action)
    else:
        raise ValueError("Unexpected arguments")
    print(json.dumps(result,ensure_ascii=False))
    return 0


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    arguments(parser)
    try:
        command(parser.parse_args())
    except (OSError,ValueError,subprocess.SubprocessError) as error:
        print(str(error),file=sys.stderr)
        sys.exit(1)
