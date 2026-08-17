# Part B — outline

> Goes into the ZIP as `report.pdf`.
> **Page 1 must carry both names and both roll numbers.**

---

## B1 · Two Days, Two Devices (10)

**PL1** — `analysis/figures/PL1_rtt_per_window.png`
x: window D1W1 … D2W3 · y: RTT median and p95 to T1 and T3 · one line per teammate

**PL2** — `analysis/figures/PL2_p95_by_band.png`
x: window band W1/W2/W3 · y: RTT p95 · grouped bars per teammate

Both need labelled axes, units, and **a caption that states a conclusion** —
not "RTT per window" but what the plot shows.

**Q1. Which window was worst for each of you?** Same or different?
Same window for both → the congestion is shared, upstream of you both (campus
uplink or beyond). Different windows → the bottleneck is local to each device:
your own Wi-Fi cell, your own AP, your own building. Say which your data
supports, and cite the plot.

**Q2. Biggest non-workload consumer of bytes on each device.**
`window_rtt.py` prints per-window endpoint byte counts. Exclude
`168.144.154.92` — that is our own generated workload. Name the top remaining
talker (reverse-lookup it) and say what it is: OS telemetry, a cloud-sync
client, a browser tab left open. That is what your laptop does when you are not
looking.

---

## B2 · The Hunt (17)

| # | What it is | File | Frame | Value it encodes | Display filter | Frames returned |
|---|---|---|---|---|---|---|

**Two things earn marks separately: the right value, and a tight filter.** A
correct answer with `ip.addr == 10.1.1.1` scores about a third. Every filter
gets pasted into Wireshark and run, so make sure each one parses and returns
exactly the count you claim.

Between three and six things were planted. Working out how many is part of the
job, and **not every flavour is in your seed** — report what you found, not
what you assumed should be there.

Then, one block per teammate:

```
ROLL: 2024CS10411
SEED_TAG: <printed by netlab_gen.py, also in logs/netlab_gen_*.log>
TOKEN: <decoded from the long-hostname anomaly, or NONE>
INTERVAL: <the repeating interval in seconds, or NONE>
```

```
ROLL: 2024CS10499
SEED_TAG:
TOKEN:
INTERVAL:
```

---

## B3 · Argue Against Yourself (8) — 400–600 words, prose

1. **Which finding would be hardest to spot** on a network carrying a million
   times this traffic? Argue it from **how often the harmless version of that
   pattern occurs** — the base rate — not "because it's encrypted". A fixed
   10-second beacon is hard to find not because it hides, but because every
   NTP client, telemetry agent and keepalive on the network looks exactly like
   it, and there are millions of them.

2. **Make the innocent case.** Pick one anomaly, argue it is completely benign,
   and name a **real** app or OS behaviour that produces exactly that pattern.
   Then say **what in your capture would tell the two apart** — a specific
   field, not a vibe.

3. **You watched from one laptop** on a network you don't control. Name one
   thing an operator sees that you can't (traffic that never crosses your NIC:
   other users' flows, inter-VLAN traffic, per-port counters, the queue
   occupancy that causes the delay you can only infer), and one thing you see
   that they can't (what is inside your own host: which process opened the
   socket, your pre-NAT source port, your plaintext payloads, your own timing
   at the endpoint).

---

## Appendix — Capture Log

### Where and When

| Roll | Day/Window | Actual start | Location | Device + OS | Wi-Fi or Ethernet |
|---|---|---|---|---|---|
| 2024CS10411 | D1W1 | | | | |
| 2024CS10411 | D1W2 | | | | |
| 2024CS10411 | D1W3 | | | | |
| 2024CS10411 | D2W1 | | | | |
| 2024CS10411 | D2W2 | | | | |
| 2024CS10411 | D2W3 | | | | |
| 2024CS10499 | D1W1 | | | | |
| 2024CS10499 | D1W2 | | | | |
| 2024CS10499 | D1W3 | | | | |
| 2024CS10499 | D2W1 | | | | |
| 2024CS10499 | D2W2 | | | | |
| 2024CS10499 | D2W3 | | | | |

### What You Were Connected To

| Roll | Day/Window | SSID | Your IP | Your MAC | Gateway | DNS | Frames |
|---|---|---|---|---|---|---|---|

Both tables fill straight from `data/windows/<ROLL>_D<d>_W<w>.txt`, which
`Run-Window.ps1` writes at the start of every capture; the frame count comes
from the `_capinfos.txt` file beside it.
