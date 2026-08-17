"""
B2 - the hunt. Surfaces candidate anomalies in one capture and proposes a
tight display filter for each.

This tool finds CANDIDATES from the packets. It does not read netlab_gen.py.
Hunt with this first, decide for yourself how many plants are in your seed,
then - and only then - run verify_plan.py to check you did not miss one. The
viva will ask you to point at a frame and read its destination port, so every
row in your table has to be something you actually found.

Marks split between the right value and a TIGHT filter: `ip.addr == <server>`
scores about a third. Every filter printed below is written to be narrow.
Paste each one into Wireshark and confirm the frame count matches.

Usage:
    python analysis/hunt.py captures/2024CS10411_D1_W1.pcapng
"""

import argparse
import base64
import os
import re
import sys
from collections import Counter, defaultdict

from _util import LAB_SERVER, count, fields

SEP = "-" * 74


def section(title):
    print("\n" + SEP)
    print(title)
    print(SEP)


def report(name, value, filt, pcap):
    n = count(pcap, filt)
    print("\n  [%s]" % name)
    print("    value  : %s" % value)
    print("    filter : %s" % filt)
    print("    frames : %d" % n)
    if n == 0:
        print("    WARNING: filter returns nothing - tighten it against the real frames.")
    return n


def hunt_beacon(pcap):
    """Something repeating on a fixed schedule: UDP, constant size, even gaps."""
    section("1. Something repeating on a fixed schedule")
    rows = fields(pcap, "udp && ip.dst==%s" % LAB_SERVER,
                  ["frame.time_epoch", "udp.dstport", "udp.length", "frame.len"])
    groups = defaultdict(list)
    for r in rows:
        if len(r) >= 3:
            groups[(r[1], r[2])].append(float(r[0]))

    found = False
    for (port, ulen), times in sorted(groups.items()):
        if len(times) < 4:
            continue
        times.sort()
        deltas = [b - a for a, b in zip(times, times[1:])]
        avg = sum(deltas) / len(deltas)
        spread = max(deltas) - min(deltas)
        # A human-driven app jitters; a scheduled beacon does not.
        if avg >= 3 and spread < max(1.0, 0.25 * avg):
            found = True
            payload = int(ulen) - 8
            report("beacon", "interval = %.1f s (payload %d B, %d packets)"
                   % (avg, payload, len(times)),
                   "ip.dst==%s && udp.dstport==%s && udp.length==%s"
                   % (LAB_SERVER, port, ulen), pcap)
            print("    INTERVAL for your report block: %d" % round(avg))
            print("    gaps observed: %s" % ", ".join("%.1f" % d for d in deltas))
    if not found:
        print("\n  no fixed-interval UDP stream to the lab server in this capture.")
        print("  (Check other captures - and remember not every flavour is in your seed.)")


def hunt_dns(pcap):
    """A hostname far longer and stranger than any real one."""
    section("2. A hostname far longer and stranger than any real one")
    rows = fields(pcap, "dns.flags.response==0", ["dns.qry.name"])
    names = [r[0] for r in rows if r and r[0]]

    lab = sorted({n for n in names if "col334" in n.lower()})
    if not lab:
        print("\n  no col334.lab queries in this capture.")
        longest = sorted(set(names), key=len, reverse=True)[:5]
        if longest:
            print("  longest names seen, for comparison: ")
            for n in longest:
                print("    %3d  %s" % (len(n), n))
        return

    print("\n  queried names:")
    for n in lab:
        print("    %3d  %s" % (len(n), n))

    label = lab[0].split(".")[0].split("-")[0]
    token = None
    try:
        padded = label.upper() + "=" * (-len(label) % 8)
        token = base64.b32decode(padded).decode("ascii")
    except Exception as exc:
        print("\n  could not base32-decode '%s': %s" % (label, exc))

    report("dns_token", "TOKEN = %s  (from label '%s')" % (token, label),
           'dns.qry.name contains "col334.lab"', pcap)
    print("    TOKEN for your report block: %s" % (token or "NONE"))
    print("\n    Note: the handout's suggested `dns.qry.name.len > 40` does NOT match")
    print("    this - the full name is only %d characters. Use the `contains` form."
          % len(lab[0]))


def hunt_cleartext(pcap):
    """A password sitting in the clear."""
    section("3. A password in the clear")
    rows = fields(pcap, 'http.request.method=="POST"',
                  ["frame.number", "tcp.dstport", "http.request.uri", "urlencoded-form.value"])
    if not rows:
        print("\n  no cleartext HTTP POSTs in this capture.")
        return
    for r in rows:
        print("\n  frame %s -> port %s  %s" % (r[0], r[1], r[2] if len(r) > 2 else ""))

    # The credential bytes sit in the TCP payload, unencrypted.
    for row in fields(pcap, 'tcp contains "password="', ["frame.number", "tcp.dstport"]):
        print("    frame %s on port %s carries 'password=' in the clear"
              % (row[0], row[1] if len(row) > 1 else "?"))

    port = rows[0][1] if len(rows[0]) > 1 else "8080"
    uri = rows[0][2] if len(rows[0]) > 2 else "/portal/login"
    report("cleartext_cred", "read the username/password from Follow TCP Stream on this frame",
           'http.request.method=="POST" && tcp.dstport==%s && http.request.uri=="%s"'
           % (port, uri), pcap)
    print("    -> Right-click the frame, Follow > TCP Stream, and read the form body.")


def hunt_sweep(pcap):
    """A rapid burst of tiny packets across many port numbers."""
    section("4. A rapid burst across many port numbers")
    rows = fields(pcap, "tcp.flags.syn==1 && tcp.flags.ack==0",
                  ["frame.time_epoch", "ip.dst", "tcp.dstport"])
    by_dst = defaultdict(list)
    for r in rows:
        if len(r) >= 3:
            try:
                by_dst[r[1]].append((float(r[0]), int(r[2])))
            except ValueError:
                pass

    for dst, items in sorted(by_dst.items()):
        ports = sorted({p for _, p in items})
        if len(ports) < 10:
            continue
        span = max(t for t, _ in items) - min(t for t, _ in items)
        lo, hi = min(ports), max(ports)
        contiguous = (hi - lo + 1) == len(ports)
        print("\n  %s : %d distinct ports %d-%d in %.1f s%s"
              % (dst, len(ports), lo, hi, span, "  (contiguous range)" if contiguous else ""))
        report("port_sweep", "%d SYNs to ports %d-%d over %.1f s" % (len(items), lo, hi, span),
               "tcp.flags.syn==1 && tcp.flags.ack==0 && ip.dst==%s && tcp.dstport>=%d && tcp.dstport<=%d"
               % (dst, lo, hi), pcap)
    if not any(len({p for _, p in v}) >= 10 for v in by_dst.values()):
        print("\n  no host received SYNs on 10+ distinct ports.")


def hunt_ttl(pcap):
    """A packet whose TTL is nothing like its neighbours'."""
    section("5. A TTL nothing like its neighbours'")
    rows = fields(pcap, "ip", ["ip.ttl", "ip.dst", "udp.dstport", "ip.src"])
    ttls = Counter(r[0] for r in rows if r and r[0])
    print("\n  TTL distribution across the whole capture:")
    for ttl, n in sorted(ttls.items(), key=lambda kv: -kv[1])[:10]:
        print("    ttl %-4s %8d packets" % (ttl, n))

    # Outbound packets from this host normally leave with 64 or 128.
    odd = fields(pcap, "ip.ttl < 32 && ip.dst==%s" % LAB_SERVER,
                 ["ip.ttl", "udp.dstport", "frame.number"])
    if not odd:
        print("\n  no low-TTL packets addressed to the lab server.")
        print("  (Low TTLs elsewhere are usually traceroute - including netlab_gen's own.)")
        return
    ttl = odd[0][0]
    port = odd[0][1] if len(odd[0]) > 1 and odd[0][1] else None
    filt = "ip.dst==%s && ip.ttl==%s" % (LAB_SERVER, ttl)
    if port:
        filt += " && udp.dstport==%s" % port
    report("ttl_anomaly", "TTL = %s (neighbours leave at 128 on Windows)" % ttl, filt, pcap)
    print("    Why it matters: a TTL that low cannot reach a host 1000 km away.")
    print("    It expires in transit - which is either a probe or a mistake.")


def hunt_wrong_port(pcap):
    """One protocol's port number used for something else."""
    section("6. A protocol using the wrong port number")
    tls_ports = [443, 8443, 9443, 10443]
    for p in tls_ports:
        n = count(pcap, "tcp.dstport==%d && http.request" % p)
        if n:
            rows = fields(pcap, "tcp.dstport==%d && http.request" % p,
                          ["http.request.method", "http.request.uri"])
            uri = rows[0][1] if rows and len(rows[0]) > 1 else "/"
            report("wrong_port", "plaintext HTTP on port %d, which is a TLS port" % p,
                   'tcp.dstport==%d && http.request.uri=="%s"' % (p, uri), pcap)
            print("    Wireshark decoded this as HTTP on a TLS port - no handshake, no")
            print("    ClientHello, just a plaintext GET. That is the anomaly.")
            return
    print("\n  no plaintext HTTP on a TLS port in this capture.")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pcap")
    args = ap.parse_args()
    pcap = args.pcap if os.path.isabs(args.pcap) else os.path.join(os.getcwd(), args.pcap)
    if not os.path.isfile(pcap):
        sys.exit("no such capture: %s" % pcap)

    print("Hunting in %s" % os.path.basename(pcap))
    total = count(pcap, "")
    lab = count(pcap, "ip.addr==%s" % LAB_SERVER)
    print("  %d frames total, %d involving the lab server %s" % (total, lab, LAB_SERVER))
    if lab == 0:
        print("\n  The generator's traffic is not in this file. Check the netlab_gen")
        print("  stdout in data/windows/ - if it could not reach the server, say so")
        print("  in the report and post on the forum.")

    hunt_beacon(pcap)
    hunt_dns(pcap)
    hunt_cleartext(pcap)
    hunt_sweep(pcap)
    hunt_ttl(pcap)
    hunt_wrong_port(pcap)

    print("\n" + SEP)
    print("Now: paste every filter above into Wireshark, confirm it parses and")
    print("returns the frame count shown, and write the table by hand. Only once")
    print("you have decided how many plants you found should you run:")
    print("    python analysis/verify_plan.py --roll <YOUR_ROLL>")
    print(SEP)


if __name__ == "__main__":
    main()
