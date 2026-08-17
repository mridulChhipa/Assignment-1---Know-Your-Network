"""
A2.2 - merges the per-location Wi-Fi surveys into the numbers the handout asks
for, plus a channel-occupancy plot.

Usage:
    python analysis/wifi_summary.py
"""

import csv
import glob
import os
from collections import defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from _util import REPO, outdir, savefig

NON_OVERLAPPING_24 = {1, 6, 11}


def main():
    files = sorted(glob.glob(os.path.join(REPO, "data", "wifi", "*.csv")))
    if not files:
        raise SystemExit("no surveys in data/wifi/ - run scripts\\Survey-WiFi.ps1 "
                         "at three locations first")

    rows = []
    for path in files:
        with open(path, encoding="utf-8-sig") as fh:
            for r in csv.DictReader(fh):
                r["Channel"] = int(r["Channel"])
                rows.append(r)

    locations = sorted({r["Location"] for r in rows})
    if len(locations) < 3:
        print("WARNING: only %d location(s) surveyed - A2.2 requires at least three.\n"
              % len(locations))

    by_loc = defaultdict(list)
    for r in rows:
        by_loc[r["Location"]].append(r)

    print("%-34s %8s %8s %10s %10s" % ("location", "BSSIDs", "SSIDs", "2.4GHz", "off-1/6/11"))
    print("-" * 74)
    for loc in locations:
        rs = by_loc[loc]
        two = [r for r in rs if r["Channel"] <= 14]
        bad = [r for r in two if r["Channel"] not in NON_OVERLAPPING_24]
        print("%-34s %8d %8d %10d %10d"
              % (loc[:34], len({r["BSSID"] for r in rs}),
                 len({r["SSID"] for r in rs}), len(two), len(bad)))

    all_bssid = {r["BSSID"] for r in rows}
    print("\ndistinct BSSIDs across all locations: %d" % len(all_bssid))

    # A2.2 asks how many distinct ACCESS POINTS you saw, which is not the BSSID
    # count. One physical AP advertises a separate BSSID per SSID per radio, and
    # those differ only in the last octet or two. Grouping by the first five
    # octets gives a defensible estimate of physical APs - say in the report that
    # it is an estimate and why.
    radios = defaultdict(set)
    for r in rows:
        radios[":".join(r["BSSID"].split(":")[:5])].add(r["BSSID"])
    print("estimated physical APs (BSSIDs grouped by first 5 octets): %d" % len(radios))
    multi = {k: v for k, v in radios.items() if len(v) > 1}
    if multi:
        print("  virtual BSSIDs sharing one radio:")
        for prefix, bssids in sorted(multi.items(), key=lambda kv: -len(kv[1]))[:6]:
            print("    %s:xx -> %d BSSIDs" % (prefix, len(bssids)))

    # Bss Load, where the AP advertises it: a direct measure of how busy that
    # radio is. This is the strongest wireless evidence available for an A5
    # finding, because it is the AP's own number, not our inference.
    busy = [r for r in rows if str(r.get("ChannelUtilPct", "")).strip().isdigit()]
    if busy:
        busy.sort(key=lambda r: -int(r["ChannelUtilPct"]))
        print("\nmost congested radios (AP-advertised channel utilisation):")
        print("%-20s %-8s %-8s %-6s %-8s %s" % ("BSSID", "band", "channel", "util%", "stations", "location"))
        print("-" * 78)
        for r in busy[:8]:
            print("%-20s %-8s %-8s %-6s %-8s %s"
                  % (r["BSSID"], r["Band"], r["Channel"], r["ChannelUtilPct"],
                     r.get("ConnectedStations", ""), r["Location"][:24]))

    # Which SSIDs are campus-wide and which are local to one building?
    ssid_locs = defaultdict(set)
    for r in rows:
        ssid_locs[r["SSID"]].add(r["Location"])
    print("\n%-30s %-8s %s" % ("SSID", "sites", "scope"))
    print("-" * 74)
    for ssid, locs in sorted(ssid_locs.items(), key=lambda kv: -len(kv[1])):
        scope = "campus-wide" if len(locs) == len(locations) else "local: " + ", ".join(sorted(locs))
        print("%-30s %-8d %s" % (ssid[:30], len(locs), scope[:34]))

    # Channel occupancy - the overlap question, made visual.
    fig, axes = plt.subplots(1, 2, figsize=(11, 4))
    for ax, (title, lo, hi) in zip(axes, [("2.4 GHz", 1, 14), ("5 GHz", 15, 200)]):
        chans = defaultdict(int)
        for r in rows:
            if lo <= r["Channel"] <= hi:
                chans[r["Channel"]] += 1
        if not chans:
            ax.set_visible(False)
            continue
        ks = sorted(chans)
        colors = ["tab:green" if (k in NON_OVERLAPPING_24 or lo > 14) else "tab:red" for k in ks]
        ax.bar([str(k) for k in ks], [chans[k] for k in ks], color=colors)
        ax.set_title("%s channel occupancy" % title)
        ax.set_xlabel("channel" + ("  (red = overlapping, not 1/6/11)" if lo == 1 else ""))
        ax.set_ylabel("radios seen")
        ax.grid(alpha=0.3, axis="y")
    fig.suptitle("A2.2  Access points by channel, all surveyed locations")
    savefig(fig, "A22_channels.png")

    out = os.path.join(outdir("analysis", "out"), "wifi_all.csv")
    with open(out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    print("\nwrote %s  <- this is what you paste into the class map spreadsheet" % out)


if __name__ == "__main__":
    main()
