"""Validate the interfaces used by the packaged desktop before starting it."""
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def duplicate_bindings(node):
    if isinstance(node, dict):
        if node.get("~type~") == "QmlObject":
            for name, items in node.get("bindings", {}).items():
                # Qt DOM type 1 describes an interceptor (e.g. Behavior on x).
                if sum(b["bindingType"] == 0 for b in items) > 1:
                    yield name
        for child in node.values():
            yield from duplicate_bindings(child)
    elif isinstance(node, list):
        for child in node:
            yield from duplicate_bindings(child)


def check_dom(files):
    errors=[]
    for offset in range(0,len(files),12):
        batch=files[offset:offset+12]
        result=subprocess.run(["/usr/lib/qt6/bin/qmldom","-d","-f",
            "-:astRelocatableDump,-:scriptElement,-:prototypes,-:code",*batch],
            cwd=ROOT,capture_output=True,timeout=40,check=True)
        data=json.loads(result.stdout)
        rows=[data] if len(batch)==1 else data.values()
        if len(rows)!=len(batch):
            raise ValueError("Incomplete qmldom result")
        for row in rows:
            file=row["currentItem"]
            for name in duplicate_bindings(file["components"]):
                errors.append(f"{file['canonicalFilePath']}: duplicate binding {name}")
    if errors:
        raise ValueError("\n".join(errors))
    print("PASS: no duplicate bindings in",len(files),"QML files",flush=True)


def check_dependencies():
    # The repository recipe is already trusted build input. Read only its
    # dependency arrays, without executing build() or using an elevated command.
    data=subprocess.check_output(["bash","-c",'source packaging/arch/PKGBUILD; printf "%s\\n" "${depends[@]}" "${makedepends[@]}"'],cwd=ROOT,text=True)
    deps=sorted(set(data.splitlines()))
    if not deps or not all(re.fullmatch(r"[\w.+:-]+(?:[<>=]+[\w.+:-]+)?",d) for d in deps):
        raise ValueError("Invalid PKGBUILD dependency")
    result=subprocess.run(["pacman","-T",*deps],text=True,capture_output=True,timeout=30)
    if result.returncode==127 and result.stdout.strip():
        subprocess.run(["pacman","-Sp","--print-format","%n","--",*result.stdout.splitlines()],check=True,timeout=60)
    else:
        result.check_returncode()
    print("PASS: resolved",len(deps),"package dependencies",flush=True)


def check_commands():
    sys.path.insert(0,str(ROOT/"shell/assets"))
    import hics_cli
    cli=hics_cli.parser()
    qml="\n".join(path.read_text() for path in (ROOT/"shell").rglob("*.qml"))
    names=set(re.findall(r'\bname\s*:\s*"([\w-]+)"',qml))
    commands=set()
    globals_used=set()
    for path in (ROOT/"shell/assets/hyprland").rglob("*.lua"):
        source=path.read_text()
        for name in re.findall(r'hl\.dsp\.global\("hyprstack:([\w-]+)"\s*\)',source):
            globals_used.add(name)
        for command in re.findall(r'\bexec_cmd\(\s*"([^"]+)"',source):
            for segment in re.split(r"&&|\|\||;",command):
                if segment.strip().startswith("hics "):
                    commands.add(segment.strip())
    for command in sorted(commands):
        cli.parse_args(shlex.split(command)[1:])
    missing=globals_used-names
    if missing or not commands or not globals_used:
        raise ValueError(f"Invalid shell bindings: {missing}")
    print("PASS:",len(commands),"CLI calls and",len(globals_used),"literal global bindings",flush=True)


if __name__=="__main__":
    check_commands()
    check_dependencies()
    check_dom(sorted(str(f.relative_to(ROOT)) for f in (ROOT/"shell").rglob("*.qml")))
