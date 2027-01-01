#!/usr/bin/env python3
"""Compile selected native translation units against an isolated header tree.

Usage: python3 tests/audit_hyprland_port.py /path/to/extracted-package-root
The tree must contain matching Hyprland and companion library headers.  The
existing Ninja build supplies compiler flags only; neither it nor the host
headers are modified. A nonzero exit means at least one unit did not compile.
"""
import argparse
import json
import re
import shlex
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGETS = {
    "hics-render-dispatch": "native/render-dispatch/dispatch.cpp",
    "hics-bars": "native/hyprbars/main.cpp",
    "hics-capture": "native/capture/main.cpp",
    "hics-window-management": "native/window-management/main.cpp",
    "hics-motion": "native/motion/main.cpp",
    "spatialoverview": "third_party/phantomat/main.cpp",
}
HEADERS = ("hyprland", "hyprutils", "hyprgraphics", "hyprcursor", "aquamarine")


def syntax_command(command):
    """Remove object and dependency outputs so the existing build stays intact."""
    result = []
    args = iter(shlex.split(command))
    for arg in args:
        if arg in ("-o", "-MF", "-MT", "-MQ"):
            next(args)
        elif arg not in ("-MD", "-MMD", "-MP"):
            result.append(arg)
    return [*result, "-fsyntax-only", "-fmax-errors=5"]


def target_sources(commands, target):
    """Select this target's compilation commands, excluding dependencies."""
    selected = []
    for command in commands:
        args = shlex.split(command)
        if "-c" not in args or "-MT" not in args:
            continue
        output = args[args.index("-MT") + 1]
        if f"CMakeFiles/{target}.dir/" in output:
            selected.append((args[args.index("-c") + 1], command))
    return selected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="root with usr/include from matching packages")
    parser.add_argument("--build", type=Path, default=ROOT / "build", help="existing Ninja build directory")
    args = parser.parse_args()
    include = args.root.resolve() / "usr/include"
    build = args.build.resolve()
    # The source branch uses the installed headers as its baseline. Refuse to
    # compare against a build produced with a different compositor ABI.
    try:
        abi = json.loads((build / "native-version.json").read_text())["abiHash"]
        subprocess.run([sys.executable, str(ROOT / "distribution/check_headers.py"), abi],
                       check=True, stdout=subprocess.DEVNULL)
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(f"build and baseline headers do not match: {error}")
    mounts = ["bwrap", "--ro-bind", "/", "/", "--dev-bind", "/dev", "/dev", "--proc", "/proc"]
    for name in HEADERS:
        source = include / name
        if not source.is_dir():
            parser.error(f"missing matching headers: {source}")
        mounts += ["--ro-bind", str(source), f"/usr/include/{name}"]
    commands = subprocess.check_output(["ninja", "-C", str(build), "-t", "commands", *TARGETS], text=True).splitlines()
    failed = False
    # These are private methods hooked by the current native modules; a
    # translation unit can compile while its trampoline has the wrong ABI.
    for relative, method in (("render/ElementRenderer.hpp", "drawTex"),
                             ("managers/screenshare/ScreenshareManager.hpp", "onOutputCommit")):
        def declaration(base):
            contents = (base / "hyprland/src" / relative).read_text()
            match = re.search(r"\b" + method + r"\s*\(([^;{}]*)\)\s*;", contents)
            if not match:
                raise ValueError(f"{method} declaration missing in {base / relative}")
            return " ".join(match.group(1).split())
        current, candidate = declaration(Path("/usr/include")), declaration(include)
        if current != candidate:
            failed = True
            print(f"\n{method}: ABI CHANGED\n  current: {current}\n  candidate: {candidate}", flush=True)
    for target, source in TARGETS.items():
        matches = target_sources(commands, target)
        if not matches or not any(path.endswith("/" + source) for path, _ in matches):
            raise RuntimeError(f"Ninja compile command not found for {target}: {source}")
        for path, command in matches:
            result = subprocess.run([*mounts, "--chdir", str(build), "--", *syntax_command(command)],
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            print(f"\n{target} ({path}): {'SYNTAX PASS (ABI not proven)' if result.returncode == 0 else 'SYNTAX FAIL'}", flush=True)
            if result.stdout:
                print(result.stdout, flush=True)
            failed |= result.returncode != 0
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
