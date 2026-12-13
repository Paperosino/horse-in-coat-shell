#!/usr/bin/env python3
"""Run desktop source checks, optionally starting an extracted package in nested Hyprland."""
import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HARD = {"syntax", "syntax.duplicate-ids", "duplicated-name", "duplicate-enum-entries",
        "duplicate-property-binding"}


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def qml_checks():
    files = sorted(str(path.relative_to(ROOT)) for path in (ROOT / "shell").rglob("*.qml"))
    if not files:
        raise SystemExit("Missing QML sources")
    with tempfile.TemporaryDirectory() as tmp:
        report = Path(tmp) / "lint.json"
        # Quickshell supplies dynamic imports. Classify findings from JSON,
        # keeping syntax errors fatal even when type information is incomplete.
        proc = subprocess.run(["/usr/lib/qt6/bin/qmllint", "--ignore-settings",
                               "--json", report, *files], cwd=ROOT, timeout=180)
        if proc.returncode not in (0, 255) or not report.exists():
            raise SystemExit(f"qmllint failed ({proc.returncode})")
        rows = json.loads(report.read_text())["files"]
    if sorted(row["filename"] for row in rows) != files:
        raise SystemExit("Incomplete qmllint report")
    warnings = Counter()
    failed = False
    for row in rows:
        for entry in row["warnings"]:
            code = entry.get("id", "unknown")
            if entry["type"] in ("critical", "fatal", "error") or code in HARD:
                print(f"{row['filename']}:{entry.get('line')}: {entry['message']}", file=sys.stderr)
                failed = True
            elif entry["type"] == "warning":
                warnings[code] += 1
    print(f"QML: {len(rows)} files, advisory warnings by category: {dict(warnings)}", flush=True)
    if failed:
        raise SystemExit(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", type=Path)
    args = parser.parse_args()
    qml_checks()
    for path in sorted((ROOT / "shell/assets/hyprland").rglob("*.lua")):
        run("luac", "-p", path)
    for path in ("install.sh", "packaging/arch/PKGBUILD", "packaging/arch/hic-shell.install",
                 "distribution/bin/hics", "distribution/bin/hics-svc-reconcile", "distribution/bin/hics-shell", "distribution/bin/hics-doctor"):
        run("bash", "-n", path)
    run("node", "tests/test_desktop_wave.js")
    run(sys.executable, "-m", "unittest", *["tests.test_" + name for name in (
        "initcpio", "update_guard", "perf_baseline", "mode_bindings", "keyboard_state_bindings", "crash_environment", "system_installer",
        "arch_installer", "package_payload", "portal_packaging", "hics_hyprland_package",
        "shell_recovery", "config_materialize", "config_owner", "doctor_cli", "session_activation",
        "session_bootstrap", "desktop_wave2", "launcher_paths")])
    if args.package_root:
        run(sys.executable, "tests/integration_packaged_session_057.py",
            args.package_root.resolve(strict=True))


if __name__ == "__main__":
    main()
