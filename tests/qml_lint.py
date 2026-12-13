"""Run Qt's linter against the same qs module tree and native types as hics."""
from collections import defaultdict
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
QT = Path("/usr/lib/qt6")


def quickshell_types(source, dest):
    """Resolve the pinned runtime's reexports and opaque cross-module references.

    Work on tooling files only. Do not load plugins, change the package, or
    filter diagnostics. Qt's registrar emits opaque stubs for foreign types.
    """
    for f in source.rglob("*"):
        if f.name != "qmldir" and f.suffix not in (".qmltypes", ".qml", ".js", ".mjs"):
            continue
        target = dest / f.relative_to(source)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(f.read_bytes())

    # Hyprland is an empty module that imports its four private modules.
    # qmllint cannot see those exports through the empty Module {}.
    hypr = dest / "Hyprland"
    bodies = []
    for line in (hypr / "qmldir").read_text().splitlines():
        if line.startswith("import Quickshell.Hyprland._"):
            module = line.split()[1]
            file = next((hypr / module.split(".")[-1]).glob("*.qmltypes"))
            body = file.read_text().split("Module {", 1)[1].rsplit("}", 1)[0]
            bodies.append(body.replace(module + "/", "Quickshell.Hyprland/"))
    if not bodies:
        raise ValueError("Missing Quickshell.Hyprland reexports")
    (hypr / "qmldir").write_text("module Quickshell.Hyprland\ndepends QtQuick\ndepends Quickshell\ntypeinfo types.qmltypes\n")
    (hypr / "types.qmltypes").write_text("import QtQuick.tooling 1.2\nModule {\n" + "".join(bodies) + "}\n")

    core = next(dest.glob("*.qmltypes")).read_text()

    def foreign_type(name):
        component = next(part for part in core.split("    Component {")
                         if f'\n        name: "{name}"' in part).split("\n    }")[0]
        if name in ("Edges", "PopupAdjustment"):
            # core/types.hpp and popupanchor.hpp declare Q_DECLARE_FLAGS(Flags, Enum).
            component = component.replace('name: "Enum"', 'name: "Flags"; alias: "Enum"; isFlag: true')
        # Make the C++ definition visible without exporting a second QML type.
        return "    Component {" + re.sub(r"        (exports|exportMetaObjectRevisions): .*\n", "", component) + "\n    }\n"

    for f in dest.rglob("*.qmltypes"):
        text = f.read_text()
        text = re.sub(r'Component \{ isTypeOpaque: true; name: "(QuickshellScreenInfo|UntypedObjectModel|PopupAnchor)"; accessSemantics: "value" \}', '', text)
        names = defaultdict(set)
        for name in re.findall(r'^        name: "([^"]+)"', text, re.M):
            names[name.split("::")[-1]].add(name)
        for short, full in names.items():
            if len(full) == 1 and short not in full:
                text = text.replace(f'type: "{short}"', f'type: "{next(iter(full))}"')
                text = text.replace(f'type: "{short}::', f'type: "{next(iter(full))}::')
        if f.parent == dest / "_Window":
            # src/wayland/init.cpp registers WaylandPanelInterface as PanelWindow.
            text = text.replace('exports: ["Quickshell._Window/PanelWindow 0.0"]\n        isCreatable: false',
                                'exports: ["Quickshell._Window/PanelWindow 0.0"]\n        isCreatable: true')
            text = text.rstrip()[:-1] + "".join(map(foreign_type, ("PopupAnchor", "Box", "Edges", "PopupAdjustment"))) + "}\n"
        if f.parent == dest / "Bluetooth":
            text = text.rstrip()[:-1] + foreign_type("UntypedObjectModel") + "}\n"
        if f.parent == dest / "Services/SystemTray":
            # src/dbus/dbusmenu/dbusmenu.hpp declares this public base.
            text = text.replace('isTypeOpaque: true\n        name: "qs::dbus::dbusmenu::DBusMenuHandle"\n        accessSemantics: "value"',
                                'name: "qs::dbus::dbusmenu::DBusMenuHandle"\n        prototype: "qs::menu::QsMenuHandle"\n        accessSemantics: "reference"')
        f.write_text(text)


def lint():
    build = Path(os.environ.get("HICS_LINT_BUILD", ROOT / "build")).resolve()
    modules = build / "qml"
    if not (modules / "Hyprstack/Config/qmldir").exists():
        modules = Path("/usr/share/hics/qml")
    candidates = [path for path in build.glob("runtime/qs-*/build/qml_modules/Quickshell")
                  if (path / "Hyprland/_Ipc/quickshell-hyprland-ipc.qmltypes").exists()]
    if "HICS_LINT_BUILD" in os.environ and (not candidates or modules != build / "qml"):
        raise SystemExit(f"Finish building hics and its private Quickshell first: {build}")
    qs = max(candidates, key=lambda path: path.stat().st_mtime, default=QT / "qml/Quickshell")
    with tempfile.TemporaryDirectory(prefix="hics-lint-") as tmp:
        base = Path(tmp)
        quickshell_types(qs, base / "Quickshell")
        files = []
        for f in sorted((ROOT / "shell").rglob("*")):
            if f.suffix not in (".qml", ".js", ".mjs") or not f.is_file():
                continue
            target = base / "qs" / f.relative_to(ROOT / "shell")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(f.read_bytes())
            if f.suffix == ".qml":
                files.append(target)
        if not files:
            raise SystemExit("Missing shell QML sources")
        for d in {f.parent for f in files}:
            lines = ["module " + ".".join(d.relative_to(base).parts)]
            for f in sorted(d.glob("*.qml")):
                if f.stem[0].isupper():
                    singleton = "singleton " if re.search(r"^pragma Singleton\b", f.read_text(), re.M) else ""
                    lines.append(f"{singleton}{f.stem} 1.0 {f.name}")
            (d / "qmldir").write_text("\n".join(lines) + "\n")
        report = base / "lint.json"
        result = subprocess.run([QT / "bin/qmllint", "--ignore-settings", "--bare",
                                 "-I", base, "-I", modules, "-I", QT / "qml",
                                 "--json", report, *files], cwd=ROOT, timeout=300)
        rows = json.loads(report.read_text())["files"]
        if sorted(row["filename"] for row in rows) != sorted(map(str, files)):
            raise SystemExit("Incomplete qmllint report")
        errors = 0
        for row in rows:
            path = Path("shell") / Path(row["filename"]).relative_to(base / "qs")
            for message in row["warnings"]:
                if message["type"] != "info":
                    errors += 1
                    print(f"{path}:{message.get('line')}: {message['message']} [{message['id']}]")
        print(f"qmllint: {len(files)} files, {errors} warnings or errors", flush=True)
        if errors or result.returncode:
            raise SystemExit(1)


if __name__ == "__main__":
    lint()
