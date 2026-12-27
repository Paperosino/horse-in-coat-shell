"""Exercise the area picker's real clipboard process without touching the user's clipboard."""
from pathlib import Path
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("HICS_TEST_DATA", "/usr/share/hics"))
picker = (ROOT / "shell/modules/areapicker/AreaPicker.qml").read_text()
delivery = picker[picker.index("    Process {\n        id: clipboardCopy"):
                  picker.index("    Process {\n        id: recognition")]
start = picker[picker.index("            clipboardCopy.imagePath = path;"):
               picker.index("        Variants {")]
with tempfile.TemporaryDirectory() as directory:
    base = Path(directory)
    source = base / "тест 1.png"
    source.write_bytes(b"\x89PNG\r\n\x1a\n" + b"fixture")
    # Exercise the helper's real wl-copy exit status and JSON protocol.
    copy = base / "wl-copy"
    copy.write_text('#!/bin/sh\ncat >/dev/null\nexit "$COPY_STATUS"\n')
    copy.chmod(0o700)
    qml = """import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: harness
    property string imageHelper: %s
    property string path: %s
    property bool clipboardOnly: Quickshell.env("ONLY") === "1"
    property string lastError
    property int captures: 0
    property int launches: 0
    function screenshotTaken(): void { captures++; }
    function execDetached(args): bool {
        if (args[0] === "pig-stump" && args[1] === "-f" && args[2] === path)
            launches++;
        if (args[0] === "notify-send") {
            console.log("DELIVERY", JSON.stringify([captures, launches, args[args.length-1], lastError]));
            Qt.quit();
        }
        return true;
    }
    Component.onCompleted: {
""" % (json.dumps(str(ROOT / "shell/assets/notification_tools.py")), json.dumps(str(source)))
    body = (start + delivery).replace("Notifs.", "harness.").replace("CUtils.", "harness.")
    body = body.replace("Tr.tr(", "(").replace("Paths.home", "harness.path")
    (base / "shell.qml").write_text(qml + body + "\n}")
    for only in (0, 1):
        for error in (0, 1):
            env = dict(os.environ, HOME=directory, XDG_RUNTIME_DIR=directory,
                       QT_QPA_PLATFORM="offscreen", LD_LIBRARY_PATH=str(DATA / "qs/lib"),
                       PATH=directory + os.pathsep + os.environ["PATH"], COPY_STATUS=str(error), ONLY=str(only))
            result = subprocess.run([DATA / "qs/bin/hics-qs", "-p", directory], env=env,
                                    capture_output=True, text=True, timeout=6)
            output = result.stdout + result.stderr
            assert result.returncode == 0 and output.count("DELIVERY ") == 1, output[-1500:]
            captures, launches, message, problem = json.loads(output.split("DELIVERY ")[1].splitlines()[0])
            assert (captures, launches) == (1, 1 - only), output
            assert bool(problem) == bool(error), output
            assert ("Screenshot copied to clipboard" in message) == (error == 0), output
            assert ("Unable to copy" in message) == bool(error), output
print("PASS: screen captures open once regardless of clipboard status, respecting clipboard-only mode")
