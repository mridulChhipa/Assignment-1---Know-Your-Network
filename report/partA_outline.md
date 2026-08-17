# Part A — outline (max 20 pages)

> `A1_2024CS10411_2024CS10499_partA.pdf`
> **Page 1 must carry both names and both roll numbers.**

Fill this in, export to PDF. Every figure referenced here is produced by a
script in `analysis/` — see [RUNBOOK.md](../RUNBOOK.md).

---

## A1 · Your Path Out (10)

One diagram per teammate, side by side. Elements required, **each with an
evidence tag**:

- device + interface (Wi-Fi or Ethernet) — E-?
- the AP or wall port nearest you, **photographed** — E-?
- your IP, your gateway, your DNS resolver — E-?
- every traceroute hop out to the first three public ones, each with its whois
  (RDAP) owner — E-?
- where the packet crosses the IIT Delhi boundary — E-?
- **a dashed line labelled "here my evidence stops"**; everything past it in
  grey and labelled *inferred*

If the two of you are on different links, show where the paths diverge and
where they merge.

> Untagged elements score zero. Tag before you draw, not after.

Source data: `data/traces/<stamp>/`, `data/windows/*.txt`.

---

## A2 · Campus Topology (20)

### A2.1 Router hunt (11)

Table from `analysis/out/hop_table.csv`:

| Hop IP | Appears in which traces | Position in each | RTT (min/med) | Best guess at role |
|---|---|---|---|---|

Graph: `analysis/figures/topology.png` (from `analysis/out/topology.dot`).
Solid edges = observed adjacency; dashed = inferred across an unresponsive hop.

Write the reasoning explicitly, because this is where the marks are:
- which hop appears in *every* trace, and what that means it is doing
- which hop changes position between traces, and what that says about where it sits
- what the RTT clusters separate (on-campus vs the Delhi fibre run)
- which hops never answered, and what you infer from the gap
- which names did not resolve — that is a result, keep it

### A2.2 Wireless layer (5)

From `analysis/figures/A22_channels.png` and `analysis/out/wifi_all.csv`, at
**three or more locations**:

- how many distinct APs/radios (count BSSIDs, not SSIDs)
- which SSIDs are campus-wide, which are local to one building
- how many 2.4 GHz radios sit off channels 1/6/11, and what that costs

Say that netsh reports **signal as a percentage, not dBm**; if you quote dBm,
label it as a converted estimate.

### A2.3 Class map (4)

- rows contributed to `COL334_A1_Campus_Map.xlsx` (hops + APs, with roll numbers)
- **two rows from other teams, verified independently**: confirmed / contradicted
  / couldn't reach, and if contradicted, what you measured instead

---

## A3 · The Delay Experiment (14)

State which gateway you used for each run — it changes when you move.

### A3.1 (5) — `analysis/figures/A31_rtt_vs_distance.png`

min / median / max for T1–T5, 50 packets each; RTT vs distance with the
propagation floor `2d / (2×10⁸ m/s)` drawn on.

- propagation estimate vs measured minimum, and why they differ
- what the min-to-median gap is, and why it shows as variation not a constant
- what is inside your non-zero RTT to T1

Cite your distance source. Note that **8.8.8.8 is anycast** so its "distance"
is an assumption, not a measurement.

### A3.2 (5) — `analysis/figures/A32_rtt_vs_size.png`

Minimum RTT vs payload size, T1 and T3, straight-line fit each.

- what the slope is made of (L/R over every link, both directions)
- what the intercept is made of
- compare the two slopes — report what you actually measured, especially if it
  surprised you

**Method note worth a sentence:** Windows `ping` rounds to whole milliseconds,
which is coarser than the effect being measured, so RTTs here are read from
`icmp.resptime` in a concurrent capture at microsecond resolution. The ping
text output is in the evidence appendix for comparison.

### A3.3 (4) — `analysis/figures/A33_queue.png`

Busy hour vs quiet hour, 5 minutes each to T3.

- which delay component moved, which did not
- what the shape says: steadily full buffer, or spiky cross-traffic

"No difference" is a legitimate result — report it and say why.

---

## A4 · Evidence (3)

10–15 items, **numbered E-1 onward with no gaps**. One block each:

```
E-1 · photo | command output | lookup | survey
Who: <name>, <roll>    When: DD-MM-YYYY HH:MM    Where: <location>
[the artefact]
Supports: <which map element, table row, or plot>
```

- photos need a **handwritten** placard in frame (rolls, date, location)
- command output **verbatim** — prompt, errors and all. Do not tidy it; the
  errors are often the interesting part (the names that did not resolve, the
  hops that did not answer)

---

## A5 · Three Findings (3)

Exactly three. At least one from A3, at least one from A2.

```
F-1 · <title>
Saw: <what you measured — a number, not an impression>
Evidence: E-?, E-?
Think: <what you conclude> — plus one other explanation you couldn't rule out
Fix: <specific enough to hand to someone>
Check: <the measurement and threshold that would prove it worked>
```

The *"one other explanation you couldn't rule out"* line is where the marks
are. Finding a problem is easy; being honest about what your data cannot settle
is the skill.
