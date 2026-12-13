"""Read-only ownership report for the hics paths managed by session_bootstrap."""
import json
import os
from pathlib import Path
import shutil
import subprocess

from i18n import _


def roots():
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home()/".config"))
    state = Path(os.environ.get("XDG_STATE_HOME", Path.home()/".local/state"))
    data = Path(os.environ.get("HICS_DATA_DIR") or os.environ.get("HYPRSTACK_DATA_DIR") or "/usr/share/hics")
    return config/"hics", state/"hics", data


def defaults(config, data):
    directory = data/"defaults/hics"
    if directory.is_dir():
        for src in sorted(directory.iterdir()):
            if src.is_file():
                yield config/src.name, src
    shipped = data/"shell/assets/hyprland/config"
    for base in (config/"hypr", config.parent/"hypr"):
        if base == config.parent/"hypr":
            entry = base/"hyprland.lua"
            if not entry.is_file() or entry.stat().st_size > 1048576:
                continue
            text = entry.read_bytes()
            if not all(marker in text for marker in (b"hics_shortcuts", b'require("hypr-user")', b'require("hyprland.execs")')):
                continue
        for src in (shipped/"hyprland.lua", shipped/"variables.lua", *sorted((shipped/"utils").glob("*.lua"))):
            if src.is_file():
                yield base/src.relative_to(shipped), src
        yield base/"scheme/current.lua", None


def classify(path, config, state, data, seeds):
    target = path.resolve()
    row = dict(path=str(path), target=str(target), exists=path.exists(), owner="unmanaged")
    if target.is_relative_to(data.resolve()):
        row.update(owner="hics", edit=str(config))
    elif target.is_relative_to((config/"user_edits").resolve()):
        row.update(owner="overlay", edit=str(path))
    elif target in seeds:
        source = seeds[target]
        overlay = config/"user_edits"/target.name
        if target.parent == config.resolve() and overlay.is_file() and not overlay.is_symlink():
            row.update(owner="overlay", edit=str(overlay))
            return row
        if source is None:
            row.update(owner="generated", edit="hics scheme")
        elif not path.exists():
            row.update(owner="seed", source=str(source), edit=str(path))
        elif path.is_file() and path.stat().st_size <= 1048576 and source.stat().st_size <= 1048576:
            current, shipped = path.read_bytes(), source.read_bytes()
            row.update(owner="seed" if current == shipped else "forked", source=str(source), edit=str(path))
            if target.parent == config.resolve() and target.suffix in (".json", ".lua"):
                # Share the materializer's hash validation and three-way merge.
                # Never rewrite a stale manifest from this read-only command.
                from config_materialize import plan
                try:
                    _, entries = plan(config, state/"materialized", data/"defaults/hics", target.name)
                    _, action, _, _, _, previous, _ = entries[0]
                except (ValueError, OSError, RecursionError):
                    row["baseStatus"] = "unavailable"
                else:
                    if previous is not None:
                        row.update(baseStatus="current" if previous == shipped else "outdated",
                                   nextAction=action)
                        if current == previous:
                            row["owner"] = "seed"
    elif target.is_relative_to(config.resolve()):
        row.update(owner="user-override", edit=str(path))
    elif target.is_relative_to(state.resolve()):
        row.update(owner="state", edit=str(config))
    elif target.is_relative_to(Path.home().resolve()):
        row.update(owner="user", edit=str(path))
    elif path.exists() and shutil.which("pacman"):
        package = subprocess.run(["pacman","-Qoq","--",str(path)], text=True, stdout=subprocess.PIPE,
                                 stderr=subprocess.DEVNULL, timeout=3)
        if not package.returncode:
            row.update(owner="package", package=package.stdout.strip())
    return row


def command(args):
    config, state, data = roots()
    # Follow directory aliases from the branding migration, but never equate
    # a symlinked configuration file with the packaged seed it points at.
    seeds = {p.parent.resolve()/p.name: src for p,src in defaults(config,data)}
    paths = [Path(s).expanduser().absolute() for s in args.paths]
    if args.map:
        paths.extend([config,state,data,*seeds])
    if not paths or len(paths) > 128:
        raise ValueError(_("Specify one to 128 paths or --map"))
    rows = [classify(p,config,state,data,seeds) for p in dict.fromkeys(paths)]
    if args.json:
        print(json.dumps(rows,ensure_ascii=False,indent=2))
    else:
        if args.map:
            print("| Path | Owner | Edit |\n|---|---|---|")
        for row in rows:
            fields = [row["path"],row["owner"] + (" ("+row["package"]+")" if "package" in row else ""),row.get("edit","—")]
            if "baseStatus" in row:
                fields[1] += " (" + ", ".join(filter(None, [row["baseStatus"], row.get("nextAction")])) + ")"
            if args.map:
                print("| " + " | ".join(f.replace("|",r"\|").replace("\n"," ") for f in fields) + " |")
            else:
                print("  ".join(fields))
    return 0
