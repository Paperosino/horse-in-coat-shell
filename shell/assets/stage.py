"""Generate an immutable wallpaper cutout on explicit request."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import urllib.request

from PIL import Image, ImageOps

HOME = Path.home()
CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or HOME/".config")/"hics"
CACHE = Path(os.getenv("XDG_CACHE_HOME") or HOME/".cache")/"hics"
MODEL = "https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx"
DIGEST = "309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8"


def publish(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write(data)
    os.replace(out.name, path)


def weights():
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE/"u2netp.onnx"
    if path.is_file() and path.stat().st_size == 4574861:
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() == DIGEST:
            return data
    with urllib.request.urlopen(MODEL, timeout=20) as response:
        data = response.read(4574862)
    if hashlib.sha256(data).hexdigest() != DIGEST:
        raise ValueError("U²-Net verification failed")
    publish(path, data)
    return data


def segment(image):
    import numpy as np
    import onnxruntime as ort
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    model = ort.InferenceSession(weights(), options, providers=["CPUExecutionProvider"])
    rgb = np.asarray(image.resize((320, 320), Image.Resampling.LANCZOS), dtype=np.float32)
    rgb /= max(1, rgb.max())
    rgb -= [0.485, 0.456, 0.406]
    rgb /= [0.229, 0.224, 0.225]
    mask = model.run(None, {model.get_inputs()[0].name: rgb.transpose(2, 0, 1)[None]})[0][0, 0]
    if not np.isfinite(mask).all() or np.ptp(mask) < 0.05:
        raise ValueError("No distinct foreground")
    alpha = ((mask-mask.min()) * (255/np.ptp(mask))).astype("uint8")
    return Image.fromarray(alpha).resize(image.size, Image.Resampling.LANCZOS)


def prepare(source, video, manual):
    path = Path(manual or source)
    if not path.is_absolute() or not path.is_file():
        raise ValueError("Select a local wallpaper or transparent PNG")
    info = path.stat()
    key = hashlib.sha256(str((path, info.st_size, info.st_mtime_ns, video, bool(manual))).encode()).hexdigest()[:20]
    base = HOME/"Pictures"/"Stage"
    base.mkdir(mode=0o700, parents=True, exist_ok=True)
    dest = base/(path.stem[:28]+"-"+key)
    if (dest/"subject.png").is_file():
        return (dest/"subject.png").as_uri()
    with tempfile.TemporaryDirectory(dir=base) as folder:
        temp = Path(folder)
        if video and not manual:
            subprocess.run(["ffmpeg","-nostdin","-v","error","-protocol_whitelist","file",
                            "-threads","2","-i",str(path),"-frames:v","1","-vf",
                            "scale=3840:2160:force_original_aspect_ratio=decrease",str(temp/"frame.png")],
                           check=True, timeout=30, stderr=subprocess.DEVNULL)
            path = temp/"frame.png"
        with Image.open(path) as img:
            if img.width*img.height > 40000000:
                raise ValueError("Image exceeds 40 MP")
            img.thumbnail((3840,2160))
            img = ImageOps.exif_transpose(img)
            rgb = img.convert("RGB")
            if manual:
                mask = img.convert("RGBA").getchannel("A")
                if mask.getextrema()[0] == mask.getextrema()[1]:
                    raise ValueError("Choose a PNG with transparent and visible pixels")
            else:
                mask = segment(rgb)
                rgb.save(temp/"background.png")
            mask.save(temp/"depth.png")
            rgb.putalpha(mask)
            rgb.save(temp/"subject.png")
        (temp/"frame.png").unlink(missing_ok=True)
        temp.rename(dest)
    return (dest/"subject.png").as_uri()


def change(output, source, video, manual, action):
    CONFIG.mkdir(parents=True, exist_ok=True)
    path = CONFIG/"stage.json"
    with (CONFIG/"stage.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        state = json.loads(path.read_text()) if path.exists() else {}
        if action == "clear":
            state.pop(output, None)
        else:
            if not output or not source:
                raise ValueError("No wallpaper selected")
            state[output] = dict(source=source, subject=prepare(source, video, manual))
        publish(path, json.dumps(state).encode())


if __name__ == "__main__":
    os.nice(10)
    signal.alarm(1200)
    try:
        change(**json.load(sys.stdin))
        print("{}")
    except Exception as error:
        print(json.dumps({"error":str(error)}))
        sys.exit(1)
