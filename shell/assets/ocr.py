"""One-shot offline OCR for a private area-picker capture."""
import fcntl
import os
from pathlib import Path
import resource
import subprocess
import sys
import tempfile

MAX_PIXELS = 4096 * 2160
MAX_TEXT = 256 * 1024


def limits():
    # Only the OCR child is constrained. Never change the shell's limits.
    resource.setrlimit(resource.RLIMIT_AS, (512 << 20, 512 << 20))
    resource.setrlimit(resource.RLIMIT_FSIZE, (MAX_TEXT, MAX_TEXT))
    os.nice(8)


def recognize(path):
    from PIL import Image
    with Image.open(path) as image:
        if image.format != "PNG" or image.width * image.height > MAX_PIXELS:
            return 4
    with tempfile.TemporaryFile() as output:
        result = subprocess.run(
            ["tesseract", str(path), "stdout", "-l", "eng+rus", "--oem", "1", "--psm", "6", "quiet"],
            stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.DEVNULL,
            env=dict(os.environ, OMP_THREAD_LIMIT="1"), timeout=18, preexec_fn=limits)
        if result.returncode:
            return 2
        output.seek(0)
        text = output.read(MAX_TEXT).strip()
        if not text:
            return 3
        if len(text) >= MAX_TEXT:
            return 4
        copied = subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"],
                                input=text, timeout=4, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
        return 0 if copied.returncode == 0 else 5


def main(path):
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if path.parent != runtime or not path.name.startswith("hics-ocr-") or path.suffix != ".png":
        return 2
    try:
        with (runtime / "hics-ocr.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return recognize(path)
    except subprocess.TimeoutExpired:
        return 6
    except BlockingIOError:
        return 7
    except (OSError, ImportError, ValueError):
        return 2
    finally:
        path.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1])))
