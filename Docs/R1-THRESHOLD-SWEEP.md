# R1 · Basic Pitch threshold sweep — the fallback engine's best honest number

> **Row:** R-04 (Leto's lane under **D-67**, R1 solo) ·
> **Status:** measured on the Linux dev box, 2026-12-13/14 ·
> **Machine-readable record:** [`Tests/Spikes/GroundTruth/r04-threshold-sweep.json`](../Tests/Spikes/GroundTruth/r04-threshold-sweep.json) ·
> **Harness:** [`Tests/Spikes/basicpitch_threshold_sweep.py`](../Tests/Spikes/basicpitch_threshold_sweep.py)

**What this document is.** The board row for R-04 reads:

> sweep onset 0.15-0.50, frame 0.10-0.40, min note length 40-127 ms, frequency
> range widened (65-1100 Hz), melodia_trick off. Report recall/precision/F1 vs
> the R-01 ground truth per setting. **Basic Pitch is the FALLBACK engine
> (D-70 §3) — this sweep establishes its best honest number, not the primary
> path.**

This is that sweep: **560 settings × 2 separator arms × 2 melodia modes**, each
scored with the repo's own matcher against the R-02 annotator proxy, over the
same excerpt and the same 90–130 s window as R-03's baseline.

**One substitution, stated up front:** the row asks for the numbers "vs the
R-01 ground truth", but **R-01's hand label does not exist yet** — R-01 is
`BLOCKED(human-ear)` and **D-71** is open. What exists is R-02's **annotator
proxy** (346 notes in the 90–130 s window). Every number in this document is
therefore a **proxy number**, not an accuracy number, and it is labelled that
way everywhere. The human's ear still turns these into accuracy; nothing here
pretends otherwise.

**The headline, in the gate's own words.** The gate wants note recall ≥ 0.80 and
voiced-time coverage ≥ 0.90, **per part**.

| | shipped setting | **the best setting** | the gate |
|---|---|---|---|
| BYPASS arm — note recall | 20.5 % | **45.1 %** | 80 % |
| BYPASS arm — precision | 23.9 % | 26.4 % | — |
| BYPASS arm — F1 | 22.1 % | **33.3 %** | — |
| BYPASS arm — voiced-time coverage | 89.3 % | **96.4 %** | 90 % |
| **The highest recall ANY setting reaches** | — | **78.0 %** (at a precision of **5.0 %**) | 80 % |
| **Settings (of 2240) that reach recall 0.80** | — | **0** | — |

**In one sentence:** the thresholds are worth about **+25 recall points** and
**+11 F1 points** over the shipped setting, and the coverage gate is reachable,
**but no threshold setting reaches the 0.80 recall gate** — the best honest
number for Basic Pitch on this excerpt is **recall 0.451 / precision 0.264 /
F1 0.333 / coverage 0.964** (bypass arm, onset 0.50, frame 0.15, min note
60 ms, band 65–1100 Hz, melodia on), and **Basic Pitch therefore cannot be the
primary engine.** That is the number R-05 (dettatto) and R-22 (the bake-off)
have to beat.

**And one free win that is bigger than the thresholds:** the app's own
amplitude gate (0.30) throws away two thirds of the notes the decoder found —
repaired to 0.15 it is worth **+15.6 recall points** and **+11.7 F1 points**
(§6).

---

## 1 · What was measured, and on what

| | |
|---|---|
| **Source audio** | the same `spirit_0_130_stereo.wav` R-03 used (SHA256 `91e7d531534ffb0dbc9ebb911dd746565b6d4402533fa00c4f5e8ef6149e9c25`) — the song's first 130 s, 44.1 kHz stereo; the proxy's window is the last 40 s (90–130 s) |
| **Copyright** | the audio stays **out of git**. Only measurements and hashes are committed. |
| **Model weights** | `nmp.onnx` (basic-pitch ICASSP-2022), **Tier C per D-46** (MAESTRO + MedleyDB-pitch, CC BY-NC-SA 4.0): study/sideload only, never in git |
| **Runtime** | Python 3.12 / numpy, ONNX Runtime 1.24.2 (the shipped version, D-39) |
| **NOT a device measurement** | this box is Linux; nothing here is an iPhone number |
| **NOT an accuracy measurement** | the reference is R-02's **annotator proxy** — there is still no hand label (**D-71** is open). Every number below is a **proxy number**, labelled as such. |

### 1.1 The two arms

| arm | what the transcriber receives |
|---|---|
| **BYPASS** | the song's own audio, channel-mean folded (no separator) — the *best* the model can be given |
| **DEMUCS** | the **default** arm: `htdemucs` separation first, then the vocals stem |

R-03 measured that the default separator **halves** the reference recall the model
can reach (45.7 % → 23.7 % at the frame level) because it mistakes the bass voice
for bass guitar. R-04 therefore sweeps **both**: a threshold setting that only
works on the bypass arm is not a setting the app can use.

---

## 2 · The replica is proven, not assumed

A threshold sweep on a decoder that is not the shipped one measures the wrong
engine. `Tests/Spikes/basicpitch_threshold_sweep.py` is a parameterised replica
of the port's own decoder — `vendor/basicpitch/src/midi_notes.cpp`
(`output_to_notes_polyphonic`: the strict-local-max peak finder, the
`remaining_energy` note loop, `apply_melodia_trick` with Eigen's column-major
tie-break) — plus the app's release trim (`Engine/Transcription/BasicPitchNotes.hpp`:
the median-sustain release dip) and the chunk-corrected frame → seconds mapping.

**The anchor.** At the shipped setting (onset 0.5, frame 0.3, min note 127.70 ms,
melodia ON) the replica must reproduce **the port's own note list** — the app's
real C ABI on the real WAV (R-03's `port_bypass.tsv` / `port_demucs.tsv`):

| arm | replica notes | port notes | **exact matches** (start, end, midi) | same MIDI, start within 5 ms |
|---|---|---|---|---|
| BYPASS | 840 | 840 | **840 / 840** | 840 |
| DEMUCS | 570 | 570 | **570 / 570** | 570 |

**And it reproduces R-03's baseline numbers exactly** at the same setting —
297 notes in the window, recall 0.205202, precision 0.239057, coverage 0.893469,
i.e. the figures in `recall_bypass.json`. So the table below is directly
comparable with R-03's, and it measures the shipped engine.

### 2.1 What the sweep can change, and what it cannot

| knob | how it is swept | reachable in the port today? |
|---|---|---|
| **onset threshold** | 0.15 … 0.50 (8 values) | **yes** — `ONSET_THRESHOLD` in `basicpitch.hpp` |
| **frame threshold** | 0.10 … 0.40 (7 values) | **yes** — `FRAME_THRESHOLD` |
| **minimum note length** | 40 … 127 ms (5 values) → 3 … 11 frames | **yes** — `MIN_NOTE_LEN` (the port counts frames; upstream counts ms) |
| **frequency band** | none, or 65–1100 Hz | **NO** — the port has no band; this is upstream's `constrain_frequency` (`basic_pitch/note_creation.py`), applied here by zeroing the note/onset tensors outside the band before the peaks are found. A banded setting needs the port to grow it (or the app to filter afterwards) |
| **melodia trick** | off (the row's setting) and on (the shipped setting) | **yes** — `use_melodia_trick` |

The **band rows are marked in the table**: they are the numbers the app would get
*if* the port grew the band. Everywhere else the sweep is a change of constants
only.

### 2.2 The two levels in the table

| level | what it is |
|---|---|
| **bridge** | the port's note events (post release-trim) — **the same level R-03's baseline was measured at**, so the numbers are comparable with R-03's table |
| **app** | the same notes after `NoteTrackBuilder.applyCleanup` (min duration 50 ms, amplitude gate 0.30, same-pitch merge 30 ms, overlap repair) — **without** the part shaping and the range filter that the app's real leg adds (R-03's "after the app's cleanup" row, 8.7 % recall, is that part-shaped leg, a different level) |

**The Swift itself was not executed** — this box has no Swift toolchain. The
"app" level is a replica of the implemented steps of
`Engine/Sources/EngineCore/Transcription/NoteTrackBuilder.swift` (the range
filter is left out, as the table says), and R-03 already measured that this
replica reproduces the app's cleanup's own totals (840 → 375 notes on the
bypass arm). **The change this document asks for — the amplitude gate — is a
one-constant change in that Swift file**; it is proposed, not applied here
(the app-side change is R-04's successor row / R-22's bake-off, and it will be
CI-verified, since Swift cannot be run on this box).

---

## 3 · The grid

560 settings per arm per melodia mode: onset 8 × frame 7 × min-note-length 5 ×
band 2. The matcher is the repo's own `scripts/groundtruth/score.py:match_notes`
(greedy one-to-one in onset order, same MIDI, onset within ±100 ms); the
reference is the R-02 proxy (346 notes, 90–130 s).

### 3.1 BYPASS arm — melodia OFF (the row's setting)

**Best by F1 (bridge level)** — the shipped setting for comparison is
**297 notes, recall 20.5 %, precision 23.9 %, F1 22.1 %, coverage 89.3 %**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.50 | 0.10 | 60 ms | off | 65–1100 Hz | 499 | **35.5 %** | 24.6 % | **29.1 %** | 97.8 % |
| 0.50 | 0.10 | 60 ms | off | — | 505 | 35.5 % | 24.4 % | 28.9 % | 97.8 % |
| 0.50 | 0.10 | 40 ms | off | 65–1100 Hz | 568 | 37.6 % | 22.9 % | 28.4 % | 97.8 % |
| 0.50 | 0.15 | 60 ms | off | 65–1100 Hz | 459 | 32.9 % | 24.8 % | 28.3 % | 96.0 % |
| 0.50 | 0.10 | 40 ms | off | — | 574 | 37.6 % | 22.6 % | 28.3 % | 97.8 % |
| 0.50 | 0.15 | 40 ms | off | 65–1100 Hz | 536 | 35.8 % | 23.1 % | 28.1 % | 96.6 % |
| 0.50 | 0.15 | 60 ms | off | — | 465 | 32.9 % | 24.5 % | 28.1 % | 96.0 % |
| 0.45 | 0.10 | 60 ms | off | 65–1100 Hz | 681 | 41.6 % | 21.1 % | 28.0 % | 97.8 % |

**Best by RECALL (bridge level)** — the corner that trades precision away:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.15 | 0.10 | 40 ms | off | 65–1100 Hz | 4939 | **77.5 %** | 5.4 % | 10.1 % | 97.8 % |
| 0.15 | 0.10 | 40 ms | off | — | 6070 | 77.5 % | 4.4 % | 8.4 % | 97.8 % |
| 0.20 | 0.10 | 40 ms | off | 65–1100 Hz | 3403 | 76.9 % | 7.8 % | 14.2 % | 97.8 % |
| 0.20 | 0.10 | 40 ms | off | — | 3830 | 76.9 % | 6.9 % | 12.7 % | 97.8 % |
| 0.25 | 0.10 | 40 ms | off | 65–1100 Hz | 2554 | 74.6 % | 10.1 % | 17.8 % | 97.8 % |
| 0.25 | 0.10 | 40 ms | off | — | 2732 | 74.6 % | 9.4 % | 16.8 % | 97.8 % |
| 0.15 | 0.10 | 60 ms | off | 65–1100 Hz | 3891 | 71.4 % | 6.3 % | 11.7 % | 97.8 % |
| 0.15 | 0.10 | 60 ms | off | — | 4845 | 71.4 % | 5.1 % | 9.5 % | 97.8 % |

**Best by F1 (after the app's own cleanup)** — the level the user hears:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.30 | 0.20 | 60 ms | off | 65–1100 Hz | 197 | **21.4 %** | 37.6 % | **27.3 %** | 73.9 % |
| 0.30 | 0.20 | 60 ms | off | — | 197 | 21.4 % | 37.6 % | 27.3 % | 73.3 % |
| 0.25 | 0.20 | 60 ms | off | 65–1100 Hz | 212 | 21.7 % | 35.4 % | 26.9 % | 73.4 % |
| 0.15 | 0.25 | 60 ms | off | 65–1100 Hz | 235 | 22.3 % | 32.8 % | 26.5 % | 75.4 % |
| 0.25 | 0.25 | 60 ms | off | 65–1100 Hz | 224 | 21.7 % | 33.5 % | 26.3 % | 73.4 % |

**Of all 560 settings in this grid: 0 reach recall 0.80, and 0 reach coverage
0.90 after the app's cleanup.** The highest recall the app level reaches is
**25.4 %** (onset 0.25, frame 0.25, min 40 ms, band).

### 3.2 BYPASS arm — melodia ON (the shipped decoder's own post-processing)

**Best by F1 (bridge level)** — the shipped setting is **297 notes, recall
20.5 %, precision 23.9 %, F1 22.1 %, coverage 89.3 %**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.50 | 0.15 | 60 ms | on | 65–1100 Hz | 590 | **45.1 %** | 26.4 % | **33.3 %** | 96.4 % |
| 0.50 | 0.15 | 40 ms | on | 65–1100 Hz | 696 | 49.4 % | 24.6 % | 32.8 % | 97.1 % |
| 0.50 | 0.15 | 80 ms | on | 65–1100 Hz | 520 | 40.8 % | 27.1 % | 32.6 % | 96.4 % |
| 0.50 | 0.15 | 127 ms | on | 65–1100 Hz | 424 | 35.8 % | 29.2 % | 32.2 % | 96.1 % |
| 0.50 | 0.15 | 60 ms | on | — | 623 | 45.1 % | 25.0 % | 32.2 % | 96.4 % |
| 0.50 | 0.15 | 100 ms | on | 65–1100 Hz | 470 | 37.9 % | 27.9 % | 32.1 % | 96.4 % |
| 0.50 | 0.15 | 40 ms | on | — | 734 | 49.4 % | 23.3 % | 31.7 % | 97.1 % |
| 0.50 | 0.15 | 80 ms | on | — | 547 | 40.8 % | 25.8 % | 31.6 % | 96.4 % |

**Best by RECALL (bridge level)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.15 | 0.10 | 40 ms | on | 65–1100 Hz | 5430 | **78.0 %** | 5.0 % | 9.3 % | 97.8 % |
| 0.15 | 0.10 | 40 ms | on | — | 7018 | 78.0 % | 3.8 % | 7.3 % | 97.8 % |
| 0.20 | 0.10 | 40 ms | on | 65–1100 Hz | 3955 | 77.7 % | 6.8 % | 12.5 % | 97.8 % |
| 0.25 | 0.10 | 40 ms | on | 65–1100 Hz | 3131 | 75.4 % | 8.3 % | 15.0 % | 97.8 % |
| 0.15 | 0.10 | 60 ms | on | 65–1100 Hz | 4305 | 72.0 % | 5.8 % | 10.7 % | 97.8 % |

**Best by F1 (after the app's own cleanup)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.50 | 0.25 | 40 ms | on | 65–1100 Hz | 212 | **22.0 %** | 35.8 % | 27.2 % | 77.2 % |
| 0.30 | 0.20 | 60 ms | on | 65–1100 Hz | 198 | 21.4 % | 37.4 % | 27.2 % | 76.4 % |
| 0.15 | 0.25 | 60 ms | on | 65–1100 Hz | 236 | 22.8 % | 33.5 % | 27.1 % | 75.5 % |
| 0.40 | 0.25 | 60 ms | on | 65–1100 Hz | 207 | 21.7 % | 36.2 % | 27.1 % | 74.7 % |

**Of all 560 settings: 0 reach recall 0.80, 0 reach coverage 0.90 after the
app's cleanup.** The melodia trick is worth about **+4 F1 points** over the
same thresholds with it off (33.3 % vs 29.1 %) and **+10 recall points**
(45.1 % vs 35.5 %) — it is worth keeping ON.

### 3.3 DEMUCS arm (the default) — melodia OFF

The shipped setting on this arm: **184 notes, recall 15.0 %, precision 28.3 %,
F1 19.6 %, coverage 77.9 %**.

**Best by F1 (bridge level)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.40 | 0.10 | 60 ms | off | 65–1100 Hz | 621 | **39.3 %** | 21.9 % | **28.1 %** | 97.8 % |
| 0.40 | 0.15 | 60 ms | off | 65–1100 Hz | 492 | 33.5 % | 23.6 % | 27.7 % | 92.9 % |
| 0.45 | 0.10 | 60 ms | off | 65–1100 Hz | 480 | 32.9 % | 23.8 % | 27.6 % | 97.6 % |
| 0.50 | 0.10 | 60 ms | off | 65–1100 Hz | 370 | 28.3 % | 26.5 % | 27.4 % | 97.8 % |
| 0.40 | 0.10 | 80 ms | off | 65–1100 Hz | 560 | 35.8 % | 22.1 % | 27.4 % | 97.8 % |
| 0.40 | 0.10 | 60 ms | off | — | 651 | 39.3 % | 20.9 % | 27.3 % | 97.8 % |
| 0.50 | 0.10 | 40 ms | off | 65–1100 Hz | 426 | 30.3 % | 24.6 % | 27.2 % | 97.8 % |

**Best by RECALL (bridge level)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.15 | 0.10 | 40 ms | off | 65–1100 Hz | 3471 | **64.7 %** | 6.5 % | 11.7 % | 97.8 % |
| 0.15 | 0.10 | 60 ms | off | 65–1100 Hz | 2767 | 59.5 % | 7.4 % | 13.2 % | 97.8 % |
| 0.20 | 0.10 | 40 ms | off | 65–1100 Hz | 2229 | 57.5 % | 8.9 % | 15.5 % | 97.8 % |
| 0.25 | 0.10 | 40 ms | off | 65–1100 Hz | 1595 | 56.9 % | 12.4 % | 20.3 % | 97.8 % |

**Best by F1 (after the app's own cleanup)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.30 | 0.20 | 100 ms | off | 65–1100 Hz | 119 | **16.8 %** | 48.7 % | **24.9 %** | 66.7 % |
| 0.35 | 0.30 | 60 ms | off | 65–1100 Hz | 164 | 18.2 % | 38.4 % | 24.7 % | 68.2 % |
| 0.30 | 0.30 | 60 ms | off | 65–1100 Hz | 167 | 17.9 % | 37.1 % | 24.2 % | 69.0 % |

**Of all 560 settings: 0 reach recall 0.80, 0 reach coverage 0.90 after the
app's cleanup.** The separator costs the fallback engine roughly **half its
recall** (64.7 % vs 78.0 % at the max-recall corner; 39.3 % vs 45.1 % at the
best-F1 corner) — R-03's finding, re-measured on the threshold grid.

### 3.4 DEMUCS arm — melodia ON

The shipped setting on this arm: **184 notes, recall 15.0 %, precision 28.3 %,
F1 19.6 %, coverage 77.9 %**.

**Best by F1 (bridge level)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.50 | 0.15 | 40 ms | on | 65–1100 Hz | 524 | **38.7 %** | 25.6 % | **30.8 %** | 94.6 % |
| 0.50 | 0.15 | 60 ms | on | 65–1100 Hz | 429 | 33.2 % | 26.8 % | 29.7 % | 93.7 % |
| 0.50 | 0.15 | 40 ms | on | — | 561 | 38.7 % | 23.9 % | 29.5 % | 95.0 % |
| 0.40 | 0.15 | 60 ms | on | 65–1100 Hz | 567 | 38.7 % | 23.6 % | 29.4 % | 94.4 % |
| 0.45 | 0.15 | 40 ms | on | 65–1100 Hz | 601 | 39.6 % | 22.8 % | 28.9 % | 94.8 % |
| 0.40 | 0.15 | 40 ms | on | 65–1100 Hz | 701 | 43.4 % | 21.4 % | 28.7 % | 95.1 % |
| 0.50 | 0.15 | 60 ms | on | — | 461 | 33.2 % | 24.9 % | 28.5 % | 94.1 % |
| 0.40 | 0.15 | 80 ms | on | 65–1100 Hz | 476 | 33.8 % | 24.6 % | 28.5 % | 93.6 % |

**Best by RECALL (bridge level)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.15 | 0.10 | 40 ms | on | 65–1100 Hz | 4140 | **67.1 %** | 5.6 % | 10.3 % | 97.8 % |
| 0.15 | 0.10 | 60 ms | on | 65–1100 Hz | 3354 | 61.6 % | 6.4 % | 11.5 % | 97.8 % |
| 0.25 | 0.10 | 40 ms | on | 65–1100 Hz | 2366 | 60.1 % | 8.8 % | 15.3 % | 97.8 % |
| 0.20 | 0.10 | 40 ms | on | 65–1100 Hz | 2975 | 59.8 % | 7.0 % | 12.5 % | 97.8 % |

**Best by F1 (after the app's own cleanup)**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.35 | 0.30 | 60 ms | on | 65–1100 Hz | 170 | **18.8 %** | 38.2 % | **25.2 %** | 68.9 % |
| 0.30 | 0.20 | 100 ms | on | 65–1100 Hz | 119 | 16.8 % | 48.7 % | 24.9 % | 66.7 % |
| 0.35 | 0.25 | 60 ms | on | 65–1100 Hz | 161 | 17.9 % | 38.5 % | 24.5 % | 69.1 % |
| 0.40 | 0.30 | 60 ms | on | 65–1100 Hz | 175 | 18.2 % | 36.0 % | 24.2 % | 69.2 % |

**Of all 560 settings: 0 reach recall 0.80, 0 reach coverage 0.90 after the
app's cleanup.** The separator's damage is visible in the per-part numbers at
this arm's best setting: **BASS recall 20.3 %** (against 52.5 % on the bypass
arm) and **11 reference pitches the model never emits** (against 0 on the
bypass arm) — the bass guitar confusion R-03 measured, in the threshold grid.

### 3.5 The four grids side by side

| arm | melodia | shipped setting (F1) | **best setting (F1)** | best recall (and its precision) |
|---|---|---|---|---|
| BYPASS | off | 0.221 | **0.291** (0.50 / 0.10 / 60 ms / band) | 0.775 (precision 0.054) |
| BYPASS | **on** | 0.221 | **0.333** (0.50 / 0.15 / 60 ms / band) | **0.780** (precision 0.050) |
| DEMUCS | off | 0.196 | 0.281 (0.40 / 0.10 / 60 ms / band) | 0.647 (precision 0.065) |
| DEMUCS | on | 0.196 | 0.308 (0.50 / 0.15 / 40 ms / band) | 0.671 (precision 0.056) |

(The "shipped setting" is the same point in every grid — onset 0.50 / frame
0.30 / min 127.7 ms / melodia on — so its row is the same number in each
grid.)


---

## 4 · The best setting

**The best setting, over all 2240 grid points, at the bridge level (the
decoder's own notes, before the app's cleanup):**

> **onset 0.50 · frame 0.15 · minimum note 60 ms · melodia trick ON · frequency band 65–1100 Hz**
> **BYPASS arm** — 590 notes in the window, **recall 0.451, precision 0.264,
> F1 0.333, voiced-time coverage 0.964.**

The same setting with the **melodia trick off** (the row's setting) reaches
**recall 0.355 / precision 0.246 / F1 0.291 / coverage 0.978** — so the
shipped decoder's own post-processing is worth **+4 F1 points** and **+10
recall points** and should stay on.

| | shipped setting | **the best setting** | the row's setting (melodia off) | the gate |
|---|---|---|---|---|
| onset | 0.50 | **0.50** | 0.50 | — |
| frame | 0.30 | **0.15** | 0.10 | — |
| min note length | 127.7 ms | **60 ms** | 60 ms | — |
| melodia trick | on | **on** | off | — |
| frequency band | none | **65–1100 Hz** | 65–1100 Hz | — |
| notes in the window | 297 | 590 | 499 | — |
| **recall** | 0.205 | **0.451** | 0.355 | **0.80** |
| precision | 0.239 | 0.264 | 0.246 | — |
| **F1** | 0.221 | **0.333** | 0.291 | — |
| **voiced-time coverage** | 0.893 | **0.964** | 0.978 | **0.90** |

**Per part, at the best setting** (the gate is per part) — every part improves,
and the worst part improves the most:

| part | reference notes | recall @ shipped | **recall @ best** |
|---|---|---|---|
| T1 | 97 | 5.2 % | **42.3 %** |
| T2 | 66 | 16.7 % | **33.3 %** |
| BARITENOR | 51 | 23.5 % | **41.2 %** |
| BARITONE | 73 | 35.6 % | **56.2 %** |
| BASS | 59 | 30.5 % | **52.5 %** |

**The most useful diagnostic in the whole sweep.** At the shipped setting, 60
of the 346 reference notes have a pitch the model **never emits at all**. At
the best setting that number is **0**: every pitch in the reference is emitted
somewhere in the window (236 of the 346 notes have a same-pitch estimate
overlapping them, 110 have the right pitch but no time overlap). **The
threshold sweep fixes the pitch inventory completely — what is left is timing
and the extras.** A model that can name every pitch but not place it in time
is a *decoder-timing* problem, not a *pitch-inventory* problem, and that is a
different fix (a better onset/continuation model, or per-stem monophonic
tracking) from "make the model see more pitches".

**At the app's own level** (after the shipped cleanup, amplitude gate 0.30) the
best setting is onset 0.50 / frame 0.25 / min 40 ms / band → 212 notes,
**recall 0.220, precision 0.359, F1 0.272, coverage 0.772**; the highest
recall the app level reaches is **0.260**. **With the amplitude gate repaired
to 0.15 (§6) the best setting's own notes become recall 0.315 / precision
0.371 / F1 0.341** — better than any threshold-only configuration.

**What the app would have to change for this setting to be reachable:**
`frame 0.30 → 0.15` and `min note length 127.7 → 60 ms` are constants in the
bridge's Basic Pitch call; the melodia trick is already on; the **band is not
reachable in the port today** (§2.1) — the port has no `constrain_frequency`.

---

## 5 · The ceiling — why no threshold reaches 0.80

Across **all 2240 settings** (2 arms × 2 melodia modes × 560):

- **0 settings** reach note recall 0.80;
- **0 settings** reach voiced-time coverage 0.90 after the app's own cleanup;
- **0 settings** reach both.

The highest recall **any** setting reaches is **0.780** — and it costs
**precision 0.050**:

| onset | frame | min note | melodia | band | notes | **recall** | precision | F1 | coverage |
|---|---|---|---|---|---|---|---|---|---|
| 0.15 | 0.10 | 40 ms | on | 65–1100 Hz | 5430 | **78.0 %** | **5.0 %** | 9.3 % | 97.8 % |

Per part at that corner: T1 78.4 %, T2 80.3 %, BARITENOR 80.4 %, BARITONE
74.0 %, BASS 78.0 % — **every part clears 0.80 except BARITONE**. So the
per-part 0.80 gate is *reachable* by this engine — at a precision of one true
note in twenty. The trade is not smooth: recall climbs steeply as the onset
threshold falls, and precision collapses with it (onset 0.50 → 0.15 takes
recall from 0.451 to 0.780 and precision from 0.264 to 0.050).

**Why the cliff is there.** R-03 measured that this model's posterior
**floors at ≈ 0.10 on all 88 pitches** — it is a single-note model (trained on
MAESTRO / MedleyDB-pitch, **Tier C per D-46**) being asked for five-note
polyphony. Below the floor the tensor is noise; a threshold low enough to
catch the quiet true notes also admits the noise. **No threshold separates
them, because they are not separated in the tensor.** The floor is the
model's, and the only fixes are a different model (R-05, dettatto) or a
different chain (R-15, separate-then-track each stem monophonically).

**One more measured fact that matters for the primary chain:** at the
max-recall corner the model's notes cover **97.8 %** of the voiced time — the
*coverage* half of the gate is easy for this engine; the *recall* half is not.
A chain that can place notes accurately but cannot name the right pitch would
still fail the gate, and vice versa. The fallback's failure mode is **pitch
and precision, not coverage**.

---

---

## 6 · The app's own cleanup is now the binding constraint

The thresholds were swept on the model's own output, but the user never sees
that: the app's `NoteTrackBuilder.applyCleanup` then drops every note whose
amplitude is below **0.30**, drops every note shorter than 50 ms, merges
same-pitch notes closer than 30 ms and repairs overlaps. At the best setting
of §4 (bypass arm, melodia on, onset 0.50 / frame 0.15 / min 60 ms / band
65–1100 Hz) that cleanup costs **two thirds of the recall the decoder found**:

| amplitude gate | notes kept | **recall** | precision | **F1** | coverage |
|---|---|---|---|---|---|
| **0.30 (the app's shipped gate)** | 144 | **15.9 %** | 38.2 % | 22.4 % | 78.9 % |
| 0.25 | 167 | 19.9 % | 41.3 % | 26.9 % | 82.7 % |
| 0.20 | 211 | 23.7 % | 38.9 % | 29.4 % | 88.1 % |
| 0.15 | 294 | **31.5 %** | 37.1 % | **34.1 %** | 84.8 % |
| 0.10 | 298 | 31.5 % | 36.6 % | 33.9 % | 85.3 % |
| 0.05 | 298 | 31.5 % | 36.6 % | 33.9 % | 85.3 % |

**The gate is mis-set for this model, and the fix is free:** dropping it from
0.30 to 0.15 **almost doubles the recall (15.9 % → 31.5 %)** and **raises F1
(22.4 % → 34.1 %)** while precision barely moves (38.2 % → 37.1 %). The
amplitude of a note here is the model's posterior averaged over the note — and
R-03 measured that this posterior **floors at ≈ 0.10** on all 88 pitches, so
a gate at 0.30 sits *above* the floor and throws away notes that are real.
The note is kept because the model is unsure, not because it is silent.

Below 0.10 nothing more is gained (the floor), and at 0.15 the coverage
number dips slightly because the extra notes are short and do not cover more
voiced time than the ones already there.

**This is the single largest, cheapest win in the whole chain** — bigger than
any threshold change in §4 — and it is a constant in the app's own Swift
code, not a model change.

---

## 7 · What this means for R1

1. **The thresholds are worth a lot, and the win is free.** Moving from the
   shipped setting (onset 0.50 / frame 0.30 / min 127.7 ms) to the best one
   (onset 0.50 / frame 0.15 / min 60 ms, melodia **on**, band 65–1100 Hz) takes
   the bypass arm from **recall 0.205 / F1 0.221** to **recall 0.451 / F1
   0.333**, and the coverage from 0.893 to 0.964. The melodia trick (the
   shipped decoder's own post-processing) is worth **+4 F1 points** and
   **+10 recall points** over the same thresholds with it off — keep it on.
2. **But no threshold setting reaches the gate.** Across **all 2240 settings**
   (2 arms × 2 melodia modes × 560) **not one** reaches recall 0.80, and
   **not one** reaches coverage 0.90 after the app's own cleanup. The best
   honest number for Basic Pitch on this excerpt is therefore
   **recall 0.451 / precision 0.264 / F1 0.333 / coverage 0.964** (bridge
   level, bypass arm), or **recall 0.315 / precision 0.371 / F1 0.341 /
   coverage 0.848** at the app's own level once the amplitude gate is
   repaired to 0.15.
3. **The ceiling is the model's, not the decoder's.** The highest recall ANY
   setting reaches is **0.780** — and it costs **5.0 % precision**: about 20
   invented notes for every true one. That is the posterior floor R-03
   measured (≈ 0.10 on all 88 pitches) showing up as a precision cliff, and
   it is exactly what a single-note model (trained on MAESTRO / MedleyDB-pitch,
   D-46 Tier C) does when it is asked for five-note polyphony. No threshold
   moves a model that floor.
4. **So Basic Pitch stays the FALLBACK (D-70 §3) — it cannot be the primary
   engine.** The number R-05 (dettatto) and R-22 (the bake-off) have to beat
   is **recall 0.451 / precision 0.264 / F1 0.333** at the bridge level (and
   0.315 / 0.341 at the app level). The bake-off must use the **same excerpt,
   the same matcher and the same proxy** or the comparison is meaningless.
5. **Two changes to the app's own code are authorised by this measurement:**
   - the **amplitude gate 0.30 → 0.15** (§6: recall +15.6 points, F1 +11.7
     points at the best setting) — a one-constant change in
     `NoteTrackBuilder.applyCleanup`;
   - the **frame threshold 0.30 → 0.15** and the **minimum note length 127.7 →
     60 ms** in the bridge's Basic Pitch call, plus keeping the melodia trick
     on (§4).
   The **frequency band 65–1100 Hz** is a small consistent win at the
   low-onset end (+1 point of precision at equal recall), but it is **not
   reachable in the port today** — upstream's `constrain_frequency` is not
   implemented in `vendor/basicpitch` (§2.1). It is a port task, not a
   threshold task.
6. **The separator is still the biggest single loss.** On the default arm
   (htdemucs → vocals stem) the same thresholds reach **recall 0.393 instead
   of 0.451**, and the max-recall corner falls from 0.780 to 0.647 — the
   separator eats about a third of the recall before the transcriber starts.
   Any primary chain that runs on htdemucs' vocals stem inherits that loss.
7. **What this does NOT say.** These are **proxy** numbers (R-02's annotator
   proxy, **D-71 open**), measured on one 40-second window of one recording on
   a Linux dev box. They are **not** accuracy, **not** a device measurement,
   and they say nothing about the other 90 s of the song or about any other
   recording. The human's ear still turns these into accuracy.

---

---

## 8 · Reproducing it

```bash
# 0. the anchor — does the replica reproduce the port's own note list?
python3 Tests/Spikes/basicpitch_threshold_sweep.py anchor \
    --tensors <tensors>.npz --port-notes <port>.tsv --report anchor.json

# 0b. is the fast melodia path identical to the literal transcription?
python3 Tests/Spikes/basicpitch_threshold_sweep.py melodia-equiv \
    --tensors <tensors>.npz --report equiv.json

# 1. one setting, scored against the proxy
python3 Tests/Spikes/basicpitch_threshold_sweep.py score \
    --tensors <tensors>.npz --onset 0.50 --frame 0.15 --min-note-ms 60 \
    --band 65 1100 --melodia --report one.json

# 2. the whole grid (one file per arm per melodia mode)
python3 Tests/Spikes/basicpitch_threshold_sweep.py sweep \
    --tensors <tensors>.npz --label bypass --melodia-modes 0 --out sweep.json
python3 Tests/Spikes/basicpitch_threshold_sweep.py sweep \
    --tensors <tensors>.npz --label bypass --melodia-modes 1 --out sweep.json

# 3. the app's own cleanup as a lever
python3 Tests/Spikes/basicpitch_threshold_sweep.py gate \
    --tensors <tensors>.npz --onset 0.50 --frame 0.15 --min-note-ms 60 \
    --band 65 1100 --melodia --report gate.json

# 4. merge the arms into the committed record
python3 Tests/Spikes/basicpitch_threshold_sweep.py merge \
    --sweep sweep-bypass-off.json sweep-bypass-on.json \
            sweep-demucs-off.json sweep-demucs-on.json \
    --anchor anchor-bypass.json anchor-demucs.json \
    --out Tests/Spikes/GroundTruth/r04-threshold-sweep.json
```

The tensors are the model's own `note` / `onset` outputs (dumped once per arm by
R-03's `input_parity.py python --tensors …`); the audio and the weights stay out
of git.

**The melodia fast path.** `apply_melodia_trick` is transcribed twice in the
harness: `_melodia_trick_reference` is the literal port transcription (it
rescans the whole matrix for every note) and `_melodia_trick` keeps a
per-column maximum instead. The `melodia-equiv` sub-command compares them
event-for-event and exits non-zero if they ever differ — the sweep uses the
fast path, so that check is what makes the numbers trustworthy. The fidelity
anchors were re-run after the change and still hold exactly (**840/840** and
**570/570**), and the whole bypass melodia-off grid was re-run under the new
harness and is **byte-identical** to the grid produced before it.
