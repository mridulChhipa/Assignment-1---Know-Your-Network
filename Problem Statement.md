# Assignment 1 — Mapping the Machine You Live On

**COL334 Computer Networks · 100 marks · Teams of 2**

**Submission Deadline: 21 August 2026**

---

## Overview

There is a network under this campus that nobody has a complete picture of. Not IT, not entirely—the last person who knew where every cable went probably graduated. It has routers, buildings with their own gear, a fibre run to somewhere in Delhi, and a queue that fills up every afternoon at exactly the time you want to submit something.

Over the next ten days you are going to find it.

You'll do this in two ways. First as **cartographers**: different teams, each poking at the network from wherever you happen to sit, pooling what you find into one shared class map. No single team will see the whole thing. Together you'll see most of it and that is genuinely how network discovery works in the real world.

Then as **detectives**: two days of recording your own device's traffic, and a hunt through it for things that don't belong.

You are five lectures in. You know about layering, packet switching, and the four kinds of delay. That is enough. Everything else in this assignment you will learn by doing it, which is the point.

---

## Rules of Engagement

These are the lines you do not cross:

1. **No authentication attempts of any kind.** Not default passwords, not "just to see." The moment you type a credential you have crossed from measurement into intrusion.

2. **No SNMP.** It's the fastest route to a complete topology and it's off the table—it's an information-disclosure vector, not a measurement tool.

3. **No exploits, no vulnerability scanners.** No Metasploit, no `nmap --script vuln`.

4. **No aggressive timing.** `-T4` and `-T5` are forbidden. `-T2` or slower, always.

5. **No scanning student or staff devices.** Infrastructure and published services only. If it might be somebody's laptop or phone, leave it alone.

6. **No monitor mode, no promiscuous capture.** Part B captures your own device's traffic only.

7. **If anyone from IT asks you to stop, stop immediately** and post about it on the forum so everyone knows.

---

## Fixed Targets

Use these, in this order, wherever the assignment says "the targets":

| Target | Host |
|--------|------|
| T1 | your default gateway (you have to find this — see below) |
| T2 | www.iitd.ac.in |
| T3 | 8.8.8.8 |
| T4 | www.iitb.ac.in (~1100 km) |
| T5 | www.mit.edu (~12,000 km) |

### Finding T1

Your **default gateway** is the first router your packets reach. Everything you send to the outside world goes there first. It's different for every device and every network you join, so you have to look it up rather than being told. Run one of these:

```bash
ip route | grep default          # Linux
ipconfig                         # Windows — look for "Default Gateway"
netstat -nr | grep default       # macOS
```

You'll get an address like `10.x.y.1` or `192.168.x.1`. That's T1.

Two things worth checking while you're there. First, run a traceroute to anything outside campus—your gateway should be hop 1, because it is by definition the first router on the path. If it isn't, something interesting is going on and it's worth a sentence in your report. Second, **T1 changes when you move**: the gateway on hostel Wi-Fi is not the gateway in the library. **Record which gateway you used for every measurement**, or your A3 plots won't mean what you think they mean.

---

## PART A — Cartography (50 marks)

### A1 · Your Path Out (10 marks)

Start with the thing you can see completely: your own connection.

One diagram, your laptop to the open Internet:

- Your device, interface, Wi-Fi or Ethernet, the AP or wall port nearest you (photograph it)
- Your IP address, your gateway, your DNS resolver
- Where does your packet finally cross the IIT Delhi boundary?
- Every traceroute hop out to the first three public ones, each with its whois owner
- **A dashed line labelled "here my evidence stops."** Everything past it in grey, labelled *inferred*.

Both teammates' paths, side by side. If you're on different links, show where they diverge and where they merge.

**Every element carries an evidence tag E-1, E-2, …** Untagged elements score zero.

That dashed line is the most important thing on the page. Honest documentation admits where it's guessing.

### A2 · Campus Topology (20 marks)

Now the big one. What does this network actually look like?

You will not see all of it. Nobody will. Find what you can from where you are, and be rigorous about the difference between **observed** and **inferred**.

#### A2.1 — The Router Hunt (11 marks)

Traceroute is your microscope. Every campus destination you trace to reveals a slightly different slice of the internal path.

Trace to at least **10-15 campus destinations and non-campus destinations**. Anything ending in `iitd.ac.in` counts for campus websites. To get you started: `www.iitd.ac.in`, `moodle.iitd.ac.in`, `library.iitd.ac.in`, `webmail.iitd.ac.in`, `cse.iitd.ac.in`. Find the rest yourself—every department has a site, and so do most services you use. Add your own gateway and at least two machines elsewhere on campus.

If a name doesn't resolve, that's still a result. Note it and move on.

For every distinct internal hop you see, record:

| Hop IP | Appears in which traces | Position in each trace | Round-trip time to it | Best guess at its role |
|--------|------------------------|----------------------|----------------------|----------------------|

Then build the **internal topology graph**: routers as nodes, observed adjacencies as edges.

A hop that appears at position 2 in one trace and position 3 in another is telling you something about where it sits—work out what. A hop that shows up in *every* trace you run is doing a different job from one that appears in two. RTT to each hop helps: a router two milliseconds away is not in the same place as one that takes twenty.

Some hops won't answer at all. Mark them unresponsive and infer what you can from the gap.

#### A2.2 — The Wireless Layer (5 marks)

From at least **three different locations** on campus, run a Wi-Fi survey and record every SSID: name, BSSID, band, channel, signal strength.

Then: how many distinct Access Points (APs) or WiFi routers did you see? Which SSIDs appear everywhere and which are local to one building? Are neighbouring APs on overlapping channels? (2.4 GHz has only three non-overlapping channels: 1, 6, 11. Count how many you saw on 3, 4, or 8.)

#### A2.3 — The Class Map (4 marks)

There's a shared spreadsheet: `COL334_A1_Campus_Map.xlsx`. Every team adds:

- Every router hop you found (A2.1), with its IP, the traces it appeared in, and your roll numbers.
- Every AP you surveyed (A2.2), with location

Then **pick two rows submitted by other teams and verify them independently**. Add a verification column: confirmed, contradicted, or couldn't reach. If you contradict someone, say what you measured instead.

Marks here are for **contributing rows nobody else had** and for **verifying honestly**—including the awkward case where you can't reproduce someone else's finding. A "contradicted" entry with good evidence is worth more than a lazy "confirmed."

At the end I'll compile the whole thing and show you the campus map that 200 people built.

### A3 · The Delay Experiment (14 marks)

Three parts.

#### A3.1 — Where Does the Time Go? (5 marks)

Ping each of T1–T5, 50 packets each. Record min, median, max.

Plot RTT against approximate distance. (Look distances up; rough is fine, cite your source.) You should see a floor that rises with distance and a spread that doesn't.

- **Estimate propagation delay** from `distance ÷ 2×10⁸ m/s`. How close is it to your measured minimum? If it's off, why?
- **The gap between your minimum and median**, which delay component is that, and why does it show up as variation rather than a fixed amount?
- **Your RTT to T1** is one hop away and still isn't zero. What's in it?

#### A3.2 — Make Transmission Delay Visible (5 marks)

Ping T1 and T3 at sizes 64, 256, 512, 1024, 1400 bytes.

```bash
ping -c 30 -s 64 <target>    # Linux/macOS
ping -n 30 -l 64 <target>    # Windows
```

Plot **minimum RTT against packet size**, one line per target, and fit a straight line through each.

- **What is the slope made of?** (Transmission delay is L/R, and your packet crosses several links.)
- **What is the intercept made of?**
- **Compare the two slopes.** Report what you actually measured, especially if it surprised you. A messy real result that you've thought about is worth more here than a clean one you haven't.

#### A3.3 — Watch a Queue Fill (4 marks)

Ping T3 continuously for 5 minutes at a busy hour, then again at a quiet hour. Plot RTT against time for both.

- **Which delay component moved? Which didn't?**
- **What does the shape tell you** — is the queue steadily full, or spiky?

"No difference" is a legitimate result. Report it and say why you think that is.

### A4 · Evidence (3 marks)

**10 to 15 items, numbered E-1 onward, no gaps:**

```
E-4 · photo | command output | lookup | survey
Who: name, roll    When: DD-MM-YYYY HH:MM    Where: location
[the artefact]
Supports: which map element, table row, or plot
```

- **Photos need a handwritten placard** in frame: roll numbers, date, location. Digital overlays don't count.
- **Command output verbatim**, prompt, errors and all. Don't tidy it. The errors are often the interesting part.

### A5 · Three Findings (3 marks)

**Exactly three things about this network that could be better:**

```
F-2 · <title>
Saw: what you measured. A number, not an impression.
Evidence: E-3, E-7
Think: what you conclude — plus one other explanation you couldn't rule out.
Fix: specific enough to hand to someone.
Check: the measurement and threshold that would prove it worked.
```

At least one from the delay experiment, at least one from the topology work.

The **"one other explanation you couldn't rule out"** line is where the marks are. Finding a problem is easy; being honest about what your data can't settle is the skill.

---

## PART B — The Stakeout (35 marks)

Two days, three captures a day. **Both teammates capture on their own devices.** One joint report—two devices recording the same moments is the whole point.

### When to Capture

You pick the times. Take one capture inside each of these bands, on each of the two days:

| Window | Band | Length |
|--------|------|--------|
| W1 | any 10 minutes between **08:00** and **11:00** | 10 min |
| W2 | any 10 minutes between **13:00** and **16:00** | 10 min |
| W3 | any 10 minutes between **20:00** and **23:00** | 10 min |

Days: DD-MM (D1) and DD-MM (D2). Six captures each, twelve per team.

Two conditions:

- **Both teammates capture within 15 minutes of each other.** The two-device comparison is the point of Part B, and it only works if you're recording the same conditions. Agree your times in advance.
- **Record where each of you was.** You don't have to be together, and it's more interesting when you aren't.

Pick times that work around your classes. Just keep them inside the bands, so the three captures per day actually sample different parts of the day.

### Capture Tools

Use `dumpcap` or `tshark`. Both ship with Wireshark, so installing Wireshark gets you everything. Confirm it works before your first capture window — "it wouldn't install" on Thursday is not an extension.

They're often not on your PATH. Find them here:

| Platform | Where it lives | First-time setup |
|----------|----------------|------------------|
| Linux | on PATH after `apt install wireshark` | Answer yes to "allow non-superuser capture", then `sudo usermod -aG wireshark $USER` and log out and back in. Otherwise use `sudo dumpcap`. |
| macOS | `/Applications/Wireshark.app/Contents/MacOS/` | Run the **Install ChmodBPF** package that comes with Wireshark, or you'll get "no interfaces found". |
| Windows | `C:\Program Files\Wireshark\` | Install **Npcap** when the Wireshark installer offers it. Run PowerShell as Administrator. |

List your interfaces first, so you know what to pass to `-i`:

```bash
dumpcap -D
```

Then capture with either of these — they're equivalent for our purposes:

```bash
dumpcap -i <iface> -a duration:600 -w <ROLL>_D<d>_W<w>.pcapng
tshark -i <iface> -a duration:600 -w <ROLL>_D<d>_W<w>.pcapng
```

**Do not use tcpdump.** It's a fine tool and you'll meet it later, but it writes the older pcap format, and this assignment requires **pcapng**. The difference matters: pcapng records which program wrote the file, when each packet arrived, and what interface it came from. That metadata is part of what gets checked, and a pcap file will be rejected. If you're on a machine where tcpdump is genuinely your only option, post on the forum before your first window and we'll sort something out.

Capturing from the Wireshark GUI is fine too but **capture straight to a file, and never use File → Save As afterwards.** That rewrites the file and it will be rejected.

**Full frames, no capture filter, no snaplen, one file.** Filter later. **Don't re-save, convert, merge or clean it** — submit exactly what dumpcap wrote. The file records when it was made and what wrote it, and both get checked.

While the capture runs, each of you runs:

```bash
python netlab_gen.py --roll <YOUR_ROLL> --day <d> --window <w>
```

It does your fixed measurements and quietly plants things in your traffic, seeded from your roll number. Your teammate's plants are different from yours. Both of you hunt in your own capture. Start the capture first, then the script, then let it run out the full ten minutes.

Script fails? Post the error on the forum and finish the capture anyway.

Everything gets submitted together at the deadline — captures, logs, report. Keep your twelve `.pcapng` files somewhere safe until then. Don't open them in Wireshark and save; just read them.

### B1 · Two Days, Two Devices (10 marks)

Two plots, labelled axes, units, captions that state a conclusion:

| Label | X | Y | Series |
|-------|---|---|--------|
| PL1 | Window (D1W1 … D2W3) | RTT median and p95 to T1, T3 | One line per teammate |
| PL2 | Window band (W1/W2/W3, both days) | RTT p95 | Grouped bars per teammate |

Two questions, from your data, citing your plots:

- **Q1. Which window was worst for each of you?** Same or different? What does that say about whether the bottleneck is near you or far away?
- **Q2. Your capture is unfiltered,** so it's full of traffic neither of you asked for. What's the biggest non-workload consumer of bytes on each device? Name it. What is your laptop doing when you're not looking?

### B2 · The Hunt (17 marks)

`netlab_gen.py` planted things. **Between three and six** — working out how many is part of the job. Flavours you might meet:

- Something repeating on a fixed schedule
- A hostname far longer and stranger than any real one
- A password sitting in the clear, readable in the bytes
- A rapid burst of tiny packets across many port numbers
- A packet whose TTL is nothing like its neighbours'
- Traffic using one protocol's port number for something else

**Not every flavour is in your seed.** Report what you find, not what you assume should be there.

| # | What it is | File | Frame | Value it encodes | Display filter | Frames returned |
|---|-----------|------|-------|-----------------|-----------------|-----------------|

Two things earn marks separately: **the right value, and a tight filter.** A correct answer with `ip.addr == 10.1.1.1` scores about a third; a filter isolating exactly the thing scores full. The filters are the real skill.

Your filters get pasted into Wireshark and run. Make sure they parse.

Then, each teammate:

```
ROLL: <roll>
SEED_TAG: <printed by netlab_gen.py on first run>
TOKEN: <decoded value from the long-hostname anomaly, or NONE>
INTERVAL: <the repeating interval in seconds, or NONE>
```

### B3 · Argue Against Yourself (8 marks)

400–600 words, prose:

1. **Which of your findings would be hardest to spot** on a network carrying a million times this traffic? Argue it from **how often the harmless version of that pattern occurs**—not "because it's encrypted."

2. **Make the innocent case.** Pick one anomaly and argue it's completely benign. Name a real app or OS behaviour that produces exactly that pattern. Then say **what in your capture would tell the two apart.**

3. **You watched from one laptop** on a network you don't control. Name **one thing an operator sees that you can't**, and **one thing you see that they can't.**

---

## Viva (15 marks)

Both teammates, ten minutes, submission open. Two questions each, answered individually.

1. Open a capture I name, apply a filter I give you. How many frames?
2. Find a frame from your own anomaly table. Destination port?
3. Your A3.2 plot has a slope. What's in it?
4. Point at the evidence for this router on your topology graph. How do you know it sits there?

Bring nothing. Wireshark's own docs are open to you. If you did the work, this is a conversation.

---

## Marks

| Section | Marks |
|---------|-------|
| A1 Your Path Out | 10 |
| A2 Campus Topology | 20 |
| A3 The Delay Experiment | 14 |
| A4 Evidence | 3 |
| A5 Findings | 3 |
| B1 Two Days, Two Devices | 10 |
| B2 The Hunt | 17 |
| B3 Argue Against Yourself | 8 |
| Viva | 15 |
| **Total** | **100** |

---

## Penalties

- **20% per day late, up to 3 days.** After 3 days the submission portal closes and no submission is accepted.
- **Capture starting outside its band, or shorter than 10 minutes:** that window scores zero.
- **Edited, converted or re-saved pcapng:** that window scores zero.
- **Untagged map elements:** that element scores zero.
- **A ZIP that fails the automated structure check:** 10% and one chance to fix it.

---

## Submission

Read this section before you start writing, not after. An automated check runs over every submission before a human looks at it, and it is unforgiving about names.

### Your Team is Identified by Your Two Roll Numbers

There are no team numbers to look up. Every filename carries your roll numbers, so your submission identifies itself.

**Sort the two roll numbers alphabetically and use that order in every filename.** `2024CS10057` comes before `2024CS10093`, so that pair is always written `2024CS10057_2024CS10093`, whichever of you uploads.

**Roll numbers go in capitals, exactly as they appear on the LMS. No spaces, no hyphens.**

### Two Files, Uploaded Separately

| Component | Filename Format | Example |
|-----------|------------------|---------|
| Part A | `A1_<ROLL1>_<ROLL2>_partA.pdf` | `A1_2024CS10057_2024CS10093_partA.pdf` |
| Part B | `A1_<ROLL1>_<ROLL2>_partB.zip` | `A1_2024CS10057_2024CS10093_partB.zip` |

Only one of you uploads, once, for the team. Both names and roll numbers must appear on the first page of each report.

### Part A — the PDF

One PDF, maximum 20 pages, containing:

- A1 your path out — the diagram
- A2 campus topology — hop table, topology graph, wireless survey, class-map contributions
- A3 the delay experiment — three plots and your answers
- A4 evidence appendix — 10 to 15 tagged items
- A5 three findings

### Part B — the ZIP

Exactly this layout. Folder names are lowercase; everything is case-sensitive.

```
A1_2024CS10057_2024CS10093_partB.zip
├── report.pdf
├── captures/          12 .pcapng files — 6 per teammate
├── logs/              12 .log files — as netlab_gen named them
└── analysis/          your scripts, any language
```

**Capture files** — one per window, named by whoever captured it:

```
<ROLL>_D<d>_W<w>.pcapng
```

`<d>` is 1 or 2. `<w>` is 1, 2 or 3 — morning, afternoon, evening. So:
- `2024CS10057_D1_W2.pcapng`
- `2024CS10093_D2_W3.pcapng`
- and ten more.

**Log files** — the generator names these itself. Don't rename them:

```
netlab_gen_<ROLL>_D<d>_W<w>.log
```

**Nothing else in the ZIP.** No `__MACOSX`, no `.DS_Store`, no nested extra folder. On macOS, zip from the terminal rather than right-click → Compress, which adds hidden files:

```bash
zip -r A1_2024CS10057_2024CS10093_partB.zip A1_2024CS10057_2024CS10093_partB/ -x "*.DS_Store"
```

### Before You Upload — Check These Six Things

- ☐ Both filenames use both roll numbers, alphabetical, capitals
- ☐ Part A is one PDF, 20 pages or fewer
- ☐ The ZIP has exactly 12 `.pcapng` and 12 `.log` files
- ☐ Every capture filename matches `<ROLL>_D<d>_W<w>.pcapng` exactly
- ☐ No pcapng has been opened and re-saved, converted, or merged
- ☐ Both names and roll numbers are on page 1 of both reports

---

## Deadline and Penalties

**Due 21-08-2026, 23:59 IST.**

- **20% per day late, up to 3 days.** After 3 days the portal closes and nothing is accepted.
- **A capture starting outside its band, or shorter than 10 minutes:** that window scores zero.
- **An edited, converted or re-saved pcapng:** that window scores zero.
- **Untagged map elements:** that element scores zero.
- **A ZIP that fails the automated structure check:** 10% and one chance to fix it.

---

## Appendix — Capture Log

Six rows each, one per window. Fill both tables.

### Where and When

| Roll | Day/Window | Actual start | Location | Device + OS | Wi-Fi or Ethernet |
|------|-----------|--------------|----------|------------|-------------------|

### What You Were Connected To

| Roll | Day/Window | SSID | Your IP | Your MAC | Gateway | DNS | Frames |
|------|-----------|------|---------|---------|---------|-----|--------|

---

## Appendix — Commands Worth Knowing

### Topology

```bash
ip route | grep default                    # find your gateway (Linux)
traceroute -n www.iitd.ac.in
tracert -d www.iitd.ac.in                  # Windows
ping -c 4 <hop-ip>                         # RTT to a router you found
nmap -sn -T2 10.24.16.0/24                 # host discovery
whois 14.139.0.0
```

### Capture and Analysis

```bash
capinfos file.pcapng
tshark -r file.pcapng -q -z io,stat,60
tshark -r file.pcapng -q -z conv,tcp
```

### Wireshark Display Filters to Start From

```
frame.len > 1400                                    big packets
frame.time_delta_displayed > 5                      gaps in time
ip.ttl < 32                                         odd TTLs
tcp.flags.syn == 1 && tcp.flags.ack == 0           connection attempts
dns.qry.name.len > 40                              suspiciously long names
http.request.method == "POST"                      form submissions
eth.addr == <your MAC>                             only your device
```

**Statistics → Protocol Hierarchy** and **Statistics → Conversations** are the two GUI menus worth learning first.

---

## Forum for Questions

Emailed questions get answered on the forum, anonymously, so everyone benefits.
