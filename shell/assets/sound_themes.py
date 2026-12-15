"""One-shot catalogue and bounded audio import. No file parsing in the QML thread."""
import configparser
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile

BASE = Path(__file__).resolve().parent
DATA = Path(os.environ.get("XDG_DATA_HOME", Path.home()/".local/share"))/"hics/sounds"
TYPES = {".ogg", ".oga", ".wav", ".flac", ".mp3"}
MAX_FILE = 8 * 1024**2
MAX_TOTAL = 48 * 1024**2
MAX_THEMES = 24
# Preferred XDG event names, followed by the installed FreeDesktop fallback.
ALIASES = {
    "message": "message-new-instant", "critical": "dialog-error-critical", "capture": "screen-capture",
    "login": "desktop-login", "unlock": "desktop-unlock", "resume": "system-resume",
    "batteryLow": "battery-low", "batteryFull": "battery-full", "trash": "trash-empty",
    "click": "button-pressed", "globalClick": "button-pressed", "globalKey": "button-pressed-modifier",
    "openwindow": "window-new", "closewindow": "window-close", "workspace": "desktop-switch",
    "mute": "audio-volume-muted", "jobDone": "completion-success", "jobFailed": "completion-fail",
    "recordDone": "outcome-success", "installDone": "completion-success", "installFail": "completion-fail",
    "btConnected": "device-added", "btDisconnected": "device-removed",
}
GNOME = {
    "click":"click", "globalClick":"click", "globalKey":"click", "message":"string",
    "critical":"hum", "jobFailed":"hum", "installFail":"hum", "batteryLow":"hum",
    "jobDone":"swing", "recordDone":"swing", "installDone":"swing", "login":"string",
    "unlock":"swing", "microphone":"click", "plug":"swing", "unplug":"hum",
}


def events():
    source = (BASE.parent/"services/FeedbackSchema.js").read_text().split("var InterfaceSounds = ", 1)[1]
    result = {}
    for row in json.loads(source.strip().rstrip(";")):
        if not row["key"].endswith("File"):
            continue
        key = row["key"][:-4]
        fallback = [Path(p).stem for p in row["default"].split("|")]
        result[key] = [key, ALIASES.get(key, key), *fallback]
    return result


def match(files):
    return {key: next(files[n] for n in names if n in files)
            for key, names in events().items() if any(n in files for n in names)}


def catalogue():
    folder = BASE/"sounds"
    ocean = {p.stem:str(p) for p in (folder/"ocean").glob("*.oga")}
    themes = [
        dict(id="freedesktop", name="FreeDesktop", files={}),
        dict(id="gnome", name="GNOME", files={k:str(folder/"gnome"/(n+".ogg")) for k,n in GNOME.items()}),
        dict(id="ocean", name="KDE Ocean", files=match(ocean)),
        dict(id="dew", name="hics Dew", files={key:str(folder/"dew"/(key+".wav")) for key in events()}),
    ]
    for manifest in sorted((DATA/"themes").glob("*/theme.json"))[:MAX_THEMES]:
        try:
            if manifest.stat().st_size > 8192:
                continue
            name = json.loads(manifest.read_text())["name"]
            files = {f.stem:str(f) for f in manifest.parent.glob("*.wav") if f.is_file()}
            if files and isinstance(name, str):
                themes.append(dict(id=manifest.parent.name, name=name[:60], files=match(files)))
        except (OSError, ValueError, TypeError, KeyError):
            continue
    return themes


def read_file(path):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > MAX_FILE:
        raise ValueError("file")
    with path.open("rb") as stream:
        return stream.read(MAX_FILE+1)


def decode(data, destination):
    if not 0 < len(data) <= MAX_FILE:
        raise ValueError("file")
    # Keep playlists and external resources out. Decode once, then play local PCM.
    subprocess.run(["ffmpeg","-v","error","-nostdin","-xerror","-protocol_whitelist","pipe",
                    "-format_whitelist","wav,ogg,mp3,flac","-i","pipe:0","-map","0:a:0","-vn",
                    "-map_metadata","-1","-t","4","-ac","2","-ar","48000","-c:a","pcm_s16le",
                    "-f","wav",str(destination)], input=data, stderr=subprocess.DEVNULL,
                   check=True, timeout=4)
    if destination.stat().st_size < 128:
        raise ValueError("file")


def import_clip(source):
    if source.suffix.lower() not in TYPES:
        raise ValueError("file")
    data = read_file(source)
    directory = DATA/"clips"
    directory.mkdir(parents=True, exist_ok=True)
    target = directory/(hashlib.sha256(data).hexdigest()+".wav")
    if not target.is_file():
        if len(list(directory.glob("*.wav"))) >= 256:
            raise ValueError("clips")
        with tempfile.TemporaryDirectory(dir=directory) as tmp:
            clip = Path(tmp)/"clip.wav"
            decode(data, clip)
            clip.replace(target)
    return str(target)


def import_theme(source):
    directory = DATA/"themes"
    directory.mkdir(parents=True, exist_ok=True)
    if source.suffix.lower() == ".zip":
        if source.stat().st_size > MAX_TOTAL or not source.is_file():
            raise ValueError("archive")
        with zipfile.ZipFile(source) as archive:
            entries = archive.infolist()
            if len(entries) > 512 or sum(i.file_size for i in entries) > MAX_TOTAL:
                raise ValueError("archive")
            for item in entries:
                path = PurePosixPath(item.filename)
                if path.is_absolute() or ".." in path.parts or stat.S_ISLNK(item.external_attr >> 16):
                    raise ValueError("archive")
            indexes = [i for i in entries if PurePosixPath(i.filename).name == "index.theme"]
            if len(indexes) != 1 or indexes[0].file_size > 65536:
                raise ValueError("index")
            parent = PurePosixPath(indexes[0].filename).parent
            files = {PurePosixPath(i.filename):i for i in entries if not i.is_dir()}
            if len(files) != sum(not i.is_dir() for i in entries):
                raise ValueError("archive")
            return install(directory, archive.read(indexes[0]), files, parent, archive.read)
    if source.name != "index.theme" or source.stat().st_size > 65536:
        raise ValueError("index")
    return install(directory, read_file(source), None, source.parent, read_file)


def install(directory, index, entries, parent, read):
    ini = configparser.ConfigParser(interpolation=None, strict=False)
    ini.read_string(index.decode("utf-8-sig"))
    section = ini["Sound Theme"]
    name = " ".join(section["Name"].split())[:60]
    if not name or "<" in name or ">" in name:
        raise ValueError("index")
    folders = [v.strip() for v in section.get("Directories","stereo").split(",") if v.strip()]
    if len(folders)>16 or any(v in (".","..") or "/" in v or "\\" in v for v in folders):
        raise ValueError("index")
    wanted = {n for names in events().values() for n in names}
    found = {}
    for folder in folders:
        path = parent/folder
        if entries is None:
            if path.is_symlink() or not path.is_dir():
                continue
            candidates = path.iterdir()
        else:
            candidates = (p for p in entries if p.parent == path)
        for i, p in enumerate(candidates):
            if i>=512:
                raise ValueError("archive")
            if p.stem in wanted and p.suffix.lower() in TYPES:
                found.setdefault(p.stem, p if entries is None else entries[p])
    if not found:
        raise ValueError("empty")
    total = 0
    digest = hashlib.sha256(index)
    with tempfile.TemporaryDirectory(dir=DATA) as tmp:
        stage = Path(tmp)
        for stem, entry in sorted(found.items()):
            if entries is not None and entry.file_size > MAX_FILE:
                raise ValueError("file")
            data = read(entry)
            total += len(data)
            if total > MAX_TOTAL:
                raise ValueError("archive")
            digest.update(stem.encode()+hashlib.sha256(data).digest())
            decode(data, stage/(stem+".wav"))
        (stage/"theme.json").write_text(json.dumps({"name":name}))
        destination = directory/digest.hexdigest()[:20]
        if not destination.exists():
            if len(list(directory.glob("*/theme.json"))) >= MAX_THEMES:
                raise ValueError("limit")
            stage.rename(destination)
        return destination.name


if __name__ == "__main__":
    try:
        if sys.argv[1] == "clip":
            result = {"clip":import_clip(Path(sys.argv[2]))}
        else:
            selected = import_theme(Path(sys.argv[2])) if sys.argv[1] == "import" else ""
            result = {"themes":catalogue(), "selected":selected}
        print(json.dumps(result,ensure_ascii=False))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, zipfile.BadZipFile,
            configparser.Error, RuntimeError) as error:
        print(json.dumps({"error":str(error) if str(error) in ("limit","archive","empty","index","clips") else "file"}))
        sys.exit(1)
