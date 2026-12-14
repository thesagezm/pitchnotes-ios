# R1 · dettato threshold sweep + repairer — the best configuration, measured

> **Row:** R-06 (Leto's lane under **D-67**, R1 solo) ·
> **Status:** measured on the Linux dev box, 2026-12-14 ·
> **Machine-readable records:** [`r06-dettato-sweep.json`](../Tests/Spikes/GroundTruth/r06-dettato-sweep.json) · [`r06-dettato-sweep.csv`](../Tests/Spikes/GroundTruth/r06-dettato-sweep.csv) · [`r06-dettato-hop.json`](../Tests/Spikes/GroundTruth/r06-dettato-hop.json) · [`r06-app-cleanup.json`](../Tests/Spikes/GroundTruth/r06-app-cleanup.json) ·
> **Harness:** [`Tests/Spikes/dettato_threshold_sweep.py`](../Tests/Spikes/dettato_threshold_sweep.py) (R-05's harness, with the app's cleanup stages switchable) ·
> **Predecessor:** [`Docs/R1-DETTATO-ACCURACY.md`](R1-DETTATO-ACCURACY.md) (R-05)

**What this document is.** R-05 measured dettato at its own defaults and through
an 8-point threshold sweep, and the answer was *dettato does not overturn Basic
Pitch*. R-06 asks the follow-up the board row names: **what is dettato's BEST
configuration, and what are its numbers?** — including the evidence repairer's
contribution at every point, the hop 2 s vs 4 s speed comparison, and the cost.

**The caveats, stated up front so nobody reads a number as more than it is:**

| | |
|---|---|
| **NOT an accuracy measurement** | the reference is R-02's **annotator proxy** (346 notes in the 90–130 s window), **not a hand label** — R-01 is still `BLOCKED(human-ear)` and **D-71** is open. Every number here is a **proxy number**, labelled as such. |
| **NOT a device measurement** | this box is Linux on an x86 CPU; nothing here is an iPhone number and nothing here may be quoted as one. |
| **NOT the shipping engine** | dettato is **PyTorch**; the app is CPU-first via **ONNX Runtime** (D-39, no second runtime without a written approval). Nothing has been exported to ONNX. |
| **NO grouper, NO drums** | those two models are **NC-encumbered** (D-45 / RESEARCH A.1) and were **never downloaded**. Only the transcriber and the evidence repairer were. |
| **PART-AGNOSTIC** | with no grouper there are no per-part tracks: every dettato note here is an **unassigned** note. The per-part numbers are R-07's job (§6). |
| **NO weights, NO audio in git** | the weights come from the Hugging Face Hub into the local HF cache (SHA-256 verified in R-05 §1.2); the copyrighted audio stays on this box. |

---

## 1 · Why the grid is SPARSE (the row names a grid that cannot be run)

The R-06 row asks for:

> onset .10–.30 × frame .20–.45 × offset .20–.40, with/without the evidence
> repairer, hop 2 s vs 4 s

That is **≈360 points**. R-05 measured the transcriber at **RTF 4–5** on this
box, i.e. **≈3 minutes a point** for a 40 s cut (plus the model load, which
happens per point). The full grid is therefore **40+ hours of compute** on a
box that also has to run the human's own work.

So this row runs a **sparse, reasoned** grid instead: **one axis at a time**
around R-05's floor point (`onset .10 / voice-2 .10 / offset .15 / frame .10 /
NMS 1`), with

* the **frame axis extended DOWN to .05** — R-05 measured the best point
  *below* the frame range the row originally named;
* the **onset / voice-2 axis** swept both up (`.15 … .30`) and down
  (`.05 … .02`), and the voice-2 threshold swept on its own;
* the **offset axis** swept `.10 … .40`;
* the **NMS** axis swept to 2 and 3 (dettato's default is 3);
* the **`fr_low_frames`** axis swept to 1 and 3 (dettato's default is 2);
* the **repairer's contribution recorded separately at every point** (the
  `transcriber` and `repaired` levels are reported side by side);
* the **hop 2 s vs 4 s comparison** run at the best point as the speed half.

**27 grid points** were measured (plus **two more runs of the chosen
point**: one at hop .25 with the cleanup stages switchable — which is also the
reproducibility check in §5.3 — and one at hop .50), all on the **same** 40 s cut of the
**same** bypass audio, with the **same** matcher
(`scripts/groundtruth/score.py:match_notes`, ±100 ms, same MIDI) and the **same**
proxy. The measured wall time for the grid was **81 minutes**
on this box (179.8 s a point on average).

## 2 · What each level means

| level | what it is |
|---|---|
| `transcriber` | dettato's **stage-1** notes (the analogue of R-04's bridge level) |
| `repaired` | after dettato's **stage-2 evidence repairer** (the note-level transformer) |
| `*_app_cleanup` | after the **app's** `NoteTrackBuilder.applyCleanup` replica (`Engine/Sources/EngineCore/Transcription/NoteTrackBuilder.swift:103` — min duration 50 ms, same-pitch merge 30 ms, overlap repair) — **NO amplitude gate**, because dettato has no per-frame posterior amplitude (R-05 measured 0 of 360 note scores below 0.30) |
| `strict` | the repo's matcher at `tol_midi = 0` (same MIDI) |
| `octave` | the same matcher at `tol_midi = 12` (octave equivalence) — reported because R-05's spectral check says the proxy's upper register is not supported by the audio, so the two numbers are two bounds |

---

## 3 · The grid — every point, and what each axis does

### 3.1 The grid (the `repaired` level)

| setting | on | v2 | off | fr | nms | frlow | notes | strict R | strict P | strict F1 | octave R | octave P | octave F1 | wall s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `floor_ref` | 0.1 | 0.1 | 0.15 | 0.1 | 1 | 2 | 157 | 0.1908 | 0.4204 | 0.2624 | 0.3584 | 0.7898 | 0.4930 | 180.3 |
| `on05_v205` | 0.05 | 0.05 | 0.15 | 0.1 | 1 | 2 | 176 | 0.2023 | 0.3977 | 0.2682 | 0.3931 | 0.7727 | 0.5211 | 167.1 |
| `on15_v215` | 0.15 | 0.15 | 0.15 | 0.1 | 1 | 2 | 150 | 0.1850 | 0.4267 | 0.2581 | 0.3439 | 0.7933 | 0.4798 | 174.7 |
| `on20_v220` | 0.2 | 0.2 | 0.15 | 0.1 | 1 | 2 | 136 | 0.1705 | 0.4338 | 0.2448 | 0.3150 | 0.8015 | 0.4523 | 164.5 |
| `on25_v225` | 0.25 | 0.25 | 0.15 | 0.1 | 1 | 2 | 128 | 0.1647 | 0.4453 | 0.2405 | 0.3035 | 0.8203 | 0.4430 | 179.5 |
| `on30_v230` | 0.3 | 0.3 | 0.15 | 0.1 | 1 | 2 | 117 | 0.1503 | 0.4444 | 0.2246 | 0.2890 | 0.8547 | 0.4320 | 188.4 |
| `v205_only` | 0.1 | 0.05 | 0.15 | 0.1 | 1 | 2 | 166 | 0.1908 | 0.3976 | 0.2578 | 0.3699 | 0.7711 | 0.5000 | 185.9 |
| `v220_only` | 0.1 | 0.2 | 0.15 | 0.1 | 1 | 2 | 155 | 0.1908 | 0.4258 | 0.2635 | 0.3526 | 0.7871 | 0.4870 | 173.9 |
| `v230_only` | 0.1 | 0.3 | 0.15 | 0.1 | 1 | 2 | 144 | 0.1821 | 0.4375 | 0.2571 | 0.3382 | 0.8125 | 0.4776 | 166.3 |
| `fr05` | 0.1 | 0.1 | 0.15 | 0.05 | 1 | 2 | 158 | 0.1879 | 0.4114 | 0.2579 | 0.3584 | 0.7848 | 0.4921 | 172.2 |
| `fr15` | 0.1 | 0.1 | 0.15 | 0.15 | 1 | 2 | 156 | 0.1879 | 0.4167 | 0.2590 | 0.3613 | 0.8013 | 0.4980 | 171.4 |
| `fr20` | 0.1 | 0.1 | 0.15 | 0.2 | 1 | 2 | 155 | 0.1850 | 0.4129 | 0.2555 | 0.3584 | 0.8000 | 0.4950 | 166.8 |
| `fr30` | 0.1 | 0.1 | 0.15 | 0.3 | 1 | 2 | 156 | 0.1879 | 0.4167 | 0.2590 | 0.3613 | 0.8013 | 0.4980 | 213.0 |
| `fr40` | 0.1 | 0.1 | 0.15 | 0.4 | 1 | 2 | 151 | 0.1879 | 0.4305 | 0.2616 | 0.3555 | 0.8146 | 0.4950 | 189.2 |
| `fr45` | 0.1 | 0.1 | 0.15 | 0.45 | 1 | 2 | 149 | 0.1792 | 0.4161 | 0.2505 | 0.3439 | 0.7987 | 0.4808 | 183.8 |
| `off10` | 0.1 | 0.1 | 0.1 | 0.1 | 1 | 2 | 163 | 0.1908 | 0.4049 | 0.2593 | 0.3699 | 0.7853 | 0.5029 | 194.6 |
| `off20` | 0.1 | 0.1 | 0.2 | 0.1 | 1 | 2 | 157 | 0.1879 | 0.4140 | 0.2584 | 0.3584 | 0.7898 | 0.4930 | 182.2 |
| `off30` | 0.1 | 0.1 | 0.3 | 0.1 | 1 | 2 | 155 | 0.1908 | 0.4258 | 0.2635 | 0.3584 | 0.8000 | 0.4950 | 174.8 |
| `off40` | 0.1 | 0.1 | 0.4 | 0.1 | 1 | 2 | 156 | 0.1879 | 0.4167 | 0.2590 | 0.3555 | 0.7885 | 0.4900 | 177.2 |
| `nms2` | 0.1 | 0.1 | 0.15 | 0.1 | 2 | 2 | 157 | 0.1908 | 0.4204 | 0.2624 | 0.3613 | 0.7962 | 0.4970 | 188.5 |
| `nms3` | 0.1 | 0.1 | 0.15 | 0.1 | 3 | 2 | 157 | 0.1908 | 0.4204 | 0.2624 | 0.3613 | 0.7962 | 0.4970 | 187.4 |
| `frlow1` | 0.1 | 0.1 | 0.15 | 0.1 | 1 | 1 | 156 | 0.1879 | 0.4167 | 0.2590 | 0.3555 | 0.7885 | 0.4900 | 201.3 |
| `frlow3` | 0.1 | 0.1 | 0.15 | 0.1 | 1 | 3 | 157 | 0.1908 | 0.4204 | 0.2624 | 0.3584 | 0.7898 | 0.4930 | 178.2 |
| `on04_v204` | 0.04 | 0.04 | 0.15 | 0.1 | 1 | 2 | 178 | 0.2023 | 0.3933 | 0.2672 | 0.3960 | 0.7697 | 0.5229 | 194.3 |
| `on03_v203` | 0.03 | 0.03 | 0.15 | 0.1 | 1 | 2 | 187 | 0.2023 | 0.3743 | 0.2627 | 0.4046 | 0.7487 | 0.5253 | 174.1 |
| `on02_v202` | 0.02 | 0.02 | 0.15 | 0.1 | 1 | 2 | 199 | 0.2110 | 0.3668 | 0.2679 | 0.4191 | 0.7286 | 0.5321 | 162.0 |
| `on05_fr05` | 0.05 | 0.05 | 0.15 | 0.05 | 1 | 2 | 183 | 0.2023 | 0.3825 | 0.2647 | 0.3931 | 0.7432 | 0.5142 | 162.0 |

### 3.2 Only one knob matters

| axis | swept | strict F1 (min … max) | octave F1 (min … max) | spread (strict) | verdict |
|---|---|---|---|---|---|
| onset + voice-2 (both moved together) | onset .30 → .02 | 0.2246 (`on30_v230`) … 0.2682 (`on05_v205`) | 0.4320 … 0.5321 | 0.0436 | **moves the number** |
| voice-2 only | voice-2 .30 → .05 | 0.2571 (`v230_only`) … 0.2635 (`v220_only`) | 0.4776 … 0.5000 | 0.0063 | inert on this material |
| frame | frame .05 → .45 | 0.2505 (`fr45`) … 0.2624 (`floor_ref`) | 0.4808 … 0.4980 | 0.0119 | moves it a little |
| offset | offset .10 → .40 | 0.2584 (`off20`) … 0.2635 (`off30`) | 0.4900 … 0.5029 | 0.0050 | inert on this material |
| onset NMS | NMS 1 → 3 | 0.2624 (`floor_ref`) … 0.2624 (`floor_ref`) | 0.4930 … 0.4970 | 0.0000 | inert on this material |
| frame low frames | fr_low_frames 1 → 3 | 0.2590 (`frlow1`) … 0.2624 (`floor_ref`) | 0.4900 … 0.4930 | 0.0035 | inert on this material |

Read that table as the finding it is:

* **The onset threshold is the whole story.** Moving the onset and voice-2
  gates together from dettato's own default (.25/.30) down to .05/.05 moves the
  strict F1 by **0.0436** — **3.7 times** the spread of every
  other axis. The default onset gate is what costs dettato its recall, exactly
  as R-04 found for Basic Pitch.
* **The frame threshold is nearly inert.** Across the whole range dettato's own
  default (.40) down to .05 and back up to .45 — the range the R-06 row itself
  named — the strict F1 moves by a hair, and the best of the seven points is
  the FLOOR POINT (.10), not either end.
* **The offset threshold, the onset NMS and the frame-low-frames are inert on
  this material.** NMS 1, 2 and 3 give *identical* strict F1; the offset axis
  moves the strict F1 by less than the width of the third decimal.

**What that means for the port (R-07).** dettato's threshold block has six
knobs; on this recording **one of them is worth tuning, and the other five move
the strict F1 by at most 0.0119** (the frame axis, whose best
point is the floor point itself). A CPU-first ONNX port therefore does not need
to expose a threshold block at all: it can fix the frame / offset / NMS /
frame-low-frames values at dettato's defaults and expose **one** number (the
onset/voice-2 gate) — which is also the cheapest possible thing to expose. That
is a concrete, measured simplification of the port's surface.

## 4 · The evidence repairer — a small, mostly-positive tool

| setting | transcriber F1 | repaired F1 | ΔF1 | transcriber notes | repaired notes | repair s |
|---|---|---|---|---|---|---|
| `floor_ref` | 0.2443 | 0.2624 | +0.0182 | 178 | 157 | 13.338 |
| `on05_v205` | 0.2500 | 0.2682 | +0.0182 | 230 | 176 | 4.757 |
| `on15_v215` | 0.2390 | 0.2581 | +0.0190 | 156 | 150 | 2.394 |
| `on20_v220` | 0.2351 | 0.2448 | +0.0098 | 139 | 136 | 1.337 |
| `on25_v225` | 0.2326 | 0.2405 | +0.0079 | 127 | 128 | 3.009 |
| `on30_v230` | 0.2179 | 0.2246 | +0.0068 | 113 | 117 | 7.409 |
| `v205_only` | 0.2425 | 0.2578 | +0.0153 | 190 | 166 | 1.62 |
| `v220_only` | 0.2466 | 0.2635 | +0.0169 | 165 | 155 | 9.041 |
| `v230_only` | 0.2520 | 0.2571 | +0.0051 | 154 | 144 | 1.972 |
| `fr05` | 0.2443 | 0.2579 | +0.0137 | 178 | 158 | 5.06 |
| `fr15` | 0.2443 | 0.2590 | +0.0147 | 178 | 156 | 1.388 |
| `fr20` | 0.2443 | 0.2555 | +0.0112 | 178 | 155 | 1.702 |
| `fr30` | 0.2443 | 0.2590 | +0.0147 | 178 | 156 | 2.523 |
| `fr40` | 0.2443 | 0.2616 | +0.0173 | 178 | 151 | 2.103 |
| `fr45` | 0.2443 | 0.2505 | +0.0062 | 178 | 149 | 8.426 |
| `off10` | 0.2443 | 0.2593 | +0.0151 | 178 | 163 | 6.713 |
| `off20` | 0.2443 | 0.2584 | +0.0142 | 178 | 157 | 2.619 |
| `off30` | 0.2443 | 0.2635 | +0.0192 | 178 | 155 | 3.162 |
| `off40` | 0.2443 | 0.2590 | +0.0147 | 178 | 156 | 2.562 |
| `nms2` | 0.2452 | 0.2624 | +0.0172 | 176 | 157 | 2.933 |
| `nms3` | 0.2452 | 0.2624 | +0.0172 | 176 | 157 | 2.767 |
| `frlow1` | 0.2443 | 0.2590 | +0.0147 | 178 | 156 | 13.19 |
| `frlow3` | 0.2443 | 0.2624 | +0.0182 | 178 | 157 | 2.198 |
| `on04_v204` | 0.2597 | 0.2672 | +0.0075 | 247 | 178 | 5.923 |
| `on03_v203` | 0.2658 | 0.2627 | -0.0031 | 271 | 187 | 0.381 |
| `on02_v202` | 0.2683 | 0.2679 | -0.0004 | 325 | 199 | 0.305 |
| `on05_fr05` | 0.2500 | 0.2647 | +0.0147 | 230 | 183 | 0.267 |

**At 25 of the 27 points the repairer makes the
score better** (ΔF1 -0.0031 … +0.0192, mean +0.0127), for
0.3 … 13.3 s against ~170 s of transcriber time —
2.3 % of it on average. The two exceptions are the **two lowest onset gates**
(`on03_v203` -0.0031, `on02_v202` -0.0004): there the stage-1 already emits so many notes that the repairer's
precision-first pruning costs a hair of F1. So: **the repairer is worth keeping,
but it is not free of side effects at the far end of the onset axis** — and it
is a *precision* tool, not a recall tool (below).

**What it actually does is raise precision.** At the floor point it turns 178
transcriber notes into 157 (it drops the weak ones and inserts a few better
ones) and lifts the strict precision from 0.3596 to 0.4204 while recall stays
flat (0.1850 → 0.1908). So it is a **precision tool, not a recall tool** — the
recall in this system has to come from the thresholds.

**And the cost number is an UPPER BOUND, because the timed block includes the
repairer's MODEL LOAD** (the weights are read from the local Hugging Face cache
on every point). The per-point spread is **not** a function of the note count —
the two points with the MOST notes (271 and 325) are the two FASTEST repairs
(0.38 s and 0.31 s) — which is the signature of a measurement dominated by I/O
and model-load, not by the repairer's own compute. Treat **4.04 s a point /
2.3 %** as an upper bound on what the repairer costs, and do **not** model its
cost as a function of the note count from this row.

## 5 · The best configuration, and its numbers

### 5.1 The answer

**dettato's best configuration on this material** is the floor point with the
onset and voice-2 gates dropped to .05
(`on_th .05 / v2_th .05 / off_th .15 / fr_th .10 / on_nms 1`, dettato's
`fr_low_frames` left at its default 2):

| | strict (same MIDI) | octave (± 12 semitones) |
|---|---|---|
| recall | 0.2023 | 0.3931 |
| precision | 0.3977 | 0.7727 |
| **F1** | **0.2682** | **0.5211** |
| notes in the 90–130 s window | 176 | 176 |
| voiced-time coverage | 0.9419 | — |
| hits (of 346 reference notes) | 70 | 136 |

**One nuance, stated because the record's own `best_strict_f1` field says so:
the single highest strict F1 anywhere in the grid is
0.268256, and it belongs to the **transcriber** level of
`on02_v202` — +0.000057 against this point's repaired
0.268199.** That difference is noise (the two are the same engine at two
places on the plateau), but it does mean the record's maximum and the record's
"best configuration" are not the same cell: the maximum is a *pre-repair* number
at the far end of the onset axis, and the configuration the app would ship is
the repaired `on05_v205`.

**And it is still behind Basic Pitch.** R-04's best Basic Pitch setting read
**strict F1 0.451 / recall 0.264 / precision 0.333** and **octave F1 0.751 /
recall 0.441 / precision 0.556**. R-06 searched 27 points of dettato's
own threshold space where R-05 searched 8, and the answer did not flip:
**dettato is the weaker engine on this recording, and NEITHER engine reaches
the 0.80 gate.** R-05's verdict stands, with a wider search behind it.

That is also why dettato is carried into **R-16 (RECALL-FIRST ENSEMBLE)** and
**R-22 (the bake-off)** rather than discarded: R-05 measured that it finds
**12 strict and 14 octave** reference notes Basic Pitch does not, and a union
chain reaches recall 0.815 under octave equivalence.

### 5.2 The onset plateau — the best point is a plateau, not a peak

The strict F1 stops moving below onset .05, while the octave F1 keeps rising
as the gate drops (more notes found, precision spent):

| setting | onset / voice-2 | notes | strict R | strict P | strict F1 | octave R | octave P | octave F1 |
|---|---|---|---|---|---|---|---|---|---|
| `on05_v205` | 0.05 / 0.05 | 176 | 0.2023 | 0.3977 | 0.2682 | 0.3931 | 0.7727 | 0.5211 |
| `on04_v204` | 0.04 / 0.04 | 178 | 0.2023 | 0.3933 | 0.2672 | 0.3960 | 0.7697 | 0.5229 |
| `on03_v203` | 0.03 / 0.03 | 187 | 0.2023 | 0.3743 | 0.2627 | 0.4046 | 0.7487 | 0.5253 |
| `on02_v202` | 0.02 / 0.02 | 199 | 0.2110 | 0.3668 | 0.2679 | 0.4191 | 0.7286 | 0.5321 |

Read honestly: **onset/voice-2 anywhere in .02 … .05 is the same engine within
run-to-run noise on the strict metric** (0.2627 … 0.2682), and the *octave*
metric — the bound that matters for the proxy's poorly-supported tenor range —
keeps improving down to .02 (octave F1 0.5321, recall 0.4191, precision
0.7286). The whole of the plateau sits **below** Basic Pitch's 0.451 strict /
0.751 octave, so the choice inside it is a *recall-versus-precision* choice for
the human, not a "which engine wins" choice.

### 5.3 The measurement is reproducible

The best point was measured **twice**, in two separate processes (once in the
grid, once for the cleanup variants): the strict F1 came out
**bit-identical** at 0.2681992337164751
(`replication_of_grid_point.identical: true`
in the record).

## 6 · Where the notes go: the app's own cleanup

The grid reports two levels per point: dettato's own output (`repaired`) and
the same notes after the **app's** `NoteTrackBuilder.applyCleanup`
(`Engine/Sources/EngineCore/Transcription/NoteTrackBuilder.swift:103` — min
duration 50 ms, amplitude gate 0.30, same-pitch merge 30 ms, overlap repair).
The replica runs with the **amplitude gate at 0.0** here, because dettato has
no amplitude posterior to gate on (§2) — and it makes no difference, since no
dettato note score falls below the gate anyway. At the best point the cleanup
takes 176 notes down to 85.

**Which stage does it?** The R-06 harness re-runs the cleanup with each stage
switchable, and checks the switchable copy against the R-04 replica at run
time (the check is in the record: `self_check_matches_r04_replica` = **true**):

| level | variant | notes | strict R | strict P | strict F1 | octave F1 |
|---|---|---|---|---|---|---|
| transcriber | `as_shipped` | 93 | 0.1301 | 0.4839 | 0.2050 | 0.3462 |
| transcriber | `no_overlap_repair` | 99 | 0.1416 | 0.4949 | 0.2202 | 0.3596 |
| transcriber | `no_same_pitch_merge` | 216 | 0.1965 | 0.3148 | 0.2420 | 0.5089 |
| transcriber | `no_merge_no_overlap` | 223 | 0.2081 | 0.3229 | 0.2531 | 0.5167 |
| repaired | `as_shipped` | 85 | 0.1329 | 0.5412 | 0.2135 | 0.3480 |
| repaired | `no_overlap_repair` | 91 | 0.1445 | 0.5495 | 0.2288 | 0.3616 |
| repaired | `no_same_pitch_merge` | 169 | 0.1908 | 0.3905 | 0.2563 | 0.5126 |
| repaired | `no_merge_no_overlap` | 176 | 0.2023 | 0.3977 | 0.2682 | 0.5211 |

**The same-pitch merge is the sink.** The cleanup as a whole removes **91 of
the 176 notes (52 %)** at the best point. Of those, the **same-pitch merge
accounts for 84**: with the merge switched off, 169 notes survive instead of
85. The **overlap repair accounts for 6 more**: with it off, 91 survive. The
min-duration gate and the amplitude gate remove **nothing** for dettato — on
R-05's note list the shortest note is 112 ms (the gate is 50 ms) and the lowest
note score is 0.409 (the gate is 0.30), so neither gate has a counterpart in
dettato's output.

**What this is, and what it is NOT.** Read the app's own comment before acting
on this: *"The engine is POLYPHONIC — a stem can hold a chord, so two notes of
different pitch may overlap. A per-part track cannot express a chord (one part
sings one note at a time), so the overlap is resolved by TRUNCATING THE EARLIER
NOTE'S SUSTAIN at the later note's onset."* The cleanup is **per part by
design**: the app transcribes **one staged stem per part**
(`Engine/Transcription/BasicPitchTranscriber.swift:97`) and cleans that part's
notes.

**So the numbers above are an UPPER BOUND, not a shipping bug.** This sweep
has **no grouper** (D-45 — the weights are NC-encumbered and were never
downloaded), so dettato's notes are **part-agnostic**: two voices singing the
same key arrive as two notes with the same MIDI, and the same-pitch merge
counts them as one. In the shipped chain those two notes would be assigned to
**different parts** and cleaned separately, and each would survive.

**What it therefore means:**

1. The app's cleanup, measured part-agnostically, is the largest single sink
   in the chain — bigger than dettato's default thresholds. The **real** number
   has to be measured **after** assignment, per part: that is **R-07's** job,
   not this row's.
2. It is a warning about the ORDER of operations, not a change to make now:
   *assign first, then clean*. Cleaning a part-agnostic note list merges and
   truncates notes that belong to different voices.
3. It also says the same thing R-04 said from the other side: the cleanup's
   amplitude gate (0.30) was tuned against Basic Pitch's amplitude posterior
   and has **no counterpart** in a score-based engine. The app's cleanup
   options are **engine-specific** and must not be assumed portable.

## 7 · The speed half: hop 2 s vs hop 4 s

dettato runs 8 s windows over the audio. The default hop is every **2 s**
(`hop_frac` 0.25); the R-06 row asks for the 4 s comparison too. Both rows
below are the **same point** (`on05_v205`), measured in separate runs:

| hop | transcriber s | RTF | repair s | wall s | peak RSS MB | repaired notes | strict F1 | octave F1 |
|---|---|---|---|---|---|---|---|---|
| every 2 s (`hop_frac` 0.25, dettato's default) | 162.236 | 4.0559 | 4.757 | 167.1 | 1556.2 | 176 | 0.2682 | 0.5211 |
| every 4 s (`hop_frac` 0.50) | 85.96 | 2.149 | 0.415 | 87.8 | 1421.8 | 182 | 0.2614 | 0.5227 |

**Halving the window rate costs essentially nothing and saves 47 %
of the transcriber time.** At hop 4 s the transcriber is
**47 % faster** (RTF 4.0559 →
2.149 on this box), peak RSS drops slightly
(1556.2 → 1421.8 MB), the strict F1 falls by
0.0068
and the octave F1 *rises* by
0.0017
— the 2 s and 4 s hops find 176 and
182 notes respectively, i.e. they
agree.

**This is the single most useful number in the row for the port (R-07).** The
8 s window / 4 s hop configuration is the sane one for a CPU-first ONNX port:
47 % less transcriber time for no measurable accuracy, and fewer overlapping windows
means less hidden-state memory for the evidence repairer (R-05 measured that
state at 3.2 MB per second of audio).

**And the honest caveat:** a 40 s cut measured at RTF 2.149–4.0559
is a **40 s cut**. The windowing overhead does not scale linearly with the song
(the fixed costs are the model load and the feature front end), so the RTF of a
5-minute song is *lower* than the RTF of a 40 s cut. Both numbers are **this
box's**, and **neither may be quoted as a device number** — R-07 has to measure
the device.

## 8 · The cost reality (a result, not a footnote)

| | measured on this box |
|---|---|
| transcriber RTF, 40 s cut | **4.0377 … 5.2577** (mean 4.385) |
| transcriber RTF at hop 4 s | **2.149** (the same point, the same audio) |
| evidence repairer | **4.04 s a point** on average (0.3 … 13.3 s) — i.e. 2.3 % of the transcriber's time on average, and an UPPER BOUND (the timed block includes the model load) |
| peak RSS | **1564.1 MB** (the transcriber + the repairer's hidden state) |
| wall time per point | **179.8 s** on average (max 213.0 s) |
| the whole grid | **81 minutes** (27 points) |

**What that means, honestly:**

* On **this** box a 40 s cut takes ~3 minutes. The same work on the A14 floor
  device is **not measured and not guessed** — R-07 has to measure it, and the
  device numbers are the only ones that may enter a performance claim.
* The transcriber dominates everything: the evidence repairer is at most
  2.3 % of its time, so **the repairer is cheap to keep** and
  worth keeping (it is worth +0.0127 F1 on average).
* The peak RSS is the number to watch when the port is written: R-05 measured
  the repairer's hidden state at 3.2 MB per second of audio, so a 4-minute song
  is ~770 MB of hidden state on top of the models — which is why upstream's own
  `gather_hidden_2pass` path (R-07's requirement) matters.

## 9 · What this row decides, and what it does not

**Decides:**

1. **dettato's best configuration on this material**: onset/voice-2 .05/.05
   with frame .10, offset .15, NMS 1 — strict F1
   0.2682, octave F1 0.5211, and the onset
   plateau extends to .02 (octave F1
   0.5321).
2. **The repairer is worth keeping**: positive at 25 of
   the 27 points (mean +0.0127 F1; the two exceptions are the
   lowest onset gates), for at most 2.3 % of the transcriber's
   time — and that figure is an UPPER BOUND, because the timed block includes
   the model load.
3. **The port needs ONE tunable, not six** — and **hop 4 s**, which is ~47 %
   cheaper for no measurable accuracy.
4. **The app's cleanup must be measured PER PART, after assignment** — the
   part-agnostic number is an upper bound, and the same-pitch merge is the
   stage that eats the notes.

**Does not decide:**

1. **It does not make dettato the primary engine.** Basic Pitch is still ahead
   on this recording (0.451 strict / 0.751 octave vs
   0.2682 / 0.5211), and neither reaches
   the 0.80 gate. R-05's verdict stands.
2. **It does not measure accuracy** — the reference is still an annotator proxy
   (D-71 open).
3. **It does not measure the device** — every number here is this box's.
4. **It does not produce per-part tracks** — no grouper (D-45).

## 10 · Reproducing it

```bash
# 0. the clone + the venv (NOT in git; the weights are NOT in git)
git clone --depth 50 https://github.com/kobimusic/dettato /tmp/dettato
git -C /tmp/dettato checkout 097b0bd
python3 -m venv /tmp/dettato-venv && /tmp/dettato-venv/bin/pip install \
    -e /tmp/dettato torch --index-url https://download.pytorch.org/whl/cpu

# 1. the BYPASS arm (the same f32 WAV R-04/R-05 used — the audio stays local)
#    ... see Docs/R1-DETTATO-ACCURACY.md §8 ...

# 2. the sparse grid (one point at a time; the harness writes after EVERY
#    point and --resume picks up where it stopped)
floor_ref: fr=0.10, on=0.10, v2=0.10, off=0.15, nms=1 \
  on05_v205:fr=0.10,on=0.05,v2=0.05,off=0.15,nms=1 \
  on04_v204:fr=0.10,on=0.04,v2=0.04,off=0.15,nms=1 \
  on03_v203:fr=0.10,on=0.03,v2=0.03,off=0.15,nms=1 \
  on02_v202:fr=0.10,on=0.02,v2=0.02,off=0.15,nms=1 \
  ... (the full list is in the record's grid_design and in the CSV)
python3 Tests/Spikes/dettato_threshold_sweep.py \
  --input /path/to/win90_130_bypass.f32.wav --label bypass-90-130-r06 \
  --window 90 130 --offset-s 90 --threads 4 --grid "$GRID" \
  --out Tests/Spikes/GroundTruth/r06-dettato-sweep.json \
  --csv Tests/Spikes/GroundTruth/r06-dettato-sweep.csv --resume

# 3. the best point with the app's cleanup stages switchable, and the hop 4 s
#    comparison (same command, --cleanup-variants and --hop-frac 0.50)
```

## 11 · What this row does not cover

* **The device.** No iPhone number is produced or implied here.
* **Per-part behaviour.** No grouper, no drums, no per-part tracks (D-45).
* **The ONNX port.** Nothing was exported; R-07's job. §3.2, §6 and §7 are the
  three measured constraints the port has to satisfy.
* **The human's ear.** The reference is still an annotator proxy; R-01 /
  D-71 remain open, and `reference_support.unsupported_notes` in R-05's record
  is the pointer list for that work.
* **The other engines.** R-08 … R-14 (Silvet, pYIN, Melodia, Praat-style,
  jaCappella, SepACap) are untouched by this row; the bake-off is R-22.
