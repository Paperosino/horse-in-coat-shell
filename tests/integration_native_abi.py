"""Load the full native stack into a candidate Hyprland on PATH, never the host."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

from integration_support import require_wayland_session

require_wayland_session()
root = Path(__file__).resolve().parents[1]
native = Path(os.environ.get("HICS_TEST_NATIVE_DIR", root / "build")).resolve()
version = json.loads(subprocess.check_output(["Hyprland", "--version-json"]))
assert version["abiHash"] and version["abiHash"] == json.loads((native / "native-version.json").read_text())["abiHash"]
with tempfile.TemporaryDirectory(prefix="hics-native-abi-") as directory:
    base = Path(directory)
    config = base / "test.lua"
    config.write_text('hl.monitor({output="WAYLAND-1",mode="1280x900@60",position="0x0",scale=1})\n' +
                      ''.join('hl.plugin.load(' + json.dumps(str(native / name)) + ')\n'
                              for name in ('hics-window-management.so', 'hics-bars.so')))
    env = dict(os.environ, AQ_BACKEND="wayland")
    for key in ("CONFIG", "STATE", "CACHE", "DATA"):
        env["XDG_" + key + "_HOME"] = str(base / key)
    env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
    process = subprocess.Popen(["Hyprland", "--config", config], env=env, stdout=subprocess.DEVNULL)
    try:
        until = time.monotonic() + 10
        while time.monotonic() < until and process.poll() is None:
            rows = json.loads(subprocess.check_output(["hyprctl", "instances", "-j"], timeout=3))
            instance = next((row for row in rows if row["pid"] == process.pid), None)
            if instance:
                break
            time.sleep(.05)
        else:
            raise RuntimeError("No nested compositor")
        def ctl(*args):
            return subprocess.check_output(["hyprctl", "-i", instance["instance"], *args], text=True, timeout=8).strip()

        for name in ("hics-capture.so", "hics-motion.so", "libspatialoverview.so"):
            path = native / name
            if not path.exists() and name == "libspatialoverview.so":
                path = native / "third_party/phantomat" / name
            result = ctl("plugin", "load", str(path))
            assert result == "ok", (name, result)
        for iteration in range(2):
            errors = ctl("configerrors")
            assert not errors, errors
            plugins = json.loads(ctl("-j", "plugin", "list"))
            assert len(plugins) == 5, plugins
            assert ctl("repl", "return type(hl.plugin.hics_windows.relation)") == "function"
            if not iteration:
                assert ctl("reload") == "ok"
        print("PASS: plugin load and reload", version["abiHash"], [p["name"] for p in plugins])
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=8)
