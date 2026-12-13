"""Run one explicitly selected local rofi-script request. No shell or history."""
import json
import os
import selectors
import signal
import subprocess
import sys
import time

LIMIT = 256 * 1024


def run(request, timeout=6):
    argv = request.get("argv")
    if not isinstance(argv, list) or not 1 <= len(argv) <= 64 or not all(isinstance(v, str) for v in argv):
        raise ValueError("Expected a program and argument list")
    selected = request.get("selected")
    env = dict(os.environ)
    for key in ("ROFI_DATA", "ROFI_INFO", "ROFI_RETV"):
        env.pop(key, None)
    env["ROFI_RETV"] = "0" if selected is None else "1"
    if selected is not None:
        argv = [*argv, selected]
        env["ROFI_INFO"] = request.get("info", "")
        env["ROFI_DATA"] = request.get("data", "")
    if not all(isinstance(v, str) and len(v) <= 8192 and "\0" not in v
               for v in [*argv, env.get("ROFI_INFO",""), env.get("ROFI_DATA","")]):
        raise ValueError("Invalid script arguments")
    deadline = time.monotonic() + timeout
    with subprocess.Popen(argv, env=env, stdout=subprocess.PIPE, stdin=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, start_new_session=True) as proc:
        try:
            with selectors.DefaultSelector() as poll:
                poll.register(proc.stdout, selectors.EVENT_READ)
                buf = bytearray()
                while True:
                    left = deadline - time.monotonic()
                    if left <= 0 or not poll.select(left):
                        raise ValueError("Script timed out")
                    piece = os.read(proc.stdout.fileno(), 16384)
                    if not piece:
                        break
                    buf.extend(piece)
                    if len(buf) > LIMIT:
                        raise ValueError("Script output too large")
            if proc.wait(timeout=max(0,deadline-time.monotonic())):
                raise ValueError("Script returned an error")
        except BaseException:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            raise
    return parse(buf.decode())


def parse(text):
    result = {"rows":[]}
    for raw in text.split("\n"):
        if not raw:
            continue
        name, _, extra = raw.partition("\0")
        parts = extra.split("\x1f")
        attributes = dict(zip(parts[::2], parts[1::2]))
        if not name:
            for key in ("prompt","message","data"):
                if key in attributes:
                    result[key] = attributes[key][:8192]
        elif attributes.get("nonselectable") != "true":
            result["rows"].append(dict(value=name,label=attributes.get("display", name),
                                       info=attributes.get("info","")))
            if len(result["rows"]) >= 256:
                break
    return result


if __name__ == "__main__":
    try:
        print(json.dumps(run(json.loads(sys.stdin.buffer.read(LIMIT+1))),ensure_ascii=False))
    except (OSError, ValueError, TypeError, AttributeError, subprocess.SubprocessError):
        print(json.dumps({"error":"Unable to run launcher script"}))
        sys.exit(1)
