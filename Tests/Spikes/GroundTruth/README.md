# Tests/Spikes/GroundTruth — R-01 reference material

**There is NO ground truth yet.** What is committed here is a MACHINE FIRST
PASS at a reference for one 40-second excerpt of a real recording, plus the
hashes that identify that excerpt exactly. **No listener has checked a note
in it.** The R1 gate — note recall ≥ 0.80 at ±50 cents / ±100 ms onset
tolerance, voiced-time coverage ≥ 0.90, per part — **cannot be computed
until a human corrects this file or replaces it.** It must not be scored
against as if it were a reference.

The audio is copyrighted and is NOT in git. Only its description and hashes
are (`sources.blake3`, `sources.sha256`).

## The excerpt

| | |
|---|---|
| Recording | `Shower Power – Spirit Of God.flac` — 19,275,093 B, FLAC 44.1 kHz stereo 16-bit, 201.404 s |
| BLAKE3 | `8a15a70461c57a1688dbe994832d98833ff2cdb01cca1976125414e20baaa5a8` |
| Excerpt | **90.000 – 130.000 s**, samples 3,969,000 – 5,733,000 at 44,100 Hz |
| Parts | the five male parts BASS / BARITONE / BARITENOR / T2 / T1 |
| Tuning | the recording sings **+16 cents sharp of A440** (per balance +13.9 … +17.0); pitches are reported relative to that, i.e. as sung |

The second recording on the dev box, `Shower Power – The Journey.flac`
(27,002,425 B, 261.199 s), is hashed but not annotated.

Why this excerpt: a continuous, dense five-part section. Neither recording
has a quiet passage anywhere — no 10-second block is more than 6 dB below
the median — so an excerpt with rests could not be chosen from them, and
**whether a part is rested correctly cannot be tested on this material.**

## The files

| File | What |
|---|---|
| `spirit_of_god_90-130_proxy.csv` | **the file to correct.** One row per note: `part,start_s,end_s,midi,support` |
| `spirit_of_god_90-130_proxy.json` | the same plus per-frame pitch tracks, parameters, provenance and the `reliability` block. `frames[part]` is one fractional MIDI number per frame; **0.0 means no pitch** (16–46 frames per part, each run at most 81 ms — all left behind by de-glitching, none a rest) |
| `sources.blake3`, `sources.sha256` | hashes of the two recordings and of three derived working files. `sha256sum -c sources.sha256` next to the audio; the FLACs are not in git |
| `../../scripts/groundtruth/correct.html` | the page to correct the CSV with, with the song playing — "Correcting it — with the page", below. Not in this directory: it is a tool, not reference material |

Times are seconds from the start of the recording.

## Why it is not ground truth — measured, not assumed

The recording is a wide stereo mix: its two channels correlate only 0.44.
They are two balances of the same performance, so the same tracker was run
on each separately. A note that is real should survive a change of balance.
Environment: Linux dev box, Python 3.12, numpy 2.5, no model. **None of
these are device numbers, and none is an accuracy** — there is nothing to be
accurate against.

| Left channel vs right channel | ALL | BASS | BARITONE | BARITENOR | T2 | T1 |
|---|---|---|---|---|---|---|
| notes that match (same MIDI, onset within 100 ms) | 127 of 402 / 357 | 30 of 56 / 55 | 17 of 77 / 68 | 12 of 83 / 55 | 24 of 77 / 78 | 44 of 109 / 101 |
| note F1 between the channels | **0.335** | 0.541 | 0.234 | 0.174 | 0.310 | 0.419 |
| part-frames, both voiced: same pitch **and** part | **58%** | 76% | 52% | 42% | 60% | 59% |
| … same pitch under ANOTHER part's label | 12% | 4% | 11% | 31% | 10% | 6% |
| … a different pitch | 30% | 21% | 37% | 28% | 30% | 34% |

The same code finds 19 of the 20 notes of the clean synthetic progression
fixtures (`scripts/groundtruth/regress.py`). So the arithmetic is right and
the gap is the real recording. What the split shows about it:

- **Inner voices swap labels.** Parts are assigned as the ascending pitches
  of the moment. When voices cross or one drops out, a note moves to a
  neighbouring part: for baritenor, 31% of the time.
- **Pitch itself is unstable in 30% of part-frames**, most in baritone and
  the tenors; the bass is the stable part.
- **Smoothing is not the answer.** Across `jump_w` 0.35 … 1.5 the agreement
  between the channels does not move (0.334 … 0.335). The defaults were left
  alone rather than tuned on a musical prior.

## What is in the proxy

346 notes over 40 s: BASS 59 (MIDI 36–58), BARITONE 73 (46–62), BARITENOR
51 (52–65), T2 66 (57–71), T1 97 (60–77). Median note 0.28 s, longest 6.5 s.

- **`support`** — in how many of the FOUR other mix balances (left, ¼, ¾,
  right) a note of the same part, same MIDI and an onset within 100 ms
  exists. 0–4. It is where to start listening; it is not a verdict. A note
  that is wrong the same way in every balance has support 4.

  | support | 0 | 1 | 2 | 3 | 4 |
  |---|---|---|---|---|---|
  | notes | 27 | 38 | 116 | 66 | 99 |

  19% (65 notes) reappear in at most one other balance, 34% (116) in two,
  and 48% (165) in at least three.

- **No part rests.** The decoded path is voiced in all 3446 frames of every
  part; the notes cover 39.0–39.4 s of the 40 s, the rest being runs shorter
  than `min-dur` (frames, not notes). The tracker has no notion of a rested
  part beyond a −34 dB energy gate, and this recording never gets that
  quiet. Expect notes held through breaths.
- **A repeated pitch is one note.** A pitch re-articulated without a frame
  of another pitch between the two is never split. This is also the single
  miss on the synthetic fixture.

## Where the notes are lost (R-02's stage table)

The annotator that made this proxy was measured stage by stage on this
excerpt, with note counts and voiced-time coverage at every stage, and with
the two suspects the board named — the **assignment** and the **part range
filter** — relaxed one at a time. The full table is in
**`Docs/R1-STAGE-LOSS.md`**; the machine-readable record is
`r02-stage-stats.json` beside this file. Measured, on this excerpt:

- **Neither suspect discards notes.** The range filter starved a part in
  **0 of 3446 frames**; the order constraint emptied **0**; the assignment
  never left a part silent in **0**. Widening every register by six
  semitones moves **1.8%** of the part-frames and changes the note count by
  **6** (346 → 352).
- **The assignment MOVES notes rather than losing them.** With the parts
  allowed to cross, **4662 of 17 230 part-frames (27%)** change their pitch
  and **99 of the 346 notes** change — the label-swap error type the
  split-half table above already showed. With no hand label there is
  nothing that says which labelling is right.
- **What does cost notes:** **64 of 410 note hypotheses (16%)** are dropped
  as shorter than 90 ms, and 98 more are absorbed by de-glitching.
- **Coverage is saturated here.** Both energy gates mark **100%** of the
  excerpt voiced (this recording never falls 20 dB below its own median), so
  coverage reads 100% at every stage and cannot localise the loss on this
  material. It says where the *mix* is loud, not which part is singing.
- The instrumented annotator **reproduces this proxy's 346 rows exactly**,
  and the fixture regression still passes every row.

## What the engines score against it (R-03, R-04, R-05)

Three measurement rows have scored engines against **this proxy** — with the
repo's own matcher (`scripts/groundtruth/score.py:match_notes`, same MIDI,
onset within ±100 ms, one-to-one) and the 90–130 s window. **All are proxy
numbers, not accuracy**, for the reason at the top of this file.

| row | what it measured | record | write-up |
|---|---|---|---|
| **R-03** | input parity: is the port faithful, and where do the notes go? | `r03-input-parity.json` | `Docs/R1-INPUT-PARITY.md` |
| **R-04** | the Basic Pitch **threshold sweep** — 560 settings × 2 separator arms × 2 melodia modes | `r04-threshold-sweep.json` | `Docs/R1-THRESHOLD-SWEEP.md` |
| **R-05** | **dettato** on the same excerpt, at its defaults and at its own threshold sweep | `r05-dettato-accuracy.json`, `r05-dettato-sweep.json` / `.csv` | `Docs/R1-DETTATO-ACCURACY.md` |
| **R-09** | **Silvet** (GPL-2.0, study-only, measured out of tree) over **all 30** of its configurations — 2 processing modes × 14 instrument packs + 2 fine-tune arms — plus a pitch-vs-timing diagnosis | `r09-silvet-accuracy.json`, `r09-silvet-sweep.csv`, `r09-silvet-diagnosis.json` | `Docs/R1-SILVET.md` |

**R-03's verdict:** the port is faithful (840 vs 841 notes against upstream
Python on the identical WAV; the salience tensors agree to 1.19e-07), but the
**model** is the bottleneck — its posterior floors at ≈ 0.10 on all 88 pitches
because it is a single-note model being asked for five-note polyphony — and
the **default separator makes it worse** (htdemucs moves 31.78 % of the energy
out of an a cappella vocals stem and mistakes the bass voice for bass guitar:
the low band's notes fall by 76.9 %).

**R-04's verdict:** the thresholds are worth about **+25 recall points**
(0.205 → 0.451) and **+11 F1 points** (0.221 → 0.333) over the shipped
setting, and the app's own amplitude gate (0.30) throws away two thirds of
what the decoder found — repaired to 0.15 it is worth another **+15.6 recall
points**. **But no setting reaches the 0.80 gate**: 0 of 2240 settings do,
the best recall any setting reaches is 0.780 at a precision of 0.050, and the
best honest F1 for Basic Pitch on this excerpt is **0.333**. Basic Pitch stays
the **fallback** (D-70 §3); the primary engine has to beat that number.

**R-05's verdict:** **dettato does not beat it.** At dettato's own defaults it
scores recall 0.156 / precision 0.454 / F1 0.232 on the bypass arm, and at its
own swept best F1 0.262 — below Basic Pitch's 0.451 / 0.333. Under **octave
equivalence** (the same matcher at `tol_midi = 12`) Basic Pitch still wins,
0.556 vs 0.493. dettato's precision is much higher (0.840 vs 0.441), so it is
**missing** notes, not inventing them. It is **not** discarded: it finds 14
proxy notes under octave equivalence that Basic Pitch misses (12 in strict
mode), and a union of the two engines reaches recall 0.815 in that mode —
**R-22** gets a union-chain row.

**R-09's verdict:** **Silvet does not beat Basic Pitch either, and it has no
vocal template to tune.** Over all 30 of its own configurations the best
strict F1 is **0.291** (the *Clarinet* pack), against Basic Pitch's 0.341;
the best strict recall any configuration reaches is **0.301** — against the
0.80 gate — and the best voiced-time coverage is 0.978. Under octave
equivalence it is competitive (best octave F1 0.583 vs Basic Pitch's 0.556),
but that is the mode the proxy is least trustworthy in. The diagnosis is
**specific**: only 27 of the 346 reference notes have their MIDI *never*
emitted, but the median nearest same-pitch note is **0.54 s** away (1.44 s
for the default pack) and only 78 of ~290 are within the gate's 100 ms;
widening the onset tolerance to 500 ms still only reaches recall 0.353. So
Silvet **hears the pitches and misses the note structure** — it reports a
sustained polyphony where the reference has articulated notes by five
singers. **The "voice/choir template" the task asks for does not exist in
Silvet** (its own README says so; its trainer is MATLAB-only and its
templates are compiled in), so the template question is queued as **R-09b**,
not answered here.

## Where the proxy itself is weakest (R-05's reference-support check)

`Tests/Spikes/reference_support_check.py` measures, in each proxy note's own
time span, the energy at the note's harmonic series (f0, 2f0, 3f0) against the
energy at its sub-harmonics (f0/2, f0/4). Where the sub-harmonics dominate,
the label has the signature of a harmonic being read as a fundamental. **This
is a spectral check, not a label** — it cannot tell a harmonic from a real high
voice, only the ear can. But it says where to spend the ear:

| part | evaluated | supported | median own/sub | | MIDI band | evaluated | supported | median own/sub |
|---|---|---|---|---|---|---|---|---|
| T1 | 96 | **0.302** | 0.52 | | 36–48 | 41 | 1.000 | 22.13 |
| T2 | 66 | **0.515** | 1.03 | | 48–55 | 60 | 0.800 | 13.08 |
| BARITENOR | 51 | 0.863 | 10.23 | | 55–62 | 81 | 0.901 | 9.90 |
| BARITONE | 73 | 0.822 | 10.42 | | **62–67** | 64 | **0.375** | 0.65 |
| BASS | 58 | 1.000 | 20.62 | | **67–72** | 61 | **0.279** | 0.49 |
| | | | | | 72–90 | 37 | 0.595 | 1.12 |

*(the proxy has 346 notes; 344 fall inside the 90–130 s window and can be
evaluated — the 2 that do not are skipped.)*

**In the tenor range the proxy is shaky** — MIDI 67–72 is supported by the audio
only 28 % of the time and 62–67 only 38 % (median own/sub below 1), and the
72–90 band is marginal (median 1.12). That is exactly the range where Basic
Pitch scores best and dettato scores worst. The full list of unsupported notes
is in the R-05 record (`reference_support.unsupported_notes`); those are the
notes to listen to first when correcting this file.

## Correcting it — the part of R-01 that needs ears

1. Listen to the excerpt and edit `spirit_of_god_90-130_proxy.csv` in any
   text editor or spreadsheet: delete wrong rows, add missing ones, fix
   `midi`, adjust `start_s` / `end_s`. Keep `part` one of the five names,
   times in seconds from the start of the recording. The `support` column
   may be kept, changed or dropped.
2. Start with the 65 notes of support ≤ 1 (19%), then the 116 of support 2.
3. Check rests: split or end notes at breaths.
4. Score anything against the result:

   ```bash
   python3 scripts/groundtruth/score.py corrected.csv estimate.json
   ```

   Note level: same MIDI, onset within 100 ms, one-to-one. Frame level:
   F1@50c, with `coverage` = the share of the reference's voiced frames
   covered within 50 cents — the gate's voiced-time coverage.

If correcting this is slower than labelling from scratch, label from
scratch. The proxy's only claim is that it is a starting point.

## Correcting it — with the page

`scripts/groundtruth/correct.html` does 1–3 above with the song in your ears
and the label under your eyes. It is one file: it makes no network request
and loads nothing from anywhere. Open it by double-clicking it, in Firefox.
It was written for, and checked in, **Firefox 160 on Linux**; other browsers
and other systems are untried.

1. **Recording** — the original FLAC or MP3, or a WAV of it. Firefox does
   not decode the ALAC `.m4a` stems the app writes, so use the original.
   **that file starts at** is where the file begins in the recording: 0 for
   the whole song or for the 0–130 s WAV of "Regenerating" below, 90 for a
   file cut from 90 s.
2. **Label** — `spirit_of_god_90-130_proxy.csv`, or a session file saved
   earlier. Either order. Leave **tuning** at +16 c for this recording.
3. Press **next unchecked ▶**. Notes come least machine support first (or by
   time, under **order**), and with **loop around it** ticked the page loops
   from just before the note to just after it.
4. Change what you hear is wrong (below), then **V** to mark it checked — it
   goes on to the next by itself.
5. **download truth .csv** is the reference `score.py` reads: the same
   columns as the file you loaded, nothing else. **save session .csv** is
   those notes plus a `checked` column — open that file next time to resume.

**Reading the roll.** One lane per part, bass at the bottom. A note's colour
is its machine support: red 0, orange 1, yellow 2, light green 3, green 4.
Blue is a note you added. Grey is a machine note whose pitch or part you
changed: it no longer has the machine's support, and its `support` cell is
saved empty.

**Hearing one part.** None of this separates voices. It is what a mix's two
channels and a band can give.

- **balance**, and **stereo / mid only / side only**. The two channels are
  two balances of the same performance (see the table above): mid only is
  what is the same in both, side only is what differs — voices panned to
  one side.
- **low cut / high cut**, or an **ear preset**: bass (high cut 500 Hz), inner
  voices (250–1600 Hz), top (low cut 600 Hz), flat. The cuts are the
  browser's own filters: in Firefox 160 one set to Q 0.7071 puts the level
  at its own cut-off at **+0.7 dB**, where a textbook second-order filter
  says −3.0 dB, and what comes out is nearest to a textbook Q of about 1.08
  (high-pass) / 1.06 (low-pass). Measured by rendering it offline, ten
  points across the band — the numbers are in the section below.
- A recording with **one channel** is loaded as two identical ones, so it
  comes out of both ears in every mode. Without that copy the page's
  balance matrix would take the one channel as its first channel only and
  the right ear would be silent — measured: left 0.0 dB, right −120 dB.
- **tones** plays the label's notes as tones over the song, at the label's
  pitch, so a note that is wrong in the label stands out against the voice
  singing it. The buttons after the slider choose which parts' tones sound;
  the slider at 0 silences them.
- **speed** 1× to 0.25×. **loop**: drag on the ruler.
- **focus** gives one part a lane three times as tall, and keeps next / back
  inside that part.

**Editing.** Click a note to select it; drag it to move; drag an edge to
resize. Drag on empty space, or double-click, to add a note there.
Right-click deletes. With a note selected the arrow keys move the note; with
none they move the playhead.

| Key | Does |
|---|---|
| `Space` | play / pause (click on the roll seeks) |
| `N`, `Shift+N` | next / back, through the unchecked notes |
| `V` | mark checked, and on to the next |
| `↑` `↓` | pitch ± 1 semitone (`Shift`: an octave); `Alt`: to the part above / below |
| `←` `→` | 10 ms earlier / later (`Shift`: 100 ms) |
| `[` `]`, `,` `.` | end earlier / later; start earlier / later |
| `S` | split at the playhead — the selected note, or the note under the playhead in the lane last clicked |
| `J` | join with the next note of the same part and pitch that starts within 0.6 s |
| `Delete` | delete |
| `F`, `+`, `-`, `Ctrl`+wheel | fit; zoom |
| `L`, `Escape`, `Home` | loop on / off; loop off and deselect; back to the start of the loop |
| `Ctrl+Z`, `Ctrl+Shift+Z` | undo, redo |

## What the page has been checked against

Two runs, on the Linux dev box, no audio hardware in it:

| | |
|---|---|
| `scripts/groundtruth/test_correct_page.js` | 92 checks, no browser: the label arithmetic, undo/redo, the keys, the drawn row, the exported rows. Runs on CI (`groundtruth-regress`). **It cannot check anything that needs a real browser, and says so.** |
| `scripts/groundtruth/smoke_firefox.js` (+ `smoke_inpage.js`, injected) | headless **Firefox 160.0.1**, the real page, the real label: **90 of 90 in-page checks**, 0 script errors. Window 1366×682 CSS px, devicePixelRatio 1. |

Measured in the browser, so it is not a claim in a comment:

- **The roll is drawn.** 1338×365 px, ~7000 distinct colours; the five
  support colours are all present in the screenshots, and in the focus shot
  the focused (BARITONE) lane takes ~21% of the roll's area, its
  support-0 pixels rising from 529 to 1156.
- **The filters are the browser's own.** Page ≡ a filter this test makes
  itself, within 0.05 dB at all ten points of the band. Cut-off 250 Hz
  (high-pass) is nearest to a textbook Q of 1.086, still 0.01 dB off;
  cut-off 600 Hz (low-pass) nearest Q 1.056, still 0.25 dB off. At the
  cut-off the browser returns **+0.7 dB for a Q of 0.7071**, +5.0 dB for
  Q 5 — i.e. the level at the cut-off is Q, in decibels, not −3.0 dB.
- **One channel, two ears.** Thirteen roads through this Firefox, level
  out for level in, left and right. Every road that ends in the page's own
  three (high-pass, low-pass, master gain) gives both ears at 0.0 dB. The
  one channel only disappears at the balance matrix's splitter: `left
  0.0 dB, right -120 dB` unfixed, `0.0 / 0.0 dB` with the page's copy.
  In side mode the two identical channels cancel (−120/−120 dB), which is
  what "side only" should do with a mono recording.
- **No network.** The page's source has no URL, no request/socket/beacon
  API, no worker, no external script, style or image. Firefox offered 13
  connections in 21.1 s with the page open, 15 in 23.3 s on a blank page in
  the same Firefox — every one a Mozilla service domain, Firefox's own
  start-up.
- **The label survives the page.** What the page saves is the committed
  label, byte for byte, before and after a full undo of every edit.

Not checked:

- **How any of it sounds.** The recording, the balance, the cuts and the
  tones were measured by rendering them offline; no one has listened to
  them. The numbers above are electrical, not musical.
- **Anything but Firefox 160 on Linux.** Other browsers and other systems
  are untried.
- **The label itself.** 346 notes, unchecked by any listener — see the
  top of this file.

## Regenerating

```bash
ffmpeg -i "<Spirit Of God>.flac" -map 0:a -t 130 -sample_fmt s16 -ar 44100 spirit_0_130_stereo.wav
python3 scripts/groundtruth/support.py spirit_0_130_stereo.wav 90 130 \
    --out spirit_of_god_90-130_proxy.json --csv spirit_of_god_90-130_proxy.csv \
    --note "UNVALIDATED machine first pass — not ground truth" \
    --provenance provenance.json
```

Run from the repository root, with the audio outside it. 38 s and 338 MB
peak RSS on the dev box (five balances, one at a time). The committed CSV
was regenerated from the committed tool and matched row for row, so the
result is reproducible. The JSON records the SHA-256 of the `annotate.py`
that made it; the committed proxy's is `ad2824a`'s. The method, every
measured parameter and the limits are in that file's docstring.
