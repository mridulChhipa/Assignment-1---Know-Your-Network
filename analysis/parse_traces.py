"""
A2.1 - the router hunt.

Parses the raw `tracert -d` output written by scripts/Trace-All.ps1 into:

  * hop_table.csv    one row per distinct internal hop, as the handout's table
  * edges.csv        observed adjacencies (hop N -> hop N+1)
  * topology.dot     the internal topology graph, for Graphviz

A hop that appears in EVERY trace is doing a different job from one that
appears in two; a hop at position 2 in one trace and 3 in another sits off a
different access layer. Both facts fall out of the table below, but the
interpretation is yours to write - the "role" column here is a first guess.

Usage:
    python analysis/parse_traces.py --dir data/traces/20260817_0930
"""

import argparse
import csv
import glob
import ipaddress
import os
import re
from collections import defaultdict

from _util import REPO, median, outdir

HOP_RE = re.compile(
    r"^\s*(\d+)\s+(.*?)\s+((?:\d{1,3}\.){3}\d{1,3})\s*$"
)
TIMEOUT_RE = re.compile(r"^\s*(\d+)\s+(\*\s+){2,}\*")
MS_RE = re.compile(r"(<?\d+)\s*ms")


def parse_trace(path):
    """Return (host, resolved, hops, silent, location)."""
    host = resolved = location = ""
    hops, silent = [], []
    # utf-8-sig, because PowerShell 5.1's Out-File -Encoding utf8 writes a BOM
    # and it lands on the first line - which is the one carrying the hostname.
    with open(path, encoding="utf-8-sig", errors="replace") as fh:
        for line in fh:
            if line.startswith("# host:"):
                host = line.split(":", 1)[1].strip()
                continue
            if line.startswith("# resolved:"):
                resolved = line.split(":", 1)[1].strip()
                continue
            if line.startswith("# from:"):
                location = line.split(":", 1)[1].split("  gw=")[0].strip()
                continue
            if line.startswith("#"):
                continue

            m = HOP_RE.match(line.rstrip())
            if m:
                pos = int(m.group(1))
                rtts = []
                for raw in MS_RE.findall(m.group(2)):
                    rtts.append(float(raw.lstrip("<")))
                hops.append((pos, m.group(3), rtts))
                continue

            t = TIMEOUT_RE.match(line)
            if t:
                silent.append(int(t.group(1)))
    return host, resolved, hops, silent, location


def guess_role(ip, n_traces, total_traces, positions, rtt):
    """First-pass heuristic. Sanity-check every one of these by hand."""
    addr = ipaddress.ip_address(ip)
    minpos = min(positions)
    if minpos == 1:
        return "default gateway / access router (hop 1)"
    if not addr.is_private:
        if n_traces >= 0.5 * total_traces:
            return "first public hop - upstream provider (confirm with RDAP)"
        return "public - off campus"
    if n_traces >= 0.9 * total_traces:
        return "campus core / border - on nearly every path"
    if len(set(positions)) > 1:
        return "aggregation - varying position across traces"
    if rtt is not None and rtt < 2:
        return "building / distribution switch (sub-2ms)"
    return "internal router"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True, nargs="+",
                    help="one or more data/traces/<stamp> directories; pass every "
                         "location you surveyed to build one combined topology")
    args = ap.parse_args()

    files = []
    for d in args.dir:
        tdir = d if os.path.isabs(d) else os.path.join(REPO, d)
        got = sorted(f for f in glob.glob(os.path.join(tdir, "*.txt"))
                     if not os.path.basename(f).startswith("_"))
        if not got:
            print("warning: no trace files in %s" % tdir)
        files.extend(got)
    if not files:
        raise SystemExit("no trace files found in %s" % ", ".join(args.dir))

    appears = defaultdict(list)     # ip -> [(host, pos)]
    rtts = defaultdict(list)        # ip -> [rtt ...]
    edges = defaultdict(set)        # (a, b) -> {hosts}
    unresolved, silent_gaps, dark_tails = [], [], []
    traces = 0

    for path in files:
        host, resolved, hops, silent, location = parse_trace(path)
        if resolved == "DNS RESOLUTION FAILED":
            unresolved.append(host)
            continue
        # A hop seen from two locations is much stronger evidence than one seen
        # twice from the same spot, so the trace identity carries the location.
        if location and len(args.dir) > 1:
            host = "%s [%s]" % (host, location)
        traces += 1
        for pos, ip, r in hops:
            appears[ip].append((host, pos))
            rtts[ip].extend(r)
        # Distinguish an interior gap (a router that will not send TTL-exceeded,
        # sitting between two that will - infer what you can from it) from the
        # trailing silence after the last responder, which just means the path
        # goes dark and tells you much less.
        last_answer = max((p for p, _, _ in hops), default=0)
        for s in silent:
            if s < last_answer:
                silent_gaps.append((host, s))
            else:
                dark_tails.append((host, s))
        # Adjacency: consecutive responding hops. A gap means the edge is
        # inferred across an unresponsive router - flagged, not hidden.
        for (p1, ip1, _), (p2, ip2, _) in zip(hops, hops[1:]):
            edges[(ip1, ip2)].add((host, p2 - p1))

    out = outdir("analysis", "out")

    hop_csv = os.path.join(out, "hop_table.csv")
    with open(hop_csv, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["hop_ip", "private", "n_traces", "appears_in",
                    "positions", "rtt_min_ms", "rtt_median_ms", "rtt_max_ms",
                    "role_guess"])
        for ip, occ in sorted(appears.items(), key=lambda kv: -len(kv[1])):
            positions = [p for _, p in occ]
            r = rtts[ip]
            rmin = min(r) if r else None
            w.writerow([
                ip,
                ipaddress.ip_address(ip).is_private,
                len(occ),
                "; ".join(sorted({h for h, _ in occ})),
                "; ".join("%s@%d" % (h, p) for h, p in sorted(occ)),
                "%.3f" % rmin if r else "",
                "%.3f" % median(r) if r else "",
                "%.3f" % max(r) if r else "",
                guess_role(ip, len(occ), traces, positions, rmin),
            ])

    edge_csv = os.path.join(out, "edges.csv")
    with open(edge_csv, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["from_ip", "to_ip", "observed_in", "position_gap", "confidence"])
        for (a, b), meta in sorted(edges.items()):
            gaps = {g for _, g in meta}
            w.writerow([a, b, "; ".join(sorted({h for h, _ in meta})),
                        "; ".join(str(g) for g in sorted(gaps)),
                        "observed" if gaps == {1} else "inferred (unresponsive hop between)"])

    dot = os.path.join(out, "topology.dot")
    with open(dot, "w", encoding="utf-8") as fh:
        fh.write("digraph campus {\n  rankdir=LR;\n  node [shape=box, fontsize=10];\n")
        for ip, occ in appears.items():
            private = ipaddress.ip_address(ip).is_private
            style = "filled" if private else "filled,dashed"
            fill = "lightblue" if private else "lightgrey"
            fh.write('  "%s" [label="%s\\n%d traces", style="%s", fillcolor=%s];\n'
                     % (ip, ip, len(occ), style, fill))
        for (a, b), meta in edges.items():
            solid = {g for _, g in meta} == {1}
            fh.write('  "%s" -> "%s" [style=%s];\n' % (a, b, "solid" if solid else "dashed"))
        fh.write("}\n")

    print("traces parsed        : %d" % traces)
    print("distinct hops        : %d" % len(appears))
    print("observed adjacencies : %d" % len(edges))
    if unresolved:
        print("did not resolve      : %s   <- keep these in the report, they are results"
              % ", ".join(unresolved))
    if silent_gaps:
        seen = defaultdict(list)
        for h, p in silent_gaps:
            seen[p].append(h)
        print("\ninterior unresponsive hops (a router between two that DO answer -")
        print("these are the ones worth inferring from):")
        for p, hs in sorted(seen.items()):
            print("  position %-3d in %d trace(s): %s" % (p, len(hs), ", ".join(sorted(set(hs)))))
    if dark_tails:
        tails = defaultdict(list)
        for h, p in dark_tails:
            tails[h].append(p)
        print("\npaths that go dark before reaching the destination (less informative -")
        print("the last responder is the end of your evidence):")
        for h, ps in sorted(tails.items()):
            print("  %-24s silent from hop %d onward" % (h, min(ps)))
    print("\nwrote %s\n      %s\n      %s" % (hop_csv, edge_csv, dot))
    print("\nRender the graph:  dot -Tpng %s -o analysis/figures/topology.png" % dot)
    print("Public hops need an owner - look each up with:")
    print('  Invoke-RestMethod "https://rdap.org/ip/<ip>"')


if __name__ == "__main__":
    main()
