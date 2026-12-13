"""Opt-in read-only bridge for local theme clients."""
import asyncio
import ctypes
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import sys

UNIT = "hics-palette-bridge.service"
SCHEME = Path(os.getenv("XDG_STATE_HOME") or Path.home()/".local/state")/"hics/scheme.json"


def palette(path):
    with path.open("rb") as stream:
        values = json.loads(stream.read(262144))["colours"]
    colors = {key: "#"+value.removeprefix("#").upper() for key, value in values.items()
              if re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_]{0,63}", key)
              and isinstance(value, str) and re.fullmatch("#?[a-fA-F0-9]{6}", value)}
    if not {"primary","surface","onSurface"} <= colors.keys():
        raise ValueError("Missing required palette colours")
    return json.dumps(colors, sort_keys=True).encode()


class Bridge:
    def __init__(self, path):
        self.path = path
        self.clients = 0
        self.data = None
        self.changed = asyncio.Event()
        self.reload()

    def reload(self):
        try:
            data = palette(self.path)
        except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError):
            data = None
        if data != self.data:
            self.data = data
            self.changed.set()
            self.changed = asyncio.Event()

    async def handle(self, reader, writer):
        self.clients += 1
        closed = update = None
        try:
            if self.clients > 32:
                return
            head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 3)
            request, *headers = head.decode("latin1").split("\r\n")
            hosts = [h[5:].strip() for h in headers if h.lower().startswith("host:")]
            port = writer.get_extra_info("sockname")[1]
            match = re.fullmatch(r"GET (/[^ ]*) HTTP/1\.[01]", request)
            if not match or hosts not in ([f"127.0.0.1:{port}"], [f"localhost:{port}"]):
                return
            route = match[1]
            status, data = "200 OK", self.data
            if route not in ("/healthz","/v1/events","/v1/palette","/colors.json"):
                status, data = "404 Not Found", b"{}"
            elif not data:
                status, data = "503 Service Unavailable", b'{"ok":false}'
            elif route == "/healthz":
                data = b'{"ok":true}'
            stream = route == "/v1/events" and status == "200 OK"
            mime = "text/event-stream" if stream else "application/json"
            writer.write(f"HTTP/1.1 {status}\r\nConnection: close\r\nContent-Type: {mime}\r\nCache-Control: no-store\r\n\r\n".encode())
            if not stream:
                writer.write(data)
                await asyncio.wait_for(writer.drain(), 3)
                return
            # A stream accepts no further requests. Release its slot on EOF
            # even if the palette stays unchanged for hours.
            closed = asyncio.create_task(reader.read(1))
            while self.data and not closed.done():
                update = asyncio.create_task(self.changed.wait())
                writer.write(b"data: "+self.data+b"\n\n")
                await asyncio.wait_for(writer.drain(), 3)
                while True:
                    done, _ = await asyncio.wait((closed, update), timeout=15,
                                                 return_when=asyncio.FIRST_COMPLETED)
                    if done:
                        break
                    writer.write(b": keepalive\n\n")
                    await asyncio.wait_for(writer.drain(), 3)
        except (OSError, asyncio.IncompleteReadError, asyncio.LimitOverrunError):
            pass
        finally:
            pending = [task for task in (closed, update) if task is not None]
            for task in pending:
                task.cancel()
            self.clients -= 1
            writer.close()
            if pending:
                await asyncio.gather(*pending, return_exceptions=True)


async def serve(path=SCHEME, port=47831):
    path.parent.mkdir(parents=True, exist_ok=True)
    libc = ctypes.CDLL(None, use_errno=True)
    fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
    if fd < 0 or libc.inotify_add_watch(fd, os.fsencode(path.parent), 0x008 | 0x040 | 0x080 | 0x200) < 0:
        raise OSError("Cannot watch palette directory")
    bridge = Bridge(path)
    loop = asyncio.get_running_loop()

    def update():
        events = os.read(fd, 65536)
        if b"scheme.json\0" in events or b"\xff\xff\xff\xff" in events:
            bridge.reload()

    loop.add_reader(fd, update)
    try:
        async with await asyncio.start_server(bridge.handle, "127.0.0.1", port, limit=8192) as server:
            address = os.getenv("NOTIFY_SOCKET")
            if address:
                with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as sock:
                    sock.sendto(b"READY=1", address.replace("@", "\0", 1) if address.startswith("@") else address)
            await server.serve_forever()
    finally:
        loop.remove_reader(fd)
        os.close(fd)


def control(action):
    def run(*args):
        return subprocess.run(["systemctl","--user",*args,UNIT], capture_output=True, text=True, timeout=12)
    def check(*args):
        result = run(*args)
        if result.returncode:
            raise ValueError(result.stderr.strip() or "Palette service unavailable")

    def state(flag):
        result = run(flag)
        if result.returncode and not result.stdout.strip():
            raise ValueError(result.stderr.strip() or "Cannot query palette service")
        return result.stdout.strip()

    error = ""
    if action == "enable":
        running = state("is-active") == "active"
        try:
            # Type=notify confirms the port is bound before persisting autostart.
            check("start")
            check("enable")
        except (ValueError, subprocess.TimeoutExpired) as exc:
            if not running:
                run("stop")
            error = str(exc)
    elif action == "disable":
        try:
            check("disable", "--now")
        except ValueError as exc:
            error = str(exc)
    enabled = state("is-enabled") in ("enabled", "enabled-runtime")
    active = state("is-active") == "active"
    if active and not error:
        try:
            palette(SCHEME)
        except (OSError, ValueError, KeyError, AttributeError, TypeError, RecursionError):
            error = "Palette unavailable. Apply a colour scheme."
    elif enabled and not error:
        error = "Palette service not running"
    print(json.dumps(dict(enabled=enabled or active, error=error)))


if __name__ == "__main__":
    if sys.argv[1:] == ["serve"]:
        asyncio.run(serve())
    else:
        try:
            control(sys.argv[1])
        except (ValueError, OSError, subprocess.SubprocessError) as error:
            print(json.dumps({"error":str(error)}))
            sys.exit(1)
