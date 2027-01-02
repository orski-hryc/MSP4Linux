#!/usr/bin/env python3
"""Measure memory and CPU of a running game. Usage: tests/profile.py [PREFIX] [SECONDS]
       tests/profile.py --watch [PREFIX] [SECONDS]   one line every SECONDS until the game closes

Memory is PSS: shared pages are split between the processes that use them, so
the sum is the real total. CPU is in percent of one core. Only reads /proc and /sys.
--watch finds out what changes when the game gets slow. "low 4G" is the memory in
use below 4 GB: the game is a 32-bit program and cannot use more than that.
"""
import collections, glob, os, sys, time

watching = "--watch" in sys.argv
if watching:
    sys.argv.remove("--watch")
prefix = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/share/msp/prefix")
seconds = float(sys.argv[2]) if len(sys.argv) > 2 else 20
tick = os.sysconf("SC_CLK_TCK")


def read(pid, name):
    with open(f"/proc/{pid}/{name}", "rb") as f:
        return f.read()


def processes():
    want = b"WINEPREFIX=" + os.fsencode(prefix)
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            if want in read(pid, "environ").split(b"\0"):
                cmd = read(pid, "cmdline").replace(b"\0", b" ").decode(errors="replace")
                if "profile.py" in cmd:
                    continue
                group = ("game" if "MovieStarPlanet.exe" in cmd else
                         "embedded browser" if "BrowserSubprocess" in cmd else
                         "wineserver" if "wineserver" in cmd else "Wine services")
                stat = read(pid, "stat").rsplit(b")", 1)[1].split()
                yield pid, group, (int(stat[11]) + int(stat[12])) / tick
        except OSError:
            pass


def pss(pid):
    try:
        for line in read(pid, "smaps_rollup").splitlines():
            if line.startswith(b"Pss:"):
                return int(line.split()[1]) / 1024
    except OSError:
        pass
    return 0



def low_memory(pid):
    """MB mapped below 4 GB, without address space that is only reserved."""
    total = 0
    for line in read(pid, "maps").splitlines():
        span, mode = line.split()[:2]
        a, b = (int(x, 16) for x in span.split(b"-"))
        if b <= 1 << 32 and mode != b"---p":
            total += b - a
    return total / 2**20


def first_number(pattern):
    for path in sorted(glob.glob(pattern)):
        try:
            with open(path) as f:
                return int(f.read())
        except (OSError, ValueError):
            pass
    return 0


def swap_used():
    with open("/proc/meminfo") as f:
        m = {k: int(v.split()[0]) for k, v in (line.split(":") for line in f)}
    return (m["SwapTotal"] - m["SwapFree"]) / 1024


def watch():
    print("    time | game CPU%  RAM MB  low 4G  threads | browser CPU%  RAM MB | "
          "wineserver CPU% | swap MB  GPU MHz  throttled", flush=True)
    before, start = {p: c for p, _, c in processes()}, time.time()
    throttle = "/sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_count"
    throttled = first_number(throttle)
    while before:
        time.sleep(seconds)
        now, after = time.time(), list(processes())
        ram, cpu, low, threads = collections.Counter(), collections.Counter(), 0, 0
        for p, g, c in after:
            ram[g] += pss(p)
            cpu[g] += (c - before.get(p, c)) / (now - start) * 100
            if g == "game":
                try:
                    low = max(low, low_memory(p))
                    threads += len(os.listdir(f"/proc/{p}/task"))
                except OSError:
                    pass
        t = first_number(throttle)
        b = "embedded browser"
        print(f"{time.strftime('%H:%M:%S')} | {cpu['game']:9.0f} {ram['game']:7.0f} {low:7.0f} {threads:8} | "
              f"{cpu[b]:12.0f} {ram[b]:7.0f} | {cpu['wineserver']:15.0f} | {swap_used():7.0f} "
              f"{first_number('/sys/class/drm/card*/gt_act_freq_mhz'):8} {t - throttled:10}", flush=True)
        before, start, throttled = {p: c for p, _, c in after}, now, t


if watching:
    if not any(True for _ in processes()):
        sys.exit(f"nothing is running in {prefix}")
    try:
        watch()
    except KeyboardInterrupt:
        pass
    sys.exit()

before = {p: c for p, _, c in processes()}
if not before:
    sys.exit(f"nothing is running in {prefix}")
start = time.time()
time.sleep(seconds)
after = list(processes())
took = time.time() - start
ram, cpu, n = collections.Counter(), collections.Counter(), collections.Counter()
for p, g, c in after:
    ram[g] += pss(p); cpu[g] += (c - before.get(p, c)) / took * 100; n[g] += 1
print(f"{'':18}{'procs':>6}{'RAM MB':>8}{'CPU %':>7}")
for g in ram:
    print(f"{g:18}{n[g]:6}{ram[g]:8.0f}{cpu[g]:7.0f}")
print(f"{'total':18}{sum(n.values()):6}{sum(ram.values()):8.0f}{sum(cpu.values()):7.0f}")
