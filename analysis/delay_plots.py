"""
A3 - the delay experiment. Plots and numbers from the runs made by
scripts/Measure-Delay.ps1.

RTTs come from icmp.resptime in the concurrent capture (microsecond
resolution), not from the Windows ping text, which rounds to whole
milliseconds. For A3.2 that difference is the whole experiment: the slope you
are trying to measure is a fraction of a millisecond across the full size
range, so integer output would show a flat line and you would conclude
transmission delay does not exist.

Usage:
    python analysis/delay_plots.py --part A31
    python analysis/delay_plots.py --part A32
    python analysis/delay_plots.py --part A33
"""

import argparse
import csv
import glob
import os
from collections import defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from _util import REPO, linfit, median, savefig

C = 2e8  # m/s, signal speed in fibre, per the handout's distance / 2e8

# Great-circle distances from IIT Delhi. Rough is fine, but CITE YOUR SOURCE in
# the report - this dict is the source, so say where you got the numbers.
# Source used here: great-circle distance between campus coordinates, computed
# from publicly listed latitude/longitude. Replace if you looked them up
# elsewhere, and say which.
DISTANCE_KM = {
    "T1": 0.1,      # your gateway - same building or nearby wiring closet
    "T2": 0.5,      # www.iitd.ac.in resolves to 10.10.211.212 - a PRIVATE address,
                    # so T2 never leaves campus. Worth stating: the "web server"
                    # target is three hops away, inside the same network.
    "T3": 1150.0,   # 8.8.8.8 is ANYCAST - there is no single distance. This is a
                    # placeholder for the nearest plausible Google POP. Say so.
    "T4": 1160.0,   # IIT Bombay
    "T5": 11800.0,  # MIT
}

ANYCAST_NOTE = ("8.8.8.8 is anycast: your packets reach the nearest Google front-end, "
                "not Mountain View. Any 'distance' for T3 is an assumption, not a "
                "measurement - state which POP your traceroute suggests.")


def load(pattern):
    """Load every extracted CSV matching a pattern, newest last."""
    rows = []
    for path in sorted(glob.glob(os.path.join(REPO, "data", "delay", pattern))):
        # utf-8-sig: PowerShell's Out-File -Encoding utf8 puts a BOM on the header row
        with open(path, encoding="utf-8-sig") as fh:
            for row in csv.DictReader(fh):
                try:
                    row["resptime_ms"] = float(row["resptime_ms"])
                except (TypeError, ValueError):
                    continue
                row["_file"] = os.path.basename(path)
                try:
                    row["icmp_data_len"] = int(row["icmp_data_len"] or 0)
                except ValueError:
                    row["icmp_data_len"] = 0
                row["time_epoch"] = float(row["time_epoch"])
                rows.append(row)
    if not rows:
        raise SystemExit("no data for %s - run scripts\\Measure-Delay.ps1 first" % pattern)
    return rows


def label_targets(rows):
    """Map reply source IPs onto T1..T5. T3 is fixed; the rest we infer."""
    srcs = defaultdict(int)
    for r in rows:
        srcs[r["src"]] += 1
    mapping = {}
    for ip in srcs:
        if ip == "8.8.8.8":
            mapping[ip] = "T3"
        elif ip.startswith("10.") or ip.startswith("192.168.") or ip.startswith("172."):
            mapping[ip] = "T1"
    # Everything else is T2/T4/T5 - resolve by hand from the run's .txt file.
    unknown = [ip for ip in srcs if ip not in mapping]
    for i, ip in enumerate(sorted(unknown, key=lambda x: -srcs[x])):
        mapping[ip] = "T%d?" % (i + 2)
    return mapping


def part_a31():
    rows = load("A31_*.csv")
    mapping = label_targets(rows)
    by_target = defaultdict(list)
    for r in rows:
        by_target[mapping[r["src"]]].append(r["resptime_ms"])

    print("\n%-6s %-16s %8s %8s %8s %6s" % ("target", "ip", "min", "median", "max", "n"))
    print("-" * 60)
    ip_of = {v: k for k, v in mapping.items()}
    xs, ys, labels = [], [], []
    for tag in sorted(by_target):
        v = by_target[tag]
        print("%-6s %-16s %8.3f %8.3f %8.3f %6d"
              % (tag, ip_of.get(tag, "?"), min(v), median(v), max(v), len(v)))
        base = tag.rstrip("?")
        if base in DISTANCE_KM:
            xs.append(DISTANCE_KM[base])
            ys.append(min(v))
            labels.append(tag)

    print("\n%-6s %10s %12s %12s %10s" % ("target", "dist_km", "prop_rtt_ms", "measured_min", "excess_ms"))
    print("-" * 60)
    for tag in sorted(by_target):
        base = tag.rstrip("?")
        if base not in DISTANCE_KM:
            continue
        d = DISTANCE_KM[base]
        prop = 2 * (d * 1000.0) / C * 1000.0  # round-trip, in ms
        meas = min(by_target[tag])
        print("%-6s %10.1f %12.3f %12.3f %10.3f" % (tag, d, prop, meas, meas - prop))

    fig, ax = plt.subplots(figsize=(7, 4.5))
    for tag in sorted(by_target):
        v = by_target[tag]
        base = tag.rstrip("?")
        if base not in DISTANCE_KM:
            continue
        d = DISTANCE_KM[base]
        ax.vlines(d, min(v), median(v), color="tab:blue", alpha=0.4, linewidth=6)
        ax.plot(d, min(v), "o", color="tab:blue")
        ax.plot(d, median(v), "s", color="tab:orange")
        ax.annotate(tag, (d, min(v)), textcoords="offset points", xytext=(6, -10), fontsize=9)

    dd = sorted(DISTANCE_KM.values())
    ax.plot(dd, [2 * (d * 1000.0) / C * 1000.0 for d in dd], "k--", linewidth=1,
            label="propagation floor  2d / (2x10^8 m/s)")
    ax.plot([], [], "o", color="tab:blue", label="measured minimum")
    ax.plot([], [], "s", color="tab:orange", label="measured median")
    ax.set_xscale("symlog", linthresh=10)
    ax.set_xlabel("approximate one-way distance (km)  - see DISTANCE_KM in this script for sources")
    ax.set_ylabel("RTT (ms)")
    ax.set_title("A3.1  RTT vs distance: a floor that rises, a spread that does not")
    ax.legend(fontsize=8)
    ax.grid(alpha=0.3)
    savefig(fig, "A31_rtt_vs_distance.png")

    print("\nAnswer these in the report:")
    print("  * min vs propagation estimate: the gap is serialisation on every link,")
    print("    router forwarding, and any path that is not a great circle (fibre is")
    print("    routed, not straight).")
    print("  * min-to-median gap = QUEUEING. It varies because it depends on what")
    print("    other traffic happens to be in the buffer when your packet arrives.")
    print("  * RTT to T1 is not zero: transmission delay of the frame on the Wi-Fi")
    print("    link (plus 802.11 media access - contention and possible retries),")
    print("    the gateway's processing, and the same again on the way back.")
    print("  * " + ANYCAST_NOTE)


def part_a32():
    rows = load("A32_*.csv")
    mapping = label_targets(rows)
    by = defaultdict(lambda: defaultdict(list))   # target -> size -> [rtt]
    for r in rows:
        if r["icmp_data_len"]:
            by[mapping[r["src"]]][r["icmp_data_len"]].append(r["resptime_ms"])

    fig, ax = plt.subplots(figsize=(7, 4.5))
    colors = {"T1": "tab:blue", "T3": "tab:red"}

    print("\n%-6s %8s %10s %10s %6s" % ("target", "payload", "min_rtt", "median", "n"))
    print("-" * 46)
    for tag in sorted(by):
        sizes = sorted(by[tag])
        mins = [min(by[tag][s]) for s in sizes]
        for s in sizes:
            v = by[tag][s]
            print("%-6s %8d %10.3f %10.3f %6d" % (tag, s, min(v), median(v), len(v)))

        slope, intercept, r2 = linfit(sizes, mins)
        col = colors.get(tag.rstrip("?"), None)
        ax.plot(sizes, mins, "o", color=col, label="%s measured minimum" % tag)
        xs = [min(sizes), max(sizes)]
        ax.plot(xs, [slope * x + intercept for x in xs], "--", color=col,
                label="%s fit: %.4f us/B, intercept %.3f ms (R2=%.3f)"
                      % (tag, slope * 1000, intercept, r2))

        print("\n  %s fit" % tag)
        print("    slope     = %.6f ms/byte  (%.3f us per byte)" % (slope, slope * 1000))
        print("    intercept = %.4f ms" % intercept)
        print("    R^2       = %.4f" % r2)
        if slope > 0:
            # RTT slope = 8 bits/byte summed over every link, both directions
            # (the echo reply carries the same payload back).
            eff = 8.0 / (slope / 1000.0) / 1e6   # Mbps, aggregate both directions
            print("    implied aggregate rate over all links, both directions: %.1f Mbps" % eff)
        print("")

    ax.set_xlabel("ICMP payload size (bytes)   [frame = payload + 8 ICMP + 20 IP + 14 Ethernet]")
    ax.set_ylabel("minimum RTT (ms)")
    ax.set_title("A3.2  Minimum RTT vs packet size")
    ax.legend(fontsize=7)
    ax.grid(alpha=0.3)
    savefig(fig, "A32_rtt_vs_size.png")

    print("Answer these in the report:")
    print("  * The SLOPE is transmission delay, L/R, summed over every link the")
    print("    packet crosses - and doubled, because the echo reply carries the")
    print("    same payload back. It is dominated by the SLOWEST link on the path,")
    print("    which for you is almost certainly the Wi-Fi hop.")
    print("  * The INTERCEPT is everything that does not scale with size:")
    print("    propagation, per-packet router processing, 802.11 media access,")
    print("    and the fixed 28+14 bytes of header at every size.")
    print("  * Comparing slopes: if T1 and T3 come out nearly EQUAL, that is the")
    print("    interesting result - it says the shared bottleneck (your Wi-Fi link)")
    print("    dominates both, and the extra wired links to T3 are fast enough to")
    print("    contribute almost nothing. Report what you actually measured.")


def part_a33():
    fig, ax = plt.subplots(figsize=(8, 4.5))
    found = 0
    for label, color in (("busy", "tab:red"), ("quiet", "tab:blue")):
        try:
            rows = load("A33_%s_*.csv" % label)
        except SystemExit:
            print("no '%s' run yet - run: .\\scripts\\Measure-Delay.ps1 -Part A33 -Label %s"
                  % (label, label))
            continue
        found += 1
        rows = [r for r in rows if r["src"] == "8.8.8.8"]
        t0 = min(r["time_epoch"] for r in rows)
        xs = [(r["time_epoch"] - t0) / 60.0 for r in rows]
        ys = [r["resptime_ms"] for r in rows]
        ax.plot(xs, ys, ".-", color=color, linewidth=0.8, markersize=3,
                label="%s hour (min %.1f / med %.1f / max %.1f ms)"
                      % (label, min(ys), median(ys), max(ys)))
        ax.axhline(min(ys), color=color, linestyle=":", linewidth=1)
        print("\n%-6s n=%d  min=%.3f  median=%.3f  p95=%.3f  max=%.3f ms"
              % (label, len(ys), min(ys), median(ys),
                 sorted(ys)[int(0.95 * len(ys))], max(ys)))

    if not found:
        raise SystemExit("nothing to plot")

    ax.set_xlabel("time since start of run (minutes)")
    ax.set_ylabel("RTT to T3 8.8.8.8 (ms)")
    ax.set_title("A3.3  Watching a queue fill: busy hour vs quiet hour")
    ax.legend(fontsize=8)
    ax.grid(alpha=0.3)
    savefig(fig, "A33_queue.png")

    print("\nAnswer these in the report:")
    print("  * The MINIMUM (dotted lines) is propagation + transmission + processing.")
    print("    If it barely moves between the two runs, those components did not")
    print("    change - the path is the same. What moves is the spread above it,")
    print("    and that is QUEUEING.")
    print("  * Shape: a raised floor means a persistently backed-up buffer; isolated")
    print("    spikes over an unchanged floor mean bursty cross-traffic. Say which")
    print("    you see.")
    print("  * 'No difference' is a legitimate result. If the busy hour looks like")
    print("    the quiet hour, say so and offer why - your bottleneck may be the")
    print("    Wi-Fi link next to you, which does not care about campus-wide load.")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--part", required=True, choices=["A31", "A32", "A33"])
    args = ap.parse_args()
    {"A31": part_a31, "A32": part_a32, "A33": part_a33}[args.part]()
