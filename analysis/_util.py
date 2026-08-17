"""Shared helpers for the COL334 A1 analysis scripts."""

import os
import shutil
import subprocess
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

WIRESHARK_DIRS = [
    r"C:\Program Files\Wireshark",
    r"C:\Program Files (x86)\Wireshark",
    "/usr/bin",
    "/Applications/Wireshark.app/Contents/MacOS",
]

# Every emitter in netlab_gen.py talks to this host, so it anchors the B2 hunt.
LAB_SERVER = "168.144.154.92"

TARGET_NAMES = {"T3": "8.8.8.8"}


def tool(name):
    """Locate a Wireshark CLI tool whether or not it is on PATH."""
    found = shutil.which(name)
    if found:
        return found
    for d in WIRESHARK_DIRS:
        for cand in (os.path.join(d, name + ".exe"), os.path.join(d, name)):
            if os.path.isfile(cand):
                return cand
    sys.exit("%s not found. Install Wireshark, or add it to PATH." % name)


def tshark(args, check=True):
    """Run tshark and return stdout as a list of lines."""
    cmd = [tool("tshark")] + args
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if check and proc.returncode != 0 and not proc.stdout:
        sys.stderr.write("tshark failed: %s\n%s\n" % (" ".join(cmd), proc.stderr))
    return [ln for ln in proc.stdout.splitlines() if ln.strip()]


def fields(pcap, display_filter, field_list, extra=None):
    """tshark -T fields, returned as a list of tuples."""
    args = ["-r", pcap, "-T", "fields", "-E", "separator=|"]
    if display_filter:
        args += ["-Y", display_filter]
    for f in field_list:
        args += ["-e", f]
    if extra:
        args += extra
    return [tuple(ln.split("|")) for ln in tshark(args)]


def count(pcap, display_filter):
    """How many frames a display filter returns - the number B2 asks you to report."""
    return len(fields(pcap, display_filter, ["frame.number"]))


def percentile(values, pct):
    """Nearest-rank percentile; avoids a numpy dependency for the simple cases."""
    if not values:
        return float("nan")
    s = sorted(values)
    k = max(0, min(len(s) - 1, int(round((pct / 100.0) * len(s) + 0.5)) - 1))
    return s[k]


def median(values):
    if not values:
        return float("nan")
    s = sorted(values)
    n = len(s)
    return s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2.0


def linfit(xs, ys):
    """Least-squares slope and intercept, plus R^2. Pure Python."""
    n = len(xs)
    if n < 2:
        return float("nan"), float("nan"), float("nan")
    mx = sum(xs) / n
    my = sum(ys) / n
    sxx = sum((x - mx) ** 2 for x in xs)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    if sxx == 0:
        return float("nan"), float("nan"), float("nan")
    slope = sxy / sxx
    intercept = my - slope * mx
    ss_tot = sum((y - my) ** 2 for y in ys)
    ss_res = sum((y - (slope * x + intercept)) ** 2 for x, y in zip(xs, ys))
    r2 = 1 - ss_res / ss_tot if ss_tot else float("nan")
    return slope, intercept, r2


def outdir(*parts):
    path = os.path.join(REPO, *parts)
    os.makedirs(path, exist_ok=True)
    return path


def savefig(fig, name):
    """Figures go to analysis/figures/, which is what the report pulls from."""
    path = os.path.join(outdir("analysis", "figures"), name)
    fig.savefig(path, dpi=160, bbox_inches="tight")
    print("  wrote %s" % path)
    return path
