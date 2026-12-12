# R1 — where the notes are lost (R-02's stage table)

**The question on the board (R-02):** "a table showing WHERE notes are lost",
from decoded audio through to what would be displayed, with note COUNTS and
VOICED-TIME COVERAGE at every stage — and, in the row's own words, *"if
assignment or the part range filter is discarding notes, THAT IS THE BUG —
find it here."*

**The short answer, measured on the real excerpt:** in the tracker that
produced the proxy, **neither suspect is discarding notes.** The part range
filter starved a part in **0 of 3446 frames**; the order constraint emptied
**0**; the assignment never left a part silent in **0**. What the notes are
lost by is (a) **64 of 410 note hypotheses dropped as too short** by
`--min-dur`, and (b) **the pitch moving** — lift the order constraint and
**4662 part-frames (27%) change their pitch**, which is the known label-swap
error type, not a lost note. The **coverage metric is saturated at 100% at
every stage** on this recording, so on this material it cannot localise
anything: the note COUNTS and the per-frame MOVEMENT do.

**What this is not.** There is still no reference to be accurate against
(R-01's hand label, D-71), so **nothing below is a recall, a precision, an F1
or an accuracy.** Every number is a count of things the pipeline made, or a
coverage of the mix's own energy.

---

## 1. What was run

| | |
|---|---|
| Input | `spirit_0_130_stereo.wav` — the ffmpeg-cut 0–130 s of 'Shower Power – Spirit Of God'; SHA-256 `91e7d531534ffb0dbc9ebb911dd746565b6d4402533fa00c4f5e8ef6149e9c25`, the hash already in `Tests/Spikes/GroundTruth/sources.sha256` |
| Excerpt | **90.000–130.000 s**, pan 0.5 (the plain mean of the two channels) |
| Frames | 3446 at 86.13 fps (hop 512 at 44.1 kHz); **40.01 s** |
| Tuning | **+16.1 cents** of A440 (the recording is sharp; the grid is re-centred on it) |
| Tool | `scripts/groundtruth/stages.py` (new) over `scripts/groundtruth/annotate.py` — the model-free DSP annotator that produced the proxy |
| Environment | Linux dev box, Python 3.12, numpy 2.5, **no model, no audio device** |
| Date | 2026-12-12 UTC |

**The audio is copyrighted and stays out of git.** Only the hashes are
committed.

**The pipeline the ladder describes** is the annotator's own, and the
annotator's stages are not the app's stages (see §7):

```
decoded audio → salience (comb matrix over a centred STFT) → relative salience
   → per-frame candidates (peak spacing, the strongest n_parts+2, and each
     register's own strongest pitch, hard-capped) → feasible ordered tuples
   (each part in its register, never below the part beneath it) → joint Viterbi
   → one pitch per part per frame → de-glitch → runs → notes ≥ --min-dur
   → onsets refined to the attack
```

## 2. The stage ladder (baseline)

The **voiced mask** is an ENERGY GATE on the mix — frame RMS against the
excerpt's own median — **not** a voice-activity model and **not** a per-part
mask: it says where the mix is loud, not which part is singing. Two gates are
reported so the table's sensitivity to the gate is visible: the annotator's
own (`--silence-rel` 0.02, i.e. −34 dB) and a stricter one (0.10, −20 dB).

**Both gates mark 100% of the excerpt voiced** (3446 of 3446 frames under
both) — this recording never falls 20 dB below its own median, which the
R-01 README already says ("neither recording has a quiet passage anywhere").
So every coverage cell below is 100.0%, and that is the finding, not a
rounding artefact.

| stage | what it is | counts | coverage (−34 dB) | coverage (−20 dB) |
|---|---|---|---|---|
| 1 decoded audio | the mix, pan-weighted to one channel; frames of the STFT | 3446 frames | — | — |
| 2 salience peaks | pitches the comb-salience offers after the spacing rule | 44721 pitch-frames (12.98 per active frame, max 16) | 100.0% | 100.0% |
| 3 note hypotheses | candidates: the strongest pitches plus each register's own | 24122 candidate pitch-frames; 0 frames over the `--max-states` cap; 142 candidates in no part's register | 100.0% | 100.0% |
| 4 assignment (Viterbi tuple) | one ordered tuple per frame; a part may be left silent | 17230 part-pitch-frames; 0 frames left a part silent; 0 left ALL parts silent | 100.0% | 100.0% |
| 5 post-deglitch (runs) | maximal runs of equal pitch per part | 410 runs (98 runs absorbed by deglitch) | 100.0% | 100.0% |
| 6 post-min-duration (notes) | runs at least `--min-dur` long; the rest are dropped | **346 notes (64 runs dropped as too short)** | 100.0% | 100.0% |
| 7 displayed (onsets refined) | the notes the page would draw; onsets moved to the attack | 346 notes | 100.0% | 100.0% |

**How to read the ladder.** From stage 2 to stage 4 the count falls from
44 721 salience pitch-frames to 17 230 part-pitch-frames, and **that fall is
structural, not a loss**: the output holds at most one pitch per part per
frame, and five parts × 3446 frames = 17 230 exactly — every part is given a
pitch in every frame. The candidate stage keeps 7 of the ~13 peaks the
salience offers per frame (the strongest 5+2, plus the register
guarantees); the `--max-states` cap was **never** hit (0 frames).

**The real losses are in stage 6 and in the pitch itself.** 410 note
hypotheses become 346 notes: **64 runs (16%) are shorter than 90 ms and are
dropped**; 98 more are absorbed by de-glitching (a pitch that dips for under
93 ms and comes back is not a note).

## 3. Per part (baseline)

| part | register | frames with NO candidate in the register | runs (decoded) | after deglitch | dropped as too short | notes | frames with a pitch | frames covered by a note | note time | median MIDI |
|---|---|---|---|---|---|---|---|---|---|---|
| BASS | 36–60 | 0 | 82 | 72 | 13 | 59 | 100.0% | 98.3% | 39.33 s | 43.0 |
| BARITONE | 43–64 | 0 | 114 | 90 | 17 | 73 | 100.0% | 98.0% | 39.21 s | 55.0 |
| BARITENOR | 50–69 | 0 | 83 | 65 | 14 | 51 | 100.0% | 98.3% | 39.32 s | 58.0 |
| T2 | 55–74 | 0 | 90 | 74 | 8 | 66 | 100.0% | 98.4% | 39.37 s | 65.0 |
| T1 | 60–79 | 0 | 139 | 109 | 12 | 97 | 100.0% | 97.4% | 38.95 s | 70.0 |

**No part is ever starved, and no part ever rests.** The five registers
overlap and together cover 36–79 without a gap, and the candidate rule
always keeps each register's strongest pitch — so a part always has
something to say, and the tracker never says "this part is silent". The
per-part coverage (97–98% of the frames carrying a note) is the *note
coverage*, and the missing 2–3% is exactly the short runs dropped in stage 6.

## 4. The two suspects, and the counterfactuals

Two things were changed, one at a time, over the whole excerpt:

* **crossing** — the parts may cross (the ordered-tuple constraint off). The
  only thing that changes: a part is still silent only when its register
  holds no candidate, and every part's choice is independent of the others.
* **wide** — every part's register widened by **6 semitones** (the range
  filter relaxed).

| variant | notes | coverage (−34 dB) | frames a part is silent | register-starved frames | order-blocked frames | max tuples in a frame |
|---|---|---|---|---|---|---|
| baseline (for comparison) | 346 | 100.0% | 0 | 0 | 0 | 586 |
| crossing | 338 | 100.0% | 0 | 0 | 0 | 3360 |
| wide | 352 | 100.0% | 0 | 0 | 0 | 987 |

| variant | notes matched to the baseline (same part, same MIDI, onset within 100 ms) | baseline notes with no match | variant notes with no match | part-frames whose pitch moved | …of which both sides were sounding |
|---|---|---|---|---|---|
| crossing | 247 | **99** | 91 | **4662** (27% of 17 230) | 4662 |
| wide | 333 | 13 | 19 | **311** (1.8%) | 311 |

| part | baseline | crossing | wide |
|---|---|---|---|
| BASS | 59 | 62 | 58 |
| BARITONE | 73 | 70 | 76 |
| BARITENOR | 51 | 52 | 54 |
| T2 | 66 | 63 | 67 |
| T1 | 97 | 91 | 97 |

**The part range filter: not the bug.** It starved a part in **0 frames**.
Widening every register by six semitones moves **311 of 17 230 part-frames
(1.8%)** and changes the note count by **6** (346 → 352). The filter is doing
almost nothing on this material, because the registers overlap and cover the
whole range the parts sing in.

**The assignment: it does not discard notes, it MOVES them.** Lifting the
order constraint changes **4662 part-frames (27%)** and **99 of the 346
notes** — while the note COUNT barely moves (346 → 338, i.e. 8 fewer). That
is the known error type from the R-01 split-half analysis ("inner voices swap
labels: the parts are assigned as the ascending pitches of the moment"): the
order constraint decides *which part holds which pitch* in the frames where
two voices are close, and that decision is not the singer's. **It is a
labelling error, not a loss of notes** — and, with no hand label, there is
nothing here that says which labelling is right.

## 5. What the coverage metric does and does not say here

The board defines coverage as "the fraction of voiced audio time covered by
≥1 note", measured against a VAD-derived voiced mask of the mix. On this
excerpt **that mask is the whole excerpt** under both gates, so the metric
reads 100% at every stage and **cannot discriminate between stages**. It is
not broken — it is the wrong instrument for material with no rests. Two
consequences, stated plainly:

1. **R-02's verdict for this material rests on the counts and the movement
   numbers**, not on coverage.
2. **Coverage will only become informative on material with rests** (or with
   a per-part VAD, which does not exist yet — see §7). The R-01 recording
   cannot supply that: "whether a part is rested correctly cannot be tested
   on this material" (R-01 README).

## 6. The combination ('wide AND crossing')

Relaxing both at once makes the tuple space explode: with the registers
widened, each part may choose any of the candidates in its own (now
overlapping) register, and the Viterbi's transition is O(tuples²). Measured:
**14 406 tuples in a frame**, and **10 minutes of wall clock for FIVE seconds
of audio at 1.2 GB peak RSS** on this dev box. The four variants were
therefore run on the same **5 s** window, so the four are comparable:

| variant | notes | coverage (−34 dB) | frames a part is silent | register-starved frames | order-blocked frames | max tuples in a frame |
|---|---|---|---|---|---|---|
| baseline | 35 | 100.0% | 0 | 0 | 0 | 510 |
| crossing | 38 | 100.0% | 0 | 0 | 0 | 2700 |
| wide | 38 | 100.0% | 0 | 0 | 0 | 918 |
| wide+crossing | 38 | 100.0% | 0 | 0 | 0 | 14 406 |

| variant | notes matched to the baseline | baseline notes with no match | variant notes with no match | part-frames whose pitch moved |
|---|---|---|---|---|
| crossing | 25 | 10 | 13 | 300 |
| wide | 35 | 0 | 3 | 26 |
| wide+crossing | 21 | 14 | 17 | 544 |

The combination buys **no notes** over `crossing` alone (38 either way) and
costs the whole excerpt's runtime. **The two suspects are separable, and
neither of them is where notes are lost.**

## 7. What this does NOT cover

- **THE APP'S OWN PIPELINE IS NOT INSTRUMENTED HERE.** The ladder is the
  **Python annotator's** — the code that produced the proxy — not the app's
  `Engine/` transcription path (Basic Pitch's posterior → assignment → range
  filter), and not a separation stem. **This dev box has no Swift
  toolchain**, so the app's stages cannot be run here at all; the app's input
  parity, its Basic Pitch thresholds and the bake-off are R-03, R-04 and
  R-22's rows. R-02 measures the reference generator, because that is the
  pipeline whose output the human is correcting.
- **NO ACCURACY.** There is no reference: no recall, no precision, no F1, no
  gate number. R-01's hand label (D-71) is what turns counts into accuracy.
- **THE MASK IS NOT A VAD.** It is the mix's frame RMS against its median —
  an energy gate. It cannot tell BASS from T1, and it cannot tell a singer
  from a room.
- **THE "DISPLAYED" STAGE IS THE CORRECTION PAGE'S ROLL**, not the app's
  learner-mode canvas. The annotator has no UI; stage 7 is the note list
  with its onsets moved to the attack, which is what the page draws.
- **ONE RECORDING, ONE EXCERPT, ONE BALANCE** (pan 0.5). The R-01
  split-half analysis (§4 of the GroundTruth README) shows the left and
  right balances disagree on 42% of part-frames; the numbers here are the
  mean balance's.

## 8. The instrumented annotator reproduces the committed proxy

The instrumentation was added **without touching the decode path**, and that
is checked rather than asserted: the committed
`Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv` was regenerated
with the instrumented tool at the same settings (pan 0.5, 90–130 s) and
compared row for row — **346 rows, identical in content and order**
(`part,start_s,end_s,midi`; the committed file's fifth column is the
support count, which support.py adds). The fixture regression
(`scripts/groundtruth/regress.py`, on CI as `groundtruth-regress`) still
passes every row, including the two that must fail.

## 9. Re-running

```bash
python3 scripts/groundtruth/stages.py <the 0-130 s WAV> 90 130 \
    --combo-window 5 --md stages.md --out stages.json
```

Wall clock on this dev box: about 25 minutes, of which 10 are the
combination window; peak RSS 1.2 GB (the combination variant). The
machine-readable record of the run behind this document is committed at
`Tests/Spikes/GroundTruth/r02-stage-stats.json`.

## 10. What follows from this

1. **The Python tracker is not the place where the app's song-side notes are
   lost** — the suspects the board named are both innocent here. The app's
   own path (R-03, R-04) and the bake-off (R-22) are where the human's
   complaint ("notes from the song are missed almost completely") must be
   looked for.
2. **The two things that do cost notes here are cheap to fix and worth
   trying in the app's path too**: the minimum-duration filter (16% of the
   note hypotheses) and the de-glitch rule. Both trade a missed short note
   against a false one — **and with no hand label, neither can be tuned
   honestly yet** (D-71).
3. **The assignment's instability (27% of part-frames) is a labelling
   problem, and it is the one the split-half analysis already saw.** It
   cannot be scored until the label exists.
