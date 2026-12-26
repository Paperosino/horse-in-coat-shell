#!/usr/bin/env python3
"""Run desktop source checks, optionally starting an extracted package in nested Hyprland."""
import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def verify_delivery(root):
    recipe = (ROOT/"packaging/arch/PKGBUILD").read_text()
    release = "-".join(re.search("^"+key+"=(.+)$",recipe,re.M)[1] for key in ("pkgver","pkgrel"))
    data = root/"usr/share/hics"
    if (data/"shell/assets/package-version").read_text().strip() != release:
        raise SystemExit("Stale shell health marker")
    files = {
        "distribution/bin/hics-update-guard":"usr/bin/hics-update-guard",
        "distribution/bin/hics-svc-reconcile":"usr/bin/hics-svc-reconcile",
        "distribution/hics-services.tsv":"usr/share/hics/hics-services.tsv",
        "distribution/systemd/system/hics-update-guard.service":"usr/lib/systemd/system/hics-update-guard.service",
    }
    for source in (ROOT/"shell").rglob("*"):
        relative = source.relative_to(ROOT)
        if relative.parts[1] not in ("plugin","extras") and (source.suffix in (".qml",".js",".lua",".py") or
                (relative.parts[1:3] == ("assets","sounds") and source.is_file())):
            files[relative] = Path("usr/share/hics")/relative
    for source in (ROOT/"distribution/initcpio").rglob("*"):
        if source.is_file():
            files[source.relative_to(ROOT)] = Path("etc")/source.relative_to(ROOT/"distribution")
    for source,destination in files.items():
        if (ROOT/source).read_bytes() != (root/destination).read_bytes():
            raise SystemExit(f"Stale package payload: {destination}")
    for line in (data/"hics-services.tsv").read_text().splitlines():
        _,scope,_,unit,_ = line.split("\t")
        folder = "system" if scope == "system" else "user"
        if not (root/"usr/lib/systemd"/folder/unit).is_file():
            raise SystemExit(f"Missing activation unit: {unit}")
    link = root/"usr/lib/systemd/system/graphical.target.wants/hics-update-guard.service"
    if not link.is_symlink() or link.readlink() != Path("../hics-update-guard.service"):
        raise SystemExit("Missing boot guard dependency")
    print("PASS: release, systemd, guard and initcpio payload",flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package-root", type=Path)
    args = parser.parse_args()
    run(sys.executable, "tests/qml_lint.py")
    run(sys.executable, "tests/desktop_contracts.py")
    for path in sorted((ROOT / "shell/assets/hyprland").rglob("*.lua")):
        run("luac", "-p", path)
    for path in ("install.sh", "packaging/arch/PKGBUILD", "packaging/arch/hic-shell.install",
                 "distribution/bin/hics", "distribution/bin/hics-svc-reconcile", "distribution/bin/hics-shell", "distribution/bin/hics-doctor"):
        run("bash", "-n", path)
    run("node", "tests/test_desktop_wave.js")
    run(sys.executable, "-m", "unittest", *["tests.test_" + name for name in (
        "healing_links", "self_healing", "safe_repairs", "issue_repair", "display_profiles", "desktop_contracts", "initcpio", "update_guard", "perf_baseline", "mode_bindings", "keyboard_state_bindings", "crash_environment", "system_installer",
        "arch_installer", "package_payload", "portal_packaging", "hics_hyprland_package",
        "shell_recovery", "configuration_watcher", "hypr_import", "cast_privacy", "palette_bridge", "stage", "lens", "config_materialize", "config_owner", "doctor_cli", "session_activation",
        "session_bootstrap", "desktop_wave2", "recording_space", "sound_themes", "launcher_paths")])
    if args.package_root:
        root = args.package_root.resolve(strict=True)
        verify_delivery(root)
        subprocess.run([sys.executable,"tests/integration_workbench.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_settings_news.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_shortcut_list.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_installer_sounds.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_feedback.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_tour_camera.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_manifest_slots.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_radio.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        subprocess.run([sys.executable,"tests/integration_plain.py"],cwd=ROOT,check=True,
                       env=dict(os.environ,HICS_TEST_DATA=str(root/"usr/share/hics")))
        run(sys.executable, "tests/integration_packaged_session_057.py",root)


if __name__ == "__main__":
    main()
