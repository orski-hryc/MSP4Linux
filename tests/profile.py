#!/usr/bin/env python3
"""Measure memory and CPU of a running game. Usage: tests/profile.py [PREFIX] [SECONDS]

Memory is PSS: shared pages are split between the processes that use them, so
the sum is the real total. CPU is in percent of one core. Only reads /proc.
"""
import collections, os, sys, time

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
