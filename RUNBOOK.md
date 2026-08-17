# COL334 A1 — Runbook

**Team:** 2024CS10411 + 2024CS10499 → every filename uses `2024CS10411_2024CS10499`
**Due:** Fri 21-08-2026 23:59 IST · **D1** = Mon 17-08 · **D2** = Tue 18-08

Everything before Wednesday is data collection and cannot be recovered later.
Run every command from the repo root, in **PowerShell as Administrator**.

---

## Already measured (Sun 16, ~23:10, hostel, `IITD_WIFI`)

A validation run of the pipeline that produced real, usable data. Three things
in it are worth writing up rather than re-deriving:

- **Your gateway is not hop 1.** `ipconfig` and the routing table both say
  `10.184.0.1`, but every traceroute's hop 1 answers as `10.184.0.13`. Both
  reply to ping with TTL=255. That is the signature of a redundant router pair
  (HSRP/VRRP) where `.1` is a virtual address shared between two physical
  routers and `.13` is the active one's own interface. The handout asks for
  exactly this observation — "if it isn't, something interesting is going on".
- **T2 never leaves campus.** `www.iitd.ac.in` resolves to `10.10.211.212`, a
  private address, three hops away. Any RTT-vs-distance reasoning that treats
  it as an Internet destination is wrong.
- **The path stays in private address space a long way out.** Tracing to
  `8.8.8.8`, hop 5 is `10.1.207.69` at 55 ms — a tenfold jump from the 2–4 ms
  of hops 1–4, while still on a 10.x address. That jump is your campus edge.

Raw data: `data/traces/20260816_2310/`, parsed into `analysis/out/hop_table.csv`.
Redo the harvest from a second location on D2 — one location is not a topology.

---

## Tonight (Sun 16) — blocking

Python 3.12.10 and matplotlib are **already installed** on this machine, and
the trace/survey/analysis pipeline is tested and working. One thing is left,
and it is the only thing standing between you and 08:00 tomorrow:

```powershell
winget install --id WiresharkFoundation.Wireshark -e
```

The Npcap installer inside it is **interactive** — click through it, leave
"Support raw 802.11 traffic" **off** (rule 6 forbids monitor mode), install for
all users. Optional but useful for the topology graph:

```powershell
winget install --id Graphviz.Graphviz -e
```

Then, in a **new** elevated PowerShell:

```powershell
.\scripts\Setup-Check.ps1 -TestCapture
```

All green before you sleep. **2024CS10499 must do the same tonight** — a broken
toolchain on their laptop costs six windows, and the two-device comparison is
the whole point of Part B.

Then agree the six capture start times with them in writing. Both of you must
start within 15 minutes of each other.

---

## Mon 17 (D1) and Tue 18 (D2) — the captures

| Window | Band | Start by |
|---|---|---|
| W1 | 08:00–11:00 | pick a time, tell your teammate |
| W2 | 13:00–16:00 | |
| W3 | 20:00–23:00 | |

```powershell
.\scripts\Run-Window.ps1 -Roll 2024CS10411 -Day 1 -Window 1
```

It starts dumpcap first, then `netlab_gen.py`, then the T1/T3 ping series, and
blocks for 11 minutes. **Do not close the window, do not sleep the laptop, do
not switch networks mid-capture.** It prints the `SEED_TAG` and a verification
summary at the end.

Three things it does that the handout's one-liner does not, and why:

1. **It pings T1 itself.** `netlab_gen.py` only measures T2–T5 (`TARGETS`,
   line 32), but PL1 needs RTT to T1 *and* T3 per window. Without this you
   cannot build PL1 and the only fix is re-capturing.
2. **It captures for 660 s, not 600.** The generator's traceroute phase plus a
   beacon that sleeps up to 19 s × 11 can push planted traffic past minute 10.
   Only captures *shorter* than 10 minutes are penalised; overshooting is free.
3. **It generates the filename.** A typo in `<ROLL>_D<d>_W<w>.pcapng` scores
   zero and you would not notice until Friday.

**After window 1, check the verification output says a non-zero number of
frames to 168.144.154.92.** If it is zero, the generator could not reach the
lab server — fix it now, while there are still five windows left, and post on
the forum.

Never open a capture in the Wireshark GUI and save. Reading is fine; `File →
Save As` rewrites the file and that window scores zero.

### Between windows on D1

```powershell
.\scripts\Trace-All.ps1 -Location "Hostel - <name>, room <n>"
.\scripts\Measure-Delay.ps1 -Part A31
.\scripts\Measure-Delay.ps1 -Part A32
.\scripts\Measure-Delay.ps1 -Part A33 -Label busy      # afternoon
```

### On D2

```powershell
.\scripts\Measure-Delay.ps1 -Part A33 -Label quiet     # early morning
.\scripts\Survey-WiFi.ps1 -Location "Bharti Building, 1st floor"
.\scripts\Survey-WiFi.ps1 -Location "Central Library, ground floor"
.\scripts\Survey-WiFi.ps1 -Location "Hostel - <name>"
.\scripts\Trace-All.ps1 -Location "Library"            # a second location matters
```

Also on D2: the **evidence photos**. Handwritten placard in frame with both
roll numbers, the date, and the location — digital overlays score zero. Shoot
the AP or wall port nearest you (A1 needs it), a lab/wiring closet if you can
see one legitimately, and the two survey locations.

---

## Wed 19 — analysis

```powershell
python analysis\parse_traces.py --dir data\traces\<stamp>
python analysis\delay_plots.py --part A31
python analysis\delay_plots.py --part A32
python analysis\delay_plots.py --part A33
python analysis\wifi_summary.py
python analysis\window_rtt.py
python analysis\hunt.py captures\2024CS10411_D1_W1.pcapng
```

Each script prints the numbers *and* the interpretation the rubric is asking
for. Figures land in `analysis/figures/`, tables in `analysis/out/`.

Render the topology graph (needs Graphviz, `winget install Graphviz.Graphviz`):

```powershell
dot -Tpng analysis\out\topology.dot -o analysis\figures\topology.png
```

Look up the owner of each public hop — no `whois` on Windows, use RDAP:

```powershell
Invoke-RestMethod "https://rdap.org/ip/14.139.0.0" | Select-Object name, handle
```

**The B2 hunt, in order:** run `hunt.py` on several of your captures, decide
for yourself how many plants are in your seed, write the table by hand with
your own filters — then, last, run

```powershell
python analysis\verify_plan.py --roll 2024CS10411 --found beacon dns_token ...
```

to check you did not miss one. Doing it the other way round hollows out the
exercise and the viva will find you out: you get asked to point at a frame and
read its destination port.

Also Wed: the class map. Add every hop from `analysis\out\hop_table.csv` and
every AP from `analysis\out\wifi_all.csv` to `COL334_A1_Campus_Map.xlsx`, then
pick two rows from other teams and verify them independently. A well-evidenced
"contradicted" is worth more than a lazy "confirmed".

---

## Thu 20 — writing

Outlines with the rubric wired in: [report/partA_outline.md](report/partA_outline.md),
[report/partB_outline.md](report/partB_outline.md).

Watch the things that score zero:
- Every element on the A1 diagram carries an evidence tag `E-n`. Untagged = 0.
- The dashed **"here my evidence stops"** line, everything past it grey and
  labelled *inferred*.
- Evidence items numbered E-1 onward with **no gaps**, 10–15 of them.
- Exactly three findings, each with the *"one other explanation you couldn't
  rule out"* line — at least one from delay, one from topology.
- Both names and roll numbers on page 1 of **both** PDFs.

---

## Fri 21 — submit (by afternoon, not 23:59)

```powershell
.\scripts\Check-Submission.ps1 -Roll1 2024CS10411 -Roll2 2024CS10499
.\scripts\Check-Submission.ps1 -Roll1 2024CS10411 -Roll2 2024CS10499 -Build
```

The check reproduces every rule the graders' automated check enforces: 12+12
files, exact filenames, pcapng written by dumpcap, ≥600 s, start time inside
its band, two distinct dates, consistent SEED_TAG, no stray files.

Upload `A1_2024CS10411_2024CS10499_partA.pdf` and
`A1_2024CS10411_2024CS10499_partB.zip` separately. **Only one of you uploads.**
