"""One-shot offline OCR for a private area-picker capture."""
import fcntl
import os
from pathlib import Path
import resource
import subprocess
import sys
import tempfile
from urllib.parse import quote

MAX_PIXELS = 4096 * 2160
MAX_TEXT = 256 * 1024


def limits():
    # Only the OCR child is constrained. Never change the shell's limits.
    resource.setrlimit(resource.RLIMIT_AS, (512 << 20, 512 << 20))
    resource.setrlimit(resource.RLIMIT_FSIZE, (MAX_TEXT, MAX_TEXT))
    os.nice(8)


def lens_upload(path):
    """Explicit one-shot upload. Never follow a redirect with the image body."""
    import http.client
    import secrets
    import time
    import io
    from PIL import Image
    from urllib.parse import urljoin, urlsplit

    if path.stat().st_size > 20 * 1024 * 1024:
        return 4
    # Re-encode just the selected pixels. Never forward file metadata.
    with Image.open(path) as image:
        if image.width * image.height > MAX_PIXELS:
            return 4
        image.thumbnail((1200,1200),Image.Resampling.LANCZOS)
        width, height = image.size
        buffer = io.BytesIO()
        image.convert("RGB").save(buffer, format="JPEG", quality=88)
    body = buffer.getvalue()
    boundary = secrets.token_hex(20)
    header = (f"--{boundary}\r\n"
              'Content-Disposition: form-data; name="encoded_image"; filename="selection.jpg"\r\n'
              'Content-Type: image/jpeg\r\n\r\n').encode()
    footer = (f"\r\n--{boundary}\r\n"
              'Content-Disposition: form-data; name="processed_image_dimensions"\r\n\r\n'
              f"{width},{height}\r\n--{boundary}--\r\n").encode()
    conn = http.client.HTTPSConnection("lens.google.com", timeout=12)
    try:
        conn.putrequest("POST", f"/upload?ep=fntpubb&st={time.time_ns()//1000000}&vpw={width}&vph={height}")
        conn.putheader("Content-Type", f"multipart/form-data; boundary={boundary}")
        conn.putheader("Content-Length", str(len(header) + len(body) + len(footer)))
        conn.endheaders()
        conn.send(header)
        conn.send(body)
        conn.send(footer)
        response = conn.getresponse()
        location = response.getheader("Location")
        if response.status not in (301, 302, 303) or not location or len(location)>16384:
            return 10
        url = urljoin("https://lens.google.com/", location)
        target = urlsplit(url)
        if (target.scheme != "https" or target.netloc not in ("lens.google.com","www.google.com")
                or target.path not in ("/search", "/search/", "/lens/search", "/v3/upload")
                or not target.query):
            return 10
        return open_browser(url)
    except (OSError, ValueError, http.client.HTTPException):
        return 10
    finally:
        conn.close()


def recognize(path, mode="ocr"):
    from PIL import Image
    with Image.open(path) as image:
        if image.format != "PNG" or image.width * image.height > MAX_PIXELS:
            return 4
    if mode == "upload":
        return lens_upload(path)
    if mode == "lens":
        with path.open("rb") as data:
            if subprocess.run(["wl-copy", "--type", "image/png"], stdin=data, timeout=5,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
                return 5
        # The user decides whether to paste the capture into the browser.
        return open_browser("https://lens.google.com/")
    if mode not in ("ocr", "qr", "search"):
        return 2
    command = (["zbarimg", "--quiet", "--raw", "--nodbus", "--set", "*.disable", "--set", "qrcode.enable", str(path)]
               if mode == "qr" else
               ["tesseract", str(path), "stdout", "-l", "eng+rus", "--oem", "1", "--psm", "6", "quiet"])
    with tempfile.TemporaryFile() as output:
        result = subprocess.run(command,
            stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.DEVNULL,
            env=dict(os.environ, OMP_THREAD_LIMIT="1"), timeout=18, preexec_fn=limits)
        if mode == "qr" and result.returncode == 4:
            return 3
        if result.returncode:
            return 2
        output.seek(0)
        text = output.read(MAX_TEXT)
        if len(text) >= MAX_TEXT:
            return 4
        text = text.removesuffix(b"\n") if mode=="qr" else text.strip()
        if b"\0" in text:
            return 8
        decoded = text.decode("utf-8")
        if not text:
            return 3
        if mode == "search":
            if len(text)>1500:
                return 4
            return open_browser("https://www.google.com/search?q=" + quote(decoded, safe=""))
        copied = subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"],
                                input=text, timeout=4, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
        return 0 if copied.returncode == 0 else 5


def open_browser(url):
    result = subprocess.run(["xdg-open", url], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, timeout=8)
    return 9 if result.returncode else 0


def main(path, mode="ocr"):
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if path.parent != runtime or not path.name.startswith("hics-ocr-") or path.suffix != ".png":
        return 2
    try:
        with (runtime / "hics-ocr.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return recognize(path,mode)
    except subprocess.TimeoutExpired:
        return 6
    except BlockingIOError:
        return 7
    except (OSError, ImportError, ValueError):
        return 2
    finally:
        path.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]), sys.argv[2] if len(sys.argv)>2 else "ocr"))
