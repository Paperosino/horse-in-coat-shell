#!/usr/bin/env python3
"""Bounded Linux desktop measurements without attaching to the shell."""
import argparse
import json
import os
from pathlib import Path
import time
import subprocess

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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pid", type=int)
    parser.add_argument("--seconds", type=int, default=10)
    parser.add_argument("--spawns", action="store_true", help="Count observed direct children at 200 ms intervals, a lower bound")
    parser.add_argument("--hardware", action="store_true", help="Include whole-device GPU samples and readable RAPL package counters")
    args = parser.parse_args()
    if not 1 <= args.seconds <= 300:
        parser.error("Choose 1 to 300 seconds")
    try:
        print(json.dumps(measure(args.pid or shell_pid(), args.seconds, args.spawns, args.hardware), indent=2))
    except (OSError, ValueError) as error:
        parser.error(str(error))
