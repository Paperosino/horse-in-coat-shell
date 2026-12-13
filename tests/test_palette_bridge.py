import asyncio
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from shell.assets import palette_bridge as bridge


class PaletteTest(unittest.IsolatedAsyncioTestCase):
    async def test_http_and_atomic_change(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/"scheme.json"

            def save(value):
                pending = path.with_suffix(".new")
                pending.write_text(json.dumps({"colours":dict(primary=value, surface="#ffffff",
                    onSurface="000000", unrelated="not a colour")}))
                pending.replace(path)

            save("abcdef")
            loop = asyncio.get_running_loop()
            ready = loop.create_future()
            start = asyncio.start_server

            async def bind(*args, **kwargs):
                server = await start(*args, **kwargs)
                ready.set_result(server.sockets[0].getsockname())
                return server

            writers = []
            async def get(route):
                reader, writer = await asyncio.open_connection(host, port)
                writers.append(writer)
                self.addCleanup(writer.close)
                writer.write(f"GET /{route} HTTP/1.1\r\nHost: {host}:{port}\r\n\r\n".encode())
                return reader

            with patch.object(asyncio, "start_server", bind), patch.dict(bridge.os.environ, NOTIFY_SOCKET=""):
                task = asyncio.create_task(bridge.serve(path, 0))
                try:
                    async with asyncio.timeout(4):
                        host, port = await ready
                        self.assertEqual(host, "127.0.0.1")
                        for route in ["colors.json", "v1/palette"]:
                            body = (await (await get(route)).read()).split(b"\r\n\r\n")[1]
                            self.assertEqual(json.loads(body),dict(primary="#ABCDEF", surface="#FFFFFF", onSurface="#000000"))
                        for _ in range(40):
                            stream = await get("v1/events")
                            await stream.readuntil(b"\n\n")
                            # Close each event stream before the 15s heartbeat.
                            writer = writers[-1]
                            writer.close()
                            await writer.wait_closed()
                        stream = await get("v1/events")
                        self.assertIn(b"#ABCDEF", await stream.readuntil(b"\n\n"))
                        save("aabbcc")
                        self.assertIn(b"#AABBCC", await stream.readuntil(b"\n\n"))
                        save("invalid")
                        self.assertEqual(await stream.read(), b"")
                        self.assertIn(b"503", await (await get("healthz")).read())
                finally:
                    task.cancel()
                    await asyncio.gather(task, return_exceptions=True)

    def test_failed_start_does_not_enable_autostart(self):
        calls = []
        def systemctl(argv, **kwargs):
            action = argv[2]
            calls.append(action)
            output = {"is-active":"inactive", "is-enabled":"disabled"}.get(action, "")
            return bridge.subprocess.CompletedProcess(argv, int(action == "start"), output, "Port busy")
        with patch.object(bridge.subprocess,"run",systemctl), patch("builtins.print") as result:
            bridge.control("enable")
        self.assertNotIn("enable",calls)
        self.assertEqual(json.loads(result.call_args.args[0]),dict(enabled=False,error="Port busy"))
