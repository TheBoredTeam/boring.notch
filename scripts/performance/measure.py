#!/usr/bin/env python3
from __future__ import annotations

import argparse
import ctypes
import re
import subprocess
import sys
import time
from dataclasses import dataclass

APP = re.compile(r"^(?P<bundle>/.*?/Sakina\.app)/Contents/MacOS/Sakina(?: |$)")
MEGABYTE = 1024 * 1024
GROWTH_LIMIT = 20


@dataclass(frozen=True)
class Limit:
    cpu: float
    memory: float


LIMITS = {
    "idle": Limit(cpu=0.5, memory=120),
    "music": Limit(cpu=3, memory=150),
    "radio": Limit(cpu=3, memory=150),
    "open": Limit(cpu=10, memory=200),
}


class Usage(ctypes.Structure):
    _fields_ = [
        ("uuid", ctypes.c_uint8 * 16),
        ("user_time", ctypes.c_uint64),
        ("system_time", ctypes.c_uint64),
        ("package_idle_wakeups", ctypes.c_uint64),
        ("interrupt_wakeups", ctypes.c_uint64),
        ("pageins", ctypes.c_uint64),
        ("wired_size", ctypes.c_uint64),
        ("resident_size", ctypes.c_uint64),
        ("footprint", ctypes.c_uint64),
        ("start_time", ctypes.c_uint64),
        ("exit_time", ctypes.c_uint64),
    ]


class Timebase(ctypes.Structure):
    _fields_ = [("numerator", ctypes.c_uint32), ("denominator", ctypes.c_uint32)]


@dataclass(frozen=True)
class Sample:
    start: int
    cpu_seconds: float
    wakeups: int
    memory: float


def read(pid: int) -> Sample | None:
    system = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    usage = Usage()
    if system.proc_pid_rusage(pid, 0, ctypes.byref(usage)) != 0:
        return None
    timebase = Timebase()
    system.mach_timebase_info(ctypes.byref(timebase))
    ticks = usage.user_time + usage.system_time
    return Sample(
        start=usage.start_time,
        cpu_seconds=ticks * timebase.numerator / timebase.denominator / 1e9,
        wakeups=usage.package_idle_wakeups + usage.interrupt_wakeups,
        memory=usage.footprint / MEGABYTE,
    )


def processes() -> dict[int, str]:
    listing = subprocess.run(
        ["/bin/ps", "-axww", "-o", "pid=,command="], check=True, capture_output=True, text=True
    ).stdout
    rows = (line.strip().split(maxsplit=1) for line in listing.splitlines())
    return {int(row[0]): row[1] for row in rows if len(row) == 2}


def find_app(running: dict[int, str], pid: int | None) -> tuple[int, str]:
    apps = {
        number: match["bundle"]
        for number, command in running.items()
        if (match := APP.match(command)) and pid in (None, number)
    }
    if not apps:
        raise ValueError("Sakina is not running" if pid is None else f"Process {pid} is not Sakina")
    if len(apps) > 1:
        choices = ", ".join(f"{number} ({bundle})" for number, bundle in apps.items())
        raise ValueError(f"More than one Sakina is running, choose one with --pid: {choices}")
    return next(iter(apps.items()))


def helpers(running: dict[int, str], pid: int, bundle: str) -> dict[int, str]:
    twins = [
        number
        for number, command in running.items()
        if number != pid and (match := APP.match(command)) and match["bundle"] == bundle
    ]
    if twins:
        raise ValueError(f"{bundle} is running more than once, so its helpers cannot be told apart")
    prefixes = (f"{bundle}/", f"/usr/bin/perl {bundle}/")
    return {
        number: command
        for number, command in running.items()
        if number != pid and command.startswith(prefixes)
    }


@dataclass(frozen=True)
class Result:
    seconds: float
    cpu: float
    memory: float
    wakeups: float


def used(samples: list[dict[int, Sample]]) -> tuple[float, int]:
    cpu, wakeups = 0.0, 0
    for before, after in zip(samples, samples[1:]):
        for pid, then in before.items():
            if pid not in after or after[pid].start != then.start:
                raise ValueError(f"Helper {pid} quit during the measurement, measure again")
        for pid, now in after.items():
            then = before.get(pid)
            cpu += now.cpu_seconds - (then.cpu_seconds if then else 0)
            wakeups += now.wakeups - (then.wakeups if then else 0)
    return cpu, wakeups


def summarize(samples: list[dict[int, Sample]], seconds: float) -> Result:
    cpu, wakeups = used(samples)
    return Result(
        seconds=seconds,
        cpu=100 * cpu / seconds,
        memory=max(sum(sample.memory for sample in group.values()) for group in samples),
        wakeups=wakeups / seconds,
    )


def failures(result: Result, limit: Limit, start_memory: float | None) -> list[str]:
    found = []
    if result.cpu > limit.cpu:
        found.append(f"CPU is over {limit.cpu:g}%")
    if result.memory > limit.memory:
        found.append(f"Memory is over {limit.memory:g} MB")
    if start_memory is not None and result.memory > start_memory + GROWTH_LIMIT:
        found.append(f"Memory grew more than {GROWTH_LIMIT} MB from {start_memory:g} MB")
    return found


def measure(pid: int, bundle: str, seconds: float, interval: float) -> Result:
    def sample() -> dict[int, Sample]:
        app = read(pid)
        if app is None:
            raise ValueError("Sakina quit during the measurement")
        others = ((number, read(number)) for number in helpers(processes(), pid, bundle))
        return {pid: app, **{number: found for number, found in others if found}}

    start = time.monotonic()
    samples = [sample()]
    while True:
        left = seconds - (time.monotonic() - start)
        time.sleep(max(0, min(interval, left)))
        samples.append(sample())
        elapsed = time.monotonic() - start
        if elapsed >= seconds:
            return summarize(samples, elapsed)


def positive(text: str) -> float:
    value = float(text)
    if not 0 < value < float("inf"):
        raise argparse.ArgumentTypeError("must be more than 0")
    return value


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Measure a running Sakina and its helpers without changing them. "
        "Put Sakina in the chosen state first."
    )
    parser.add_argument("state", choices=LIMITS, help="what Sakina is doing during the measurement")
    parser.add_argument("--seconds", type=positive, default=60)
    parser.add_argument("--interval", type=positive, default=5)
    parser.add_argument("--pid", type=int, help="needed when more than one Sakina is running")
    parser.add_argument("--start-memory", type=positive, help="MB measured earlier, to check for growth")
    args = parser.parse_args()

    try:
        pid, bundle = find_app(processes(), args.pid)
        print(f"Measuring {bundle} ({pid}) for {args.seconds:g} s, state: {args.state}")
        result = measure(pid, bundle, args.seconds, args.interval)
    except ValueError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2

    limit = LIMITS[args.state]
    print(f"CPU, one core:    {result.cpu:.2f}% on average (limit {limit.cpu:g}%)")
    print(f"Memory:           {result.memory:.2f} MB at most (limit {limit.memory:g} MB)")
    print(f"Wake-ups:         {result.wakeups:.1f} per second")
    found = failures(result, limit, args.start_memory)
    print("\n".join(f"FAIL: {failure}" for failure in found) or "PASS")
    return 1 if found else 0


if __name__ == "__main__":
    raise SystemExit(main())
