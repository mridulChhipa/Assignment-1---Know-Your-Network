"""
B1 - two days, two devices.

Reads the twelve submission captures and produces:

  PL1  window (D1W1 .. D2W3) vs RTT median and p95 to T1 and T3, one line per teammate
  PL2  window band (W1/W2/W3) vs RTT p95, grouped bars per teammate
  Q2   the biggest non-workload consumer of bytes on each device

RTTs are read from icmp.resptime in the capture itself. T1 differs per window
(the gateway changes when you move), so it is recovered from the snapshot
scripts/Run-Window.ps1 wrote alongside each capture.

Usage:
    python analysis/window_rtt.py
"""

import glob
import os
import re
from collections import defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from _util import LAB_SERVER, REPO, fields, median, percentile, savefig, tshark

CAP_RE = re.compile(r"^(?P<roll>[A-Z0-9]+)_D(?P<day>[12])_W(?P<win>[123])\.pcapng$")
WINDOW_ORDER = ["D1W1", "D1W2", "D1W3", "D2W1", "D2W2", "D2W3"]


def gateway_for(stem):
    """Recover the gateway used during that window from the snapshot file."""
    snap = os.path.join(REPO, "data", "windows", stem + ".txt")
    if os.path.isfile(snap):
        with open(snap, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.search(r"Gateway \(T1\)\s*:\s*(\S+)", line)
                if m:
                    return m.group(1)
    return None


def rtts(pcap, src):
    out = []
    for row in fields(pcap, "icmp.type==0 && ip.src==%s" % src, ["icmp.resptime"]):
        try:
            out.append(float(row[0]))
        except (ValueError, IndexError):
            pass
    return out


def top_talkers(pcap, n=8):
    """Statistics -> Conversations, for Q2. Bytes per remote IP endpoint."""
    lines = tshark(["-r", pcap, "-q", "-z", "endpoints,ip"])
    rows = []
    for ln in lines:
        parts = ln.split()
        if len(parts) >= 3 and re.match(r"^\d+\.\d+\.\d+\.\d+$", parts[0]):
            try:
                rows.append((parts[0], int(parts[2])))
            except ValueError:
                pass
    rows.sort(key=lambda r: -r[1])
    return rows[:n]


def main():
    caps = sorted(glob.glob(os.path.join(REPO, "captures", "*.pcapng")))
    if not caps:
        raise SystemExit("no captures found in captures/")

    # roll -> window -> {target -> [rtt]}
    data = defaultdict(lambda: defaultdict(dict))
    talkers = {}

    for path in caps:
        name = os.path.basename(path)
        m = CAP_RE.match(name)
        if not m:
            print("skipping %s - does not match <ROLL>_D<d>_W<w>.pcapng" % name)
            continue
        roll, day, win = m.group("roll"), m.group("day"), m.group("win")
        key = "D%sW%s" % (day, win)
        stem = name[:-len(".pcapng")]

        gw = gateway_for(stem)
        print("\n%s  (gateway %s)" % (name, gw or "UNKNOWN - snapshot missing"))

        t3 = rtts(path, "8.8.8.8")
        t1 = rtts(path, gw) if gw else []
        data[roll][key] = {"T1": t1, "T3": t3}

        for tag, v in (("T1", t1), ("T3", t3)):
            if v:
                print("  %s  n=%-4d median=%7.3f  p95=%7.3f  max=%7.3f ms"
                      % (tag, len(v), median(v), percentile(v, 95), max(v)))
            else:
                print("  %s  no echo replies - does this target drop ICMP? Say so in the report." % tag)

        talkers[(roll, key)] = top_talkers(path)

    rolls = sorted(data)

    # --- PL1 ---------------------------------------------------------------
    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5), sharex=True)
    for ax, tag in zip(axes, ["T1", "T3"]):
        for roll in rolls:
            med = [median(data[roll].get(w, {}).get(tag, [])) for w in WINDOW_ORDER]
            p95 = [percentile(data[roll].get(w, {}).get(tag, []), 95) for w in WINDOW_ORDER]
            line, = ax.plot(WINDOW_ORDER, med, "o-", label="%s median" % roll)
            ax.plot(WINDOW_ORDER, p95, "s--", color=line.get_color(), alpha=0.7,
                    label="%s p95" % roll)
        ax.set_title("RTT to %s" % tag)
        ax.set_xlabel("capture window")
        ax.set_ylabel("RTT (ms)")
        ax.grid(alpha=0.3)
        ax.legend(fontsize=8)
    fig.suptitle("PL1  RTT median and p95 per capture window, both devices")
    savefig(fig, "PL1_rtt_per_window.png")

    # --- PL2 ---------------------------------------------------------------
    bands = ["W1", "W2", "W3"]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    series = [(roll, day) for roll in rolls for day in ("1", "2")]
    width = 0.8 / max(1, len(series))
    for i, (roll, day) in enumerate(series):
        vals = []
        for b in bands:
            v = data[roll].get("D%s%s" % (day, b), {}).get("T3", [])
            vals.append(percentile(v, 95) if v else 0)
        xs = [j + i * width - 0.4 + width / 2 for j in range(len(bands))]
        ax.bar(xs, vals, width=width, label="%s  D%s" % (roll, day))
    ax.set_xticks(range(len(bands)))
    ax.set_xticklabels(["W1 08-11", "W2 13-16", "W3 20-23"])
    ax.set_xlabel("capture window band")
    ax.set_ylabel("RTT p95 to T3 (ms)")
    ax.set_title("PL2  Tail latency by time of day, both devices, both days")
    ax.legend(fontsize=8)
    ax.grid(alpha=0.3, axis="y")
    savefig(fig, "PL2_p95_by_band.png")

    # --- Q1 / Q2 ------------------------------------------------------------
    print("\n" + "=" * 70)
    print("Q1  worst window per device (by p95 to T3):")
    for roll in rolls:
        worst = max(WINDOW_ORDER,
                    key=lambda w: percentile(data[roll].get(w, {}).get("T3", [0]), 95))
        print("  %s : %s  (p95 %.3f ms)"
              % (roll, worst, percentile(data[roll].get(worst, {}).get("T3", [0]), 95)))
    print("  If you both peak in the SAME window, the congestion is shared - it is")
    print("  upstream of both of you (campus uplink or beyond). If you peak in")
    print("  DIFFERENT windows, the bottleneck is local to each device: your own")
    print("  Wi-Fi cell, your own AP, your own building.")

    print("\nQ2  biggest byte consumers per device/window (exclude the lab server %s,"
          % LAB_SERVER)
    print("    which is our own generated workload - everything else is uninvited):")
    for (roll, key), rows in sorted(talkers.items()):
        print("\n  %s %s" % (roll, key))
        for ip, byts in rows:
            note = "  <- netlab_gen, our workload" if ip == LAB_SERVER else ""
            print("    %-16s %12s bytes%s" % (ip, "{:,}".format(byts), note))
    print("\n  Name the top non-lab-server talker with a reverse lookup and say what")
    print("  it is: OS telemetry, a cloud-sync client, a browser tab you forgot.")
    print("  That is the answer to 'what is your laptop doing when you are not looking'.")


if __name__ == "__main__":
    main()
