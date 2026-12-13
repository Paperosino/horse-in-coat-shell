"""Import literal Hyprlang settings into the last hics user override."""

import fcntl
import json
import re
from pathlib import Path


# Only known options of the pinned compositor. Never interpolate source text.
FIELDS = {
    "general.gaps_workspaces": (0, 256, "workspaceGaps"),
    "decoration.blur.xray": (None, None, "blurXray"),
    "decoration.blur.special": (None, None, "blurSpecialWs"),
    "decoration.blur.popups": (None, None, "blurPopups"),
    "decoration.blur.input_methods": (None, None, "blurInputMethods"),
    "decoration.shadow.render_power": (1, 4, "shadowRenderPower"),
    "input.touchpad.disable_while_typing": (None, None, "touchpadDisableTyping"),
    "input.numlock_by_default": (None, None, None),
    "input.follow_mouse": (0, 3, None),
    "misc.middle_click_paste": (None, None, None),
    "misc.animate_manual_resizes": (None, None, None),
    "misc.animate_mouse_windowdragging": (None, None, None),
    "general.gaps_in": (0, 128, "windowGapsIn"),
    "general.gaps_out": (0, 128, "windowGapsOut"),
    "general.border_size": (0, 32, "windowBorderSize"),
    "decoration.rounding": (0, 128, "windowRounding"),
    "decoration.blur.enabled": (None, None, "blurEnabled"),
    "decoration.blur.size": (1, 40, "blurSize"),
    "decoration.blur.passes": (1, 8, "blurPasses"),
    "decoration.shadow.enabled": (None, None, "shadowEnabled"),
    "decoration.shadow.range": (0, 128, "shadowRange"),
    "input.repeat_rate": (1, 100, None),
    "input.repeat_delay": (100, 2000, None),
    "input.touchpad.natural_scroll": (None, None, None),
}
BOOL = {"true": True, "yes": True, "on": True, "1": True,
        "false": False, "no": False, "off": False, "0": False}


def parse(data):
    path, values, ignored, conflicts = [], {}, [], set()
    for number, line in enumerate(data.decode("utf-8-sig").splitlines(), 1):
        line = line.partition("#")[0].strip()
        if not line:
            continue
        if line == "}" and path:
            path.pop()
            continue
        group = re.fullmatch(r"([a-zA-Z_][\w-]*)\s*\{", line)
        if group and len(path) < 8:
            path.append(group[1])
            continue
        if "{" in line or "}" in line:
            raise ValueError(f"Unsupported section syntax at line {number}")
        name, sep, raw = line.partition("=")
        key = ".".join([*path, name.strip().replace(":", ".")])
        if not sep or key not in FIELDS:
            ignored.append(number)
            continue
        low, high, _ = FIELDS[key]
        raw = raw.strip().lower()
        if low is None and raw in BOOL:
            value = BOOL[raw]
        elif low is not None and re.fullmatch("[0-9]{1,5}", raw) and low <= int(raw) <= high:
            value = int(raw)
        else:
            raise ValueError(f"Invalid {key} at line {number}")
        if key in values and values[key] != value:
            conflicts.add(key)
        values[key] = value
    if path:
        raise ValueError("Unclosed configuration section")
    return values, ignored, conflicts


def render(values):
    tree = {}
    for key, value in sorted(values.items()):
        node = tree
        *parts, leaf = key.split(".")
        for part in parts:
            node = node.setdefault(part, {})
        node[leaf] = value

    def table(node, indent="    "):
        for key, value in node.items():
            if isinstance(value, dict):
                yield indent + key + " = {"
                yield from table(value, indent + "    ")
                yield indent + "},"
            else:
                yield indent + key + " = " + json.dumps(value) + ","

    return ("\n-- hics import-hyprland\nhl.config({\n" + "\n".join(table(tree)) + "\n})\n").encode()


def existing(config, current, keys):
    # Conservatively flag explicit assignments, including nested Lua tables.
    # These files are data for conflict detection, never evaluated.
    from config_materialize import read
    sources = [current or b""]
    for name in ("keyboard.lua", "system.lua", "rules.lua", "hypr-vars.lua", "hypr-user.lua"):
        sources.append(read(config/name) or b"")
    text = "\n".join(re.sub(r"--[^\n]*", "", s.decode()) for s in sources)
    for key in keys:
        candidates = [key.split(".")[-1], key.replace(".", ":"), FIELDS[key][2]]
        for field in filter(None, candidates):
            if re.search(r"(?<!\w)" + re.escape(field) + r"""(?:["']\s*\])?\s*=(?!=)""", text):
                yield key
                break


def execute(config, state, source=None, only=(), apply=None, prefer=()):
    from config_materialize import digest, read, replace, validate
    target = config/"local.lua"
    previous = read(target)
    backup = state/"hypr-import-last.json"
    record = read(backup)
    report = {"target": str(target), "backup": str(backup), "preview": apply is None}
    if source is None:
        if not record:
            raise ValueError("No import to undo")
        saved = json.loads(record)
        if previous is None or digest(previous) != saved["after"]:
            raise ValueError("local.lua has changed since import. Undo cancelled")
        result = saved["before"].encode() if saved["before"] is not None else None
        report["action"] = "undo"
    else:
        raw = read(source)
        if raw is None:
            raise ValueError("Source configuration not found")
        values, ignored, conflicts = parse(raw)
        if only:
            missing = set(only) - values.keys()
            if missing:
                raise ValueError("Missing options: " + ", ".join(sorted(missing)))
            values = {key: values[key] for key in only}
        ambiguous = conflicts.intersection(values)
        local = set(existing(config, previous, values)) - ambiguous
        if set(prefer) - local:
            raise ValueError("Only explicit local conflicts may be overridden. Preview again.")
        conflicts.update(local - set(prefer))
        report.update(local={key: values[key] for key in sorted(local)}, ambiguous=sorted(ambiguous),
                      overrides=sorted(set(prefer)))
        accepted = {k: v for k, v in values.items() if k not in conflicts}
        report.update(action="import", settings=accepted, skippedLines=ignored,
                      conflicts=sorted(conflicts.intersection(values)), sourceHash=digest(raw))
        if not accepted:
            if apply is not None:
                raise ValueError("No conflict-free settings to import")
            return report
        entry = read(config/"hypr-user.lua") or b""
        if b"local.lua" not in entry:
            raise ValueError("This profile does not reference local.lua in hypr-user.lua")
        # Also bind consent to changes made outside local.lua.
        report["profileHash"] = digest(json.dumps([
            digest(read(config/name) or b"") for name in
            ("keyboard.lua", "system.lua", "rules.lua", "hypr-vars.lua", "hypr-user.lua")
        ]).encode())
        result = (previous or b"") + render(accepted)
        pending = json.dumps({"before": previous.decode() if previous is not None else None,
                              "after": digest(result)}, ensure_ascii=False).encode()
        validate(backup.name, pending)
    if result is not None:
        validate(target.name, result)
    fingerprint = [{**report, "preview": True}, digest(previous) if previous is not None else None,
                   digest(result) if result is not None else None, digest(record) if record else None]
    token = digest(json.dumps(fingerprint, sort_keys=True).encode())
    if apply is None:
        report["token"] = token
        return report
    if apply != token:
        raise ValueError("Preview changed. Review the plan again")
    if source is not None:
        replace(backup, pending, record)
    try:
        if result is None:
            if read(target) != previous:
                raise ValueError("local.lua changed during undo")
            target.unlink()
        else:
            replace(target, result, previous)
    except Exception:
        if source is not None:
            if record is None:
                backup.unlink()
            else:
                replace(backup, record, pending)
        raise
    if source is None:
        backup.unlink()
    return report


def register(sub):
    cli = sub.add_parser("import-hyprland", help="Preview a Hyprland .conf import or undo the last import")
    mode = cli.add_mutually_exclusive_group(required=True)
    mode.add_argument("file", type=Path, nargs="?")
    mode.add_argument("--undo", action="store_true")
    cli.add_argument("--only", action="append", choices=sorted(FIELDS), default=[])
    cli.add_argument("--prefer-import", action="append", choices=sorted(FIELDS), default=[],
                     help="Explicitly override this conflicting setting in local.lua")
    cli.add_argument("--apply", metavar="PREVIEW_TOKEN")


def command(args):
    if args.undo and (args.only or args.prefer_import):
        raise ValueError("Import options require a source file")
    from config_owner import roots
    config, state, _ = roots()
    if args.apply is None:
        report = execute(config, state, args.file, args.only, prefer=args.prefer_import)
    else:
        directory = state/"materialized"
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        with (directory/"lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            report = execute(config, state, args.file, args.only, args.apply, args.prefer_import)
    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0 if "token" in report or not report["preview"] else 1

if __name__ == "__main__":
    import argparse
    import subprocess
    import sys

    parser = argparse.ArgumentParser()
    register(parser.add_subparsers())
    try:
        # The settings sheet needs the conflict list even for an empty plan.
        command(parser.parse_args(["import-hyprland", *sys.argv[1:]]))
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(json.dumps({"error": str(error)}))
        sys.exit(1)
