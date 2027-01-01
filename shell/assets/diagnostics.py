#!/usr/bin/env python3
"""Read-only checks for a Hyprstack desktop installation."""
from __future__ import annotations
import argparse
import hashlib
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from i18n import _, configure_argparse, language
from feature_common import STATE, atomic_json, read_json


def capture(command):
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=10)
        return result.stdout.strip() if result.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        return None


def boot_checks(etc=Path("/etc")):
    """Inspect static mkinitcpio settings without sourcing administrator scripts."""
    base = etc / "mkinitcpio.conf"
    if not base.exists():
        return []
    hooks, modules = [], []
    files = [base, *sorted((etc/"mkinitcpio.conf.d").glob("*.conf"))]
    try:
        if len(files) > 64:
            raise ValueError
        for path in files:
            if not path.is_file() or path.stat().st_size > 131072:
                raise ValueError
            for raw in path.read_text().splitlines():
                line = raw.partition("#")[0].strip()
                if not re.match(r"^(HOOKS|MODULES)\s*\+?=", line):
                    continue
                # CachyOS chwd removes generic KMS when installing NVIDIA.
                if line == "HOOKS=(${HOOKS[@]/kms/})":
                    hooks[:] = [name for name in hooks if name != "kms"]
                    continue
                match = re.fullmatch(r"(HOOKS|MODULES)(\+?)=\(([a-zA-Z0-9_. /\t-]*)\)", line)
                if not match:
                    raise ValueError
                dest = hooks if match[1] == "HOOKS" else modules
                if not match[2]:
                    dest.clear()
                dest.extend(match[3].split())
        if not hooks:
            raise ValueError
    except (OSError, ValueError):
        return [dict(check="initramfs configuration", ok=False, optional=True,
                     value="unknown", remedy=_("Review mkinitcpio configuration and drop-ins manually"))]
    layout = "sd-vconsole" if "systemd" in hooks else "keymap"
    early = hooks[:hooks.index("plymouth")] if "plymouth" in hooks else hooks
    rows = [dict(check="initramfs console layout", optional=True,
                 ok=layout in early and (etc/"vconsole.conf").is_file(),
                 value=layout if layout in early else "missing or late",
                 remedy=_("Check vconsole.conf and load the keyboard layout before Plymouth"))]
    if "nvidia" in modules or "nvidia_drm" in modules:
        rows.append(dict(check="initramfs graphics modules", optional=True,
                         ok="nouveau" not in modules,
                         value="NVIDIA + nouveau" if "nouveau" in modules else "NVIDIA",
                         remedy=_("Review explicitly configured graphics drivers before rebuilding initramfs")))
    return rows


def checks():
    home = Path.home()
    data = Path(os.environ.get("HYPRSTACK_DATA_DIR", Path(os.environ.get("XDG_DATA_HOME", home / ".local/share")) / "hics"))
    version_text = capture(["Hyprland", "--version-json"])
    try: version = json.loads(version_text or "{}")
    except ValueError: version = {}
    if not isinstance(version, dict): version = {}
    result = [{"check": "Hyprland 0.57.2", "ok": version.get("version") == "0.57.2", "value": version.get("version", "missing")}]
    qs = capture([os.environ.get("HYPRSTACK_QS", "qs"), "--version"]) or ""
    match = re.search(r"Quickshell (\d+)\.(\d+)\.(\d+)", qs)
    result.append({"check": "Quickshell >= 0.3.1", "ok": bool(match and tuple(map(int, match.groups())) >= (0, 3, 1)), "value": qs or "missing"})
    for name in ("kitty", "wl-paste", "cliphist", "wpctl", "xdg-open"):
        result.append({"check": name, "ok": bool(shutil.which(name)), "value": shutil.which(name) or "missing"})
    for name in ("shell/shell.qml", "qml/Hyprstack/qmldir", "qml/M3Shapes/qmldir", "native/hics-bars.so"):
        result.append({"check": name, "ok": (data / name).is_file(), "value": str(data / name)})
    pam = os.environ.get("HYPRSTACK_PAM_SERVICE", "hyprlock")
    result.append({"check": "PAM lock service", "ok": bool(re.fullmatch(r"[A-Za-z0-9_.-]+", pam) and Path("/etc/pam.d", pam).is_file()), "value": pam})
    try:
        native = json.loads((data / "native/native-version.json").read_text())
    except (OSError, ValueError): native = {}
    if not isinstance(native, dict): native = {}
    result.append({"check": "Native plugin ABI", "ok": bool(version.get("abiHash") and native.get("abiHash") == version["abiHash"]), "value": native.get("abiHash", "missing")})
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        text = capture(["hyprctl", "-j", "version"])
        try: running = json.loads(text or "{}")
        except ValueError: running = {}
        if not isinstance(running, dict): running = {}
        result.append({"check": "Installed/running Hyprland ABI", "ok": bool(version.get("abiHash") and running.get("abiHash") == version["abiHash"]), "value": running.get("abiHash", "missing")})
        errors = capture(["hyprctl", "configerrors"])
        result.append({"check": "Hyprland configuration", "ok": errors in ("", "ok"), "value": errors or ""})
    for name in ("native/hics-motion.so", "native/hics-capture.so", "native/hics-window-management.so", "native/libhics-render-dispatch.so",
                 "native/libspatialoverview.so", "shell/assets/ocr.py", "shell/assets/hyprland/layouts.lua",
                 "qml/Hyprstack/lib/libhyprstack-core.so", "qml/Hyprstack/lib/libhyprstack-services.so"):
        path = data/name
        result.append(dict(check=name, ok=path.is_file() and path.stat().st_size > 0, value=str(path)))
    for name in ("wl-copy", "grim", "slurp", "tesseract", "hyprsunset", "wf-recorder", "qalc", "pig-stump"):
        path = shutil.which(name)
        result.append(dict(check=name, ok=bool(path), value=path or "missing", optional=name=="pig-stump",
                           remedy=_("Install the missing program") + " (" + name + ")"))
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        for name,query in (("Active outputs","monitors"),("Keyboard layouts","devices")):
            try:
                payload = json.loads(capture(["hyprctl","-j",query]) or "null")
            except ValueError:
                payload = None
            if query == "devices" and isinstance(payload,dict):
                payload = payload.get("keyboards")
            field = "active_keymap" if query == "devices" else "name"
            count = sum(bool(v.get(field)) for v in payload if isinstance(v,dict)) if isinstance(payload,list) else 0
            result.append(dict(check=name,ok=count > 0,value=str(count),optional=True,
                               remedy=_("Check connected devices in Settings")))
    if (data/"hics-services.tsv").is_file():
        tool = data.parent.parent/"bin/hics-svc-reconcile"
        checked = capture([str(tool), "--check"])
        result.append(dict(check="Service activation markers", optional=True, ok=checked == "",
                           value="complete" if checked == "" else "incomplete",
                           remedy=_("Run hics-svc-reconcile --check to inspect pending units")))
    result.extend(boot_checks())
    return result


def arguments(parser):
    parser.add_argument("--json", action="store_true")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("-n", "--check", action="store_true")
    mode.add_argument("--report", nargs="?", const="")
    mode.add_argument("--dismiss", metavar="NAME")
    mode.add_argument("--restore", action="store_true")


def fingerprint(row):
    parts = [language(), row["status"], row["detail"], row["remedy"]]
    return hashlib.sha256(json.dumps([" ".join(str(p).split()) for p in parts]).encode()).hexdigest()


def run_checks(args):
    path = STATE/"doctor-dismissed.json"
    ignored = read_json(path) if path.is_file() and path.stat().st_size <= 65536 else {}
    if args.restore:
        path.unlink(missing_ok=True)
        ignored = {}
    rows = checks()
    for row in rows:
        status = "ok" if row["ok"] else "warning" if row.get("optional") else "error"
        remedy = row.pop("remedy", _("Verify the hics installation and session"))
        row.update(name=row["check"], status=status, detail=str(row["value"]), remedy="" if row["ok"] else remedy)
    if args.dismiss is not None:
        match = next((r for r in rows if r["name"] == args.dismiss and r["status"] == "warning"),None)
        if not match:
            raise ValueError(_("Only a current warning can be dismissed"))
        ignored[match["name"]] = fingerprint(match)
        atomic_json(path, ignored, private=True)
    for row in rows:
        row["dismissed"] = row["status"] == "warning" and ignored.get(row["name"]) == fingerprint(row)
    if args.report is not None:
        # No journal, environment dump, screen contents or raw compositor errors.
        report = Path(args.report or datetime.now().strftime("hics-report-%Y%m%d-%H%M%S.txt"))
        fd = os.open(report, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(fd,"w") as stream:
            for row in rows:
                print(row["status"],row["name"],row["remedy"],file=stream)
        if not args.json: print(report)
    if args.json:
        print(json.dumps(rows, ensure_ascii=False, indent=2))
    else:
        for row in rows:
            if not args.check and (row["ok"] or row["dismissed"]): continue
            print(row["status"].upper(), _(row["name"]), row["detail"], row["remedy"])
    return int(any(row["status"] == "error" for row in rows))


def main():
    configure_argparse()
    parser = argparse.ArgumentParser(description=_("Check the hics installation"))
    arguments(parser)
    try:
        return run_checks(parser.parse_args())
    except (OSError, ValueError) as error:
        print("hics-doctor: " + str(error),file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
