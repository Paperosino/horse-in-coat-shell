#!/usr/bin/env python3
"""Bounded Linux desktop measurements with optional syscall totals."""
import argparse
import json
import os
from pathlib import Path
import time
import subprocess
import signal

PROC = Path("/proc")


def counters(path):
    data = (path / "stat").read_text().rsplit(")", 1)[1].split()
    # Fields 14, 15, 20 and 22 of proc_pid_stat.
    return int(data[11]) + int(data[12]), int(data[17]), int(data[19])


def children(path):
    found = set()
    for task in (path / "task").iterdir():
        try:
            for pid in (task / "children").read_text().split():
                found.add((pid, counters(PROC / pid)[2]))
        except ProcessLookupError:
            continue
        except FileNotFoundError:
            continue
    return found


def snapshot(path):
    cpu, threads, start = counters(path)
    memory = {}
    for line in (path / "smaps_rollup").read_text().splitlines():
        key, _, value = line.partition(":")
        if key in ("Pss", "Rss", "Pss_Anon", "Pss_File", "Pss_Shmem"):
            memory[key] = int(value.split()[0])
    wakes = {}
    for task in (path / "task").iterdir():
        try:
            identity = (task.name, counters(task)[2])
            for line in (task / "sched").read_text().splitlines():
                key, _, value = line.partition(":")
                if key.strip() in ("se.statistics.nr_wakeups", "nr_wakeups"):
                    wakes[identity] = int(value)
        except (ProcessLookupError, FileNotFoundError):
            continue
    return dict(cpu=cpu, threads=threads, start=start, memory=memory, wakes=wakes)


def package_energy(root=Path("/sys/class/powercap")):
    readings = {}
    for zone in root.glob("*-rapl:[0-9]*"):
        if zone.name.count(":") != 1:
            continue  # Nested domains overlap the package total.
        try:
            energy = int((zone / "energy_uj").read_text())
            limit = int((zone / "max_energy_range_uj").read_text())
            if 0 <= energy <= limit and limit:
                readings[zone.name] = (energy, limit)
        except (OSError, ValueError):
            continue
    return readings


def package_watts(before, after, elapsed):
    result = {}
    for name in before.keys() & after.keys():
        start, limit = before[name]
        end, current_limit = after[name]
        if current_limit == limit:
            delta = end - start if end >= start else limit - start + end
            result[name] = round(delta / 1_000_000 / elapsed, 3)
    return result or None


def gpu():
    try:
        reply = subprocess.run(["/usr/bin/hics-gpu-monitor"], input="sample\n",
                               capture_output=True, text=True, check=True, timeout=3)
        sample = json.loads(reply.stdout)
        if sample.get("available"):
            return {key: sample[key] if sample[key] >= 0 else None for key in ("usage", "temperature")}
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass
    return None


def measure(pid, seconds, spawns, hardware=False):
    path = PROC / str(pid)
    initial_gpu = gpu() if hardware else None
    first = snapshot(path)
    energy = package_energy() if hardware else {}
    begin = time.monotonic()
    seen = children(path) if spawns else set()
    original = len(seen)
    while (remaining := begin + seconds - time.monotonic()) > 0:
        time.sleep(min(remaining, .2) if spawns else remaining)
        if spawns:
            seen.update(children(path))
    last = snapshot(path)
    final_energy = package_energy() if energy else {}
    elapsed = time.monotonic() - begin
    if last["start"] != first["start"]:
        raise ValueError("Process changed during measurement")
    common = first["wakes"].keys() & last["wakes"].keys()
    rate = sum(last["wakes"][k] - first["wakes"][k] for k in common) / elapsed
    return dict(pid=pid, durationSeconds=round(elapsed, 3),
                cpuPercentOfOneCore=round(100 * (last["cpu"] - first["cpu"]) / os.sysconf("SC_CLK_TCK") / elapsed, 2),
                systemGpu=[initial_gpu, gpu()] if hardware else None,
                systemPackageWatts=package_watts(energy, final_energy, elapsed),
                threads=[first["threads"], last["threads"]],
                memoryKiB=[first["memory"], last["memory"]],
                survivingThreadWakeupsPerSecond=round(rate, 2) if common else None,
                measuredWakeupThreads=len(common),
                observedNewDirectChildren=len(seen) - original if spawns else None)


def exec_count(summary):
    total = 0
    for line in summary.splitlines():
        parts = line.split()
        if not parts or parts[-1] not in ("execve", "execveat"):
            continue
        total += int(parts[0]) - (int(parts[1]) if len(parts) == 3 else 0)
    return total


def measure_execs(pid, seconds):
    # Count only. Never emit program arguments, file names or environment.
    if pid <= 1 or (PROC/str(pid)).stat().st_uid != os.getuid():
        raise ValueError("Select a process owned by the current user")
    with subprocess.Popen(["strace","-qq","-f","-c","-U","calls,errors,name",
                           "-e","trace=execve,execveat","-p",str(pid)],
                          stderr=subprocess.PIPE,text=True,start_new_session=True,
                          env=dict(os.environ,LC_ALL="C")) as tracer:
        try:
            deadline = time.monotonic()+3
            while tracer.poll() is None:
                if time.monotonic() > deadline:
                    raise ValueError("Timed out waiting for aggregate tracing")
                status = (PROC/str(pid)/"status").read_text().splitlines()
                if any(line.startswith("TracerPid:") and int(line.split()[1]) == tracer.pid for line in status):
                    break
                time.sleep(.02)
            if tracer.poll() is not None:
                raise ValueError("Aggregate tracing unavailable or denied")
            started = time.monotonic()
            time.sleep(seconds)
            if tracer.poll() is not None:
                raise ValueError("Tracing stopped before the sample ended")
        finally:
            if tracer.poll() is None:
                tracer.send_signal(signal.SIGINT)
            try:
                _, summary = tracer.communicate(timeout=3)
            except subprocess.TimeoutExpired:
                tracer.kill()
                tracer.communicate()
                raise ValueError("Timed out collecting syscall totals")
        if tracer.returncode not in (0, -signal.SIGINT) or "strace:" in summary:
            raise ValueError("Incomplete aggregate trace")
        return dict(pid=pid, durationSeconds=round(time.monotonic()-started,3),
                    successfulExecs=exec_count(summary))


def shell_pid():
    matches = []
    for path in PROC.iterdir():
        if not path.name.isdecimal():
            continue
        try:
            if path.stat().st_uid == os.getuid() and (path / "comm").read_text().strip() == "hics-qs":
                matches.append(int(path.name))
        except OSError:
            continue
    if len(matches) != 1:
        raise ValueError("Specify --pid for the shell to measure")
    return matches[0]


def shell_metrics(pid, action):
    binary = Path(os.environ.get("HICS_TEST_DATA","/usr/share/hics"))/"qs/bin/hics-qs"
    response = subprocess.check_output([binary,"ipc","--pid",str(pid),"call","sessionHealth","metrics",action],
                                       text=True,timeout=4)
    result = json.loads(response)
    if not isinstance(result,dict) or "error" in result:
        raise ValueError(str(result))
    return result


def profile(pid,args):
    if args.exec_count:
        return measure_execs(pid,args.seconds)
    before = {}
    if args.frames or args.surfaces or args.startup:
        before = shell_metrics(pid,"start" if args.frames else "snapshot")
    try:
        result = measure(pid,args.seconds,args.spawns,args.hardware)
    finally:
        if args.frames:
            after = shell_metrics(pid,"finish")
    if args.frames:
        result.update({key:after[key] for key in ("submittedFrames","frameIntervalMs")})
    if args.surfaces:
        if not args.frames:
            after = shell_metrics(pid,"snapshot")
        result["quickWindows"] = [before["quickWindows"],after["quickWindows"]]
    if args.startup:
        result["shellObserverToFirstFrameMs"] = before["shellObserverToFirstFrameMs"]
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pid", type=int)
    parser.add_argument("--seconds", type=int, default=10)
    parser.add_argument("--spawns", action="store_true", help="Count observed direct children at 200 ms intervals, a lower bound")
    parser.add_argument("--frames",action="store_true",help="Count Qt Quick frame submissions across shell windows, not display FPS")
    parser.add_argument("--surfaces",action="store_true",help="Count Qt Quick windows before and after, including hidden windows")
    parser.add_argument("--startup",action="store_true",help="Report elapsed ms from shell startup observer to first visible frame")
    parser.add_argument("--hardware", action="store_true", help="Include whole-device GPU samples and readable RAPL package counters")
    parser.add_argument("--exec-count", action="store_true", help="Separate intrusive strace count for the process and new descendants")
    args = parser.parse_args()
    if args.exec_count and (args.hardware or args.spawns or args.frames or args.surfaces or args.startup):
        parser.error("Measure exec counts separately from resource use")
    if not 1 <= args.seconds <= 300:
        parser.error("Choose 1 to 300 seconds")
    try:
        pid = args.pid if args.pid is not None else shell_pid()
        result = profile(pid,args)
        print(json.dumps(result, indent=2))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.error(str(error))
