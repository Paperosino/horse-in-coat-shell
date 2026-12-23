#!/usr/bin/env python3
"""Check both hics platform themes against the running session's SNI watcher."""
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
themes = Path(os.environ.get("HICS_TEST_THEMES", ROOT / "build/qt-themes"))


def bus(*args):
    return subprocess.check_output(["busctl", "--user", *args], text=True, timeout=2)


def click_probe(app):
    deadline = time.monotonic() + 6
    while app.poll() is None and time.monotonic() < deadline:
        items = json.loads(bus("--json=short", "get-property", "org.kde.StatusNotifierWatcher",
                               "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher",
                               "RegisteredStatusNotifierItems"))["data"]
        for item in items:
            service = item.split("/")[0]
            if not service.startswith(":"):
                continue
            try:
                owner = bus("call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                            "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", service)
            except subprocess.CalledProcessError:
                continue  # Item disappeared between enumeration and lookup.
            if int(owner.split()[1]) != app.pid:
                continue
            menu = ("call", service, "/MenuBar", "com.canonical.dbusmenu")
            layout = bus(*menu, "GetLayout", "iias", "0", "2", "0")
            action = re.search(r'\(ia\{sv\}av\) (\d+) \d+ .*"HICS tray probe"', layout)
            if action:
                bus(*menu, "Event", "isvu", action[1], "clicked", "i", "0", "0")
                return
        time.sleep(.1)
    raise AssertionError(f"Tray action unavailable, probe status {app.poll()}")


with tempfile.TemporaryDirectory() as directory:
    for major in (5, 6):
        plugins = themes / f"qt{major}"
        assert (plugins / f"platformthemes/libhics-qt{major}-theme.so").exists()
        flags = subprocess.check_output(["pkg-config", "--cflags", "--libs", f"Qt{major}Widgets"], text=True)
        binary = Path(directory) / f"tray{major}"
        subprocess.run(["c++", "-fPIC", ROOT / "tests/fixtures/qt-tray-probe.cpp",
                        "-o", binary, *shlex.split(flags)], check=True)
        for platform in ("wayland", "xcb"):
            env = dict(os.environ, QT_QPA_PLATFORMTHEME="hics", QT_PLUGIN_PATH=str(plugins), QT_QPA_PLATFORM=platform)
            with subprocess.Popen([binary], env=env) as app:
                try:
                    click_probe(app)
                    assert app.wait(timeout=3) == 0
                finally:
                    if app.poll() is None:
                        app.terminate()
            print(f"PASS Qt {major} ({platform}) tray registration and menu activation")
