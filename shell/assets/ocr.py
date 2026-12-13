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


def lens_form(path):
    """Build the same multipart form in the browser that will display results."""
    import base64
    import io
    from PIL import Image
    with Image.open(path) as image:
        if image.width * image.height > MAX_PIXELS:
            raise ValueError("Selection too large")
        image.thumbnail((1200, 1200), Image.Resampling.LANCZOS)
        width, height = image.size
        buffer = io.BytesIO()
        image.convert("RGB").save(buffer, format="JPEG", quality=88)
    encoded = base64.b64encode(buffer.getvalue()).decode("ascii")
    return f"""<!doctype html><meta charset="utf-8">
<meta name="referrer" content="no-referrer"><title>hics · Google Lens</title>
<form method="post" enctype="multipart/form-data" action="https://lens.google.com/upload">
<input hidden type="file" name="encoded_image" id="image">
<input type="hidden" name="processed_image_dimensions" value="{width},{height}">
<button disabled id="send">Google Lens</button></form>
<noscript>Enable JavaScript or use Copy for Lens.</noscript>
<script>
const form=document.forms[0], field=document.getElementById("image");
const bytes=Uint8Array.from(atob("{encoded}"), c=>c.charCodeAt(0));
const transfer=new DataTransfer();
transfer.items.add(new File([bytes],"selection.jpg",{{type:"image/jpeg"}}));
field.files=transfer.files;
if(field.files.length===1 && field.files[0].size===bytes.length && bytes.length>0){{
  form.action+="?ep=fntpubb&st="+Date.now()+"&vpw="+innerWidth+"&vph="+innerHeight;
  document.getElementById("send").disabled=false;
  form.submit();
}}
</script>""".encode()


def lens_upload(path):
    # Single-use navigation, no image files in browser history or public URLs.
    from http.server import HTTPServer, BaseHTTPRequestHandler
    import secrets
    import time

    if path.stat().st_size > 20 * 1024 * 1024:
        return 4
    page = lens_form(path)
    path.unlink(missing_ok=True)
    route = "/" + secrets.token_urlsafe(32)

    class Form(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def setup(self):
            super().setup()
            self.connection.settimeout(2)

        def do_GET(self):
            if (self.path != route or self.headers.get("Host") != host
                    or self.headers.get("Sec-Fetch-Dest", "document") != "document"):
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(page)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Frame-Options", "DENY")
            self.end_headers()
            self.wfile.write(page)
            self.server.delivered = True

    with HTTPServer(("127.0.0.1", 0), Form) as server:
        server.delivered = False
        host = f"127.0.0.1:{server.server_port}"
        opener = subprocess.Popen(["xdg-open", f"http://{host}{route}"],
                                  stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.monotonic()+15
        server.timeout = 0.25
        while not server.delivered:
            if opener.poll() not in (None, 0):
                return 9
            if time.monotonic() >= deadline:
                return 10
            server.handle_request()
        return 0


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
