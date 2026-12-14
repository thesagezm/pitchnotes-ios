# R1 · dettato accuracy proof — the candidate primary engine, measured

> **Row:** R-05 (Leto's lane under **D-67**, R1 solo) ·
> **Status:** measured on the Linux dev box, 2026-12-14 ·
> **Machine-readable record:** [`Tests/Spikes/GroundTruth/r05-dettato-accuracy.json`](../Tests/Spikes/GroundTruth/r05-dettato-accuracy.json) ·
> **Harness:** [`Tests/Spikes/dettato_accuracy.py`](../Tests/Spikes/dettato_accuracy.py) ·
> **Comparison script:** [`Tests/Spikes/dettato_compare.py`](../Tests/Spikes/dettato_compare.py)

**What this document is.** The board row for R-05 reads:

> run dettatto on the SAME excerpt and compare recall/precision/F1 against
> Basic Pitch at ITS BEST setting. **This is the row that justifies dettatto as
> primary — or overturns it.**

This is that measurement: **dettato** (`github.com/kobimusic/dettato`) run on the
**same real excerpt**, scored with the **same matcher** against the **same
reference proxy**, next to **Basic Pitch at its best setting** from R-04.

**One spelling correction first.** The R-05 row (and the R-05 claim LOG line)
say *"dettatto"*. The upstream is **`dettato`** — one `t` between the two `a`s,
`kobimusic/dettato` on GitHub and Hugging Face. The misspelling appears in the
R-05 claim LOG line above; it is corrected here and in this row's handoff note.
(The LOG is append-only, so the earlier line stays as written.)

**The caveats, stated up front so nobody reads a number as more than it is:**

| | |
|---|---|
| **NOT an accuracy measurement** | the reference is R-02's **annotator proxy** (346 notes in the 90–130 s window), **not a hand label** — R-01 is still `BLOCKED(human-ear)` and **D-71** is open. Every number here is a **proxy number**, labelled as such. |
| **NOT a device measurement** | this box is Linux on an x86 CPU; nothing here is an iPhone number and nothing here may be quoted as one. |
| **NOT the shipping engine** | dettato is **PyTorch**. The app is CPU-first via **ONNX Runtime** (D-39, no second runtime without a written approval). Nothing has been exported to ONNX; see §7. |
| **NO grouper, NO drums** | those two models are **NC-encumbered** (D-45 / RESEARCH A.1) and were **never downloaded**. Only the transcriber and the evidence repairer were. |
| **NO weights, NO audio in git** | the weights come from the Hugging Face Hub into the local HF cache (SHA-256 verified, §1.2); the copyrighted audio stays on this box. |

---

## 1 · What was measured, and on what

### 1.1 The inputs — the same two arms R-04 used

| arm | what the transcriber receives |
|---|---|
| **BYPASS** | the song's own audio, channel-mean folded, 22.05 kHz mono float — **exactly what Basic Pitch received** in R-04 |
| **DEMUCS** | the **default** arm: `htdemucs` separation first, then the vocals stem, in the same 22.05 kHz mono float form |

Both are the same files R-03/R-04 used, so the two engines are compared on
**identical input samples** — not on "similar" input.

### 1.2 The models — provenance, hashes, sizes

| model | HF repo | params | bytes | SHA-256 |
|---|---|---|---|---|
| transcriber | `kobimusic/dettato` | 15,285,216 | 61,227,952 | `696d22c5341c6e3df1bdb5670cb7945b65aa36f06811dfa5dfe73dc06cd53be5` |
| evidence repairer | `kobimusic/dettato-evidence` | 4,930,929 | 19,731,388 | `25f06767a6ad72a9d409701b11ae500bd54622b3d7ddde8dd51152a148a3833a` |

Upstream: `github.com/kobimusic/dettato`, clone at `097b0bd`, **Apache-2.0 for
both the code and the weights**.

**Provenance tier: B (D-45).** The training audio is in-house and unreleased and
the ~20 upstream soundfonts it was rendered with are **not named** upstream, so
the training-data provenance is **not verifiable**. Under D-45 / D-30 that means:
*ship only with recorded risk and **human sign-off before any commercial / App
Store distribution**; **never** describe it as "clean".* For the human's
**personal-research** use (D-68 `PERSONAL_RESEARCH_STACK`) this is not a blocker.

**Deliberately not downloaded:** `kobimusic/dettato-grouper` and
`kobimusic/dettato-drums` — **NC-encumbered**, never to be fetched or shipped
(D-45). The harness imports only `dettato.grouper.retune` (a pure DSP helper for
tuning estimation, no weights) and never `Grouper` itself.

### 1.3 The environment

| | |
|---|---|
| **Box** | Linux dev box, x86-64 CPU only (no CUDA/MPS), 8 cores, **4 threads** for torch (`OMP_NUM_THREADS=4`, `MKL_NUM_THREADS=4`) |
| **Stack** | Python 3.12, `torch 2.15.0+cpu`, `dettato 2.0.1` (editable install of the clone), numpy |
| **Front end** | dettato's own: 16 kHz mono (soxr HQ resample from 22.05 kHz), harmonic log-frequency spectrogram, 3 bins/semitone from A0, 9 channels (harmonics 0.5–7 plus a short-window channel), 20 ms frames |
| **Windows** | 8 s windows every 2 s (hop fraction 0.25), Hann-weighted average per frame |
| **Tuning** | estimated first (harmonic salience, `MIN_CENTS 10`, `MIN_STRENGTH 0.12`); the audio is resampled only when it sits clearly off A440; times are mapped back by `t_source = t_retuned × r` |
| **Thresholds** | onset 0.25 (voice 2: 0.30), offset 0.30, frame 0.40, `on_nms` 3 — **dettato's own defaults, unchanged** |
| **Repairer** | note-level transformer, `keep_th` 0.4, `insert_th` 0.6, 8 s note windows |

**This box is slow.** dettato is CPU-only here and the transcriber is heavy;
§5 reports the measured RTF and peak RSS honestly, and they are **not** iPhone
numbers.

---

## 2 · What dettato actually does (from its source, not from its README)

Read from `097b0bd` (`src/dettato/transcriber/{core,model,decode}.py`,
`src/dettato/evidence/{repair,features,model}.py`):

1. **Transcriber** — a **pitch-equivariant lane network** over a harmonic
   log-frequency spectrogram of 16 kHz mono audio. 88 keys × **2 voices per
   key**; six probability maps (onset / frame / offset, twice); the network sees
   8 s windows every 2 s and the outputs are Hann-averaged per 20 ms frame.
   `Transcriber.notes(maps)` peak-picks the maps into notes (onset, offset,
   pitch, **conf** = the onset probability at the onset frame, slot 1/2).
2. **Evidence repairer** — a note-level transformer that reads the transcriber's
   own hidden states and the audio evidence around each note, and **drops**
   notes it judges wrong (`keep_th` 0.4), **moves** their onsets/ends, and
   **inserts** missing ones (`insert_th` 0.6). Its notes carry a **score**
   instead of a `conf`.
3. **Grouper** (assigns notes to instrument tracks) and **drums** — **not
   used, not downloaded** (NC weights, D-45).

**Why this is interesting for us:** Basic Pitch is a **single-note** model asked
to do five-note polyphony, and R-03/R-04 showed exactly what that costs (the
posterior floors at ≈0.10 on all 88 pitches; no threshold separates signal from
floor; **0 of 2240 settings** reach the 0.80 recall gate). dettato is built for
**polyphonic** transcription with **two voices per key** and a second stage that
*repairs* the first stage's output — structurally the opposite of Basic Pitch.

**Why this is awkward for us:** dettato is **PyTorch**, the app is
**ONNX Runtime**, and the grouper — which is what would give us per-part tracks
— **cannot ship**. §7.

---

## 3 · How the comparison is like-for-like

| | Basic Pitch (R-04) | dettato (R-05) |
|---|---|---|
| **audio** | the same two f32 WAVs | the same two f32 WAVs |
| **window** | 90–130 s | 90–130 s |
| **reference** | R-02's annotator proxy (346 notes) | the same proxy, loaded by the same function |
| **matcher** | `scripts/groundtruth/score.py:match_notes` — same MIDI, onset within ±100 ms, greedy one-to-one in onset order | the same (the R-05 harness **imports R-04's harness** and calls its `score_notes`) |
| **metrics** | R-04's `score_notes`: recall / precision / F1 + the estimate's voiced-time coverage + per-part recall + the pitch-presence diagnostic | the same function, so the same definitions |
| **cleanup level** | the app's own `NoteTrackBuilder.applyCleanup` replica (min duration 50 ms, amplitude gate 0.30, same-pitch merge 30 ms, overlap repair) | the same replica, **with one difference stated below** |

**The one difference, and it is not small.** The app's amplitude gate (0.30)
drops a note whose **per-frame posterior amplitude** is below 0.30. dettato has
no per-frame posterior amplitude — its per-note number is an **onset
probability** (`conf`) or the **repairer's score**, which are **not the same
quantity**. So the R-05 levels are:

* `transcriber` — dettato's stage-1 notes (the analogue of R-04's *bridge*
  level: the engine's own output, before any app cleanup);
* `transcriber_app_cleanup` — after the app's cleanup **without** the amplitude
  gate (it has no counterpart);
* `repaired` — after the evidence repairer;
* `repaired_app_cleanup` — the repairer's notes after the app's cleanup without
  the amplitude gate;
* `repaired_app_cleanup_gate_on_conf` — the repairer's notes with the shipped
  0.30 gate applied to dettato's own score. **This level is reported as a
  WARNING, not as the headline**, because the two quantities are not
  comparable; a reader who wants the pessimistic reading can have it.

---

## 4 · The number to beat

From R-04's record (`Tests/Spikes/GroundTruth/r04-threshold-sweep.json`), on the
same excerpt, matcher and proxy:

| Basic Pitch | recall | precision | F1 | coverage |
|---|---|---|---|---|
| **shipped setting** (onset 0.50 / frame 0.30 / min 127.7 ms) | 0.205 | 0.239 | 0.221 | 0.893 |
| **best setting** (onset 0.50 / frame 0.15 / min 60 ms / melodia on / band 65–1100 Hz) | **0.451** | **0.264** | **0.333** | **0.964** |
| best setting at the app level, amplitude gate repaired to 0.15 | 0.315 | 0.371 | 0.341 | 0.848 |

**The bar is 0.451 / 0.264 / 0.333 (bridge level) and 0.315 / 0.371 / 0.341
(app level).** R-04 measured **0 of 2240 settings** at recall 0.80.

---

## 5 · The measurements

Everything below was measured on **this** box, on the **same** two arms, with the
**same** matcher and the **same** reference proxy as R-04. The numbers are
**proxy numbers** and **not device numbers** (§ caveats).

### 5.1 The two arms, at dettato's own default thresholds

| arm | level | notes in window | recall | precision | F1 | coverage |
|---|---|---|---|---|---|---|
| **BYPASS** | transcriber | 117 | 0.156 | 0.462 | 0.233 | 0.943 |
| | transcriber + app cleanup | 84 | 0.136 | 0.560 | 0.219 | 0.825 |
| | **repaired** | 119 | **0.156** | **0.454** | **0.232** | 0.955 |
| | repaired + app cleanup | 77 | 0.133 | 0.597 | 0.218 | 0.796 |
| | repaired + app cleanup, 0.30 gate on `conf` | 77 | 0.133 | 0.597 | 0.218 | 0.796 |
| **DEMUCS** | transcriber | 115 | 0.142 | 0.426 | 0.213 | 0.932 |
| | transcriber + app cleanup | 86 | 0.127 | 0.512 | 0.204 | 0.841 |
| | **repaired** | 118 | 0.142 | 0.415 | 0.211 | 0.937 |
| | repaired + app cleanup | 88 | 0.130 | 0.511 | 0.207 | 0.857 |

**Against the number to beat (Basic Pitch best: 0.451 / 0.264 / 0.333), dettato
at its defaults is at 0.156 / 0.454 / 0.232 — a third of Basic Pitch's recall
at nearly twice its precision.**

Three things in that table are worth reading carefully:

1. **The app's amplitude gate has no counterpart in dettato.** The last row
   applies the shipped 0.30 gate to dettato's own score and drops **nothing** —
   measured: the repairer's 360 scores run from **0.409 to 0.999** (median
   0.870), so **0 of 360** fall below 0.30 (and 0 below the repairer's own
   `keep_th` of 0.40). They are simply on a different scale from a per-frame
   posterior amplitude. This is why the cleanup rows are reported *without* the
   gate; the gate row exists only to show that it is not applicable, not as a
   setting anyone should copy.
2. **The repairer is cheap and roughly neutral** on the strict matcher (F1
   0.233 → 0.232 — a wash), but it is **not a no-op**: it *inserts* 21 notes and
   *drops* 16 (see §5.6), and it moves onsets and ends. Its cost is 4.1 s
   against the transcriber's 953.5 s: **0.4 % of the runtime**.
3. **The separator hurts dettato too** (bypass F1 0.232 → demucs 0.211), the
   same direction R-04 measured for Basic Pitch (best-setting F1 0.333 → 0.308,
   recall 0.451 → 0.387). On this recording the separator is a **net loss for
   note recall in both engines**; that is a fact about the separator arm, not
   about the transcriber.

**Per-part recall (strict, BYPASS, repaired level):**

| | T1 | T2 | BARITENOR | BARITONE | BASS |
|---|---|---|---|---|---|
| Basic Pitch **best** | 0.423 | 0.333 | 0.412 | 0.562 | 0.525 |
| dettato **repaired** | **0.010** | 0.182 | 0.255 | 0.247 | 0.186 |
| Basic Pitch **shipped** | 0.052 | 0.167 | 0.235 | 0.356 | 0.305 |

dettato essentially **never reports the tenor-1 line at the proxy's pitch**:
T1 recall 0.010 (1 note in 97). §5.5 shows why that is *not* simply "dettato
is right and the proxy is wrong", and §5.2 shows the octave-equivalent view.

### 5.2 The same comparison under **octave equivalence** — and it does not flip

The repo's matcher already supports `tol_midi = 12`. Under octave equivalence a
note counts as a hit if its pitch is the same pitch class, one or two octaves
away. This is the *most forgiving* reading of the proxy, and it is the right one
to test the hypothesis "the proxy's upper register is really an octave lower".

| | notes | strict R | strict P | strict F1 | octave R | octave P | octave F1 |
|---|---|---|---|---|---|---|---|
| Basic Pitch **shipped** | 297 | 0.205 | 0.239 | 0.221 | 0.434 | 0.505 | 0.467 |
| Basic Pitch **best** | 590 | **0.451** | 0.264 | **0.333** | **0.751** | 0.441 | **0.556** |
| dettato **repaired** | 119 | 0.156 | 0.454 | 0.232 | 0.289 | **0.840** | 0.430 |

Per-part, under octave equivalence (hits / proxy notes):

| | T1 | T2 | BARITENOR | BARITONE | BASS |
|---|---|---|---|---|---|
| Basic Pitch **best** | 74/97 = **0.763** | 44/66 = **0.667** | 40/51 = **0.784** | 61/73 = **0.836** | 41/59 = **0.695** |
| dettato **repaired** | 26/97 = 0.268 | 20/66 = 0.303 | 15/51 = 0.294 | 21/73 = 0.288 | 18/59 = 0.305 |

Basic Pitch wins **every part** in this mode too — and the margin is not close
(0.763 vs 0.268 on T1, the part §5.5 says the proxy supports least).

**Basic Pitch wins in both matching modes.** dettato's precision is far higher
(0.840 vs 0.441 at octave equivalence — 100 of its 119 notes land on a proxy
note), but it only ever *finds* 100 of the 346 proxy notes.

### 5.3 dettato gets the same threshold sweep Basic Pitch got

R-04's own lesson is that **the default thresholds are what cost Basic Pitch two
thirds of its recall** (0.205 → 0.451). Measuring dettato only at its defaults
would not be like-for-like, so dettato's decoder thresholds were swept too:
onset, second-voice onset, offset, frame threshold, frame-low-frames and the
onset NMS radius, over the same 40 s cut of the same BYPASS audio, scored with
the same matcher and the same proxy.

| setting | best level | notes | strict R | strict P | strict F1 | octave R | octave P | octave F1 | wall s |
|---|---|---|---|---|---|---|---|---|---|
| `default` | repaired | 127 | 0.1647 | 0.4488 | 0.2410 | 0.3035 | 0.8268 | 0.4440 | 253.8 |
| `fr30` | repaired | 125 | 0.1647 | 0.4560 | 0.2420 | 0.3006 | 0.8320 | 0.4416 | 198.0 |
| `fr25_on20_v225` | repaired | 130 | 0.1676 | 0.4462 | 0.2437 | 0.3121 | 0.8308 | 0.4538 | 198.4 |
| `fr20_on15_v220` | repaired | 143 | 0.1792 | 0.4336 | 0.2536 | 0.3353 | 0.8112 | 0.4744 | 218.9 |
| `fr15_on10_v215_off20` | repaired | 154 | 0.1821 | 0.4091 | 0.2520 | 0.3497 | 0.7857 | 0.4840 | 199.3 |
| `fr30_on15_v215_nms1` | repaired | 143 | 0.1850 | 0.4476 | **0.2618** | 0.3410 | 0.8252 | 0.4826 | 194.1 |
| `fr20_on15_v215_nms1_off20` | repaired | 144 | 0.1792 | 0.4306 | 0.2531 | 0.3382 | 0.8125 | 0.4776 | 256.9 |
| `floor_fr10_on10_v210_off15_nms1` | repaired | 157 | 0.1908 | 0.4204 | **0.2624** | 0.3584 | 0.7898 | **0.4930** | 202.2 |

*(the sweep is 8 points on a 40 s cut; the full R-06 grid is a different, much
larger row — see §7. All 40 rows — 8 settings × 5 levels — are in the committed
records `Tests/Spikes/GroundTruth/r05-dettato-sweep.json` and
`r05-dettato-sweep.csv`; the table above is the best level per setting.)*

**The sweep moves dettato's strict F1 from 0.2410 to 0.2624 and its octave F1
from 0.4440 to 0.4930 — and it never comes close to Basic Pitch's best**
(0.3333 strict / 0.5556 octave, §4/§5.2). The shape is the same as R-04's
lesson in reverse: **loosening dettato's thresholds buys recall and costs
precision**, so its F1 rises only slightly (0.241 → 0.262 strict) while its
estimate note count nearly doubles (121 → 178 transcribed). The floor point
(onset 0.10, second-voice 0.10, offset 0.15, frame 0.10, NMS 1) is the best
point found on either axis set — and it is *below* the frame threshold range
the R-06 row originally named (0.20–0.45), which is why R-06's grid extends the
frame axis down to 0.05.

**The repairer helps, consistently and on every point** — so it is not a wash
here (the correction to the earlier reading of the default arm):

| setting | transcriber F1 (R/P) | repaired F1 (R/P) | ΔF1 | notes | repairer's own count |
|---|---|---|---|---|---|
| `default` | 0.2355 (0.1590/0.4545) | 0.2410 (0.1647/0.4488) | +0.0055 | 121 → 127 | kept 119 / inserted 8 / dropped 2 |
| `fr30` | 0.2355 (0.1590/0.4545) | 0.2420 (0.1647/0.4560) | +0.0065 | 121 → 125 | kept 119 / inserted 6 / dropped 2 |
| `fr25_on20_v225` | 0.2375 (0.1647/0.4254) | 0.2437 (0.1676/0.4462) | +0.0062 | 134 → 130 | kept 123 / inserted 7 / dropped 11 |
| `fr20_on15_v220` | 0.2369 (0.1705/0.3882) | 0.2536 (0.1792/0.4336) | +0.0166 | 152 → 143 | kept 140 / inserted 3 / dropped 12 |
| `fr15_on10_v215_off20` | 0.2451 (0.1821/0.3750) | 0.2520 (0.1821/0.4091) | +0.0069 | 168 → 154 | kept 149 / inserted 5 / dropped 19 |
| `fr30_on15_v215_nms1` | 0.2390 (0.1734/0.3846) | 0.2618 (0.1850/0.4476) | **+0.0227** | 156 → 143 | kept 140 / inserted 3 / dropped 16 |
| `fr20_on15_v215_nms1_off20` | 0.2390 (0.1734/0.3846) | 0.2531 (0.1792/0.4306) | +0.0140 | 156 → 144 | kept 141 / inserted 3 / dropped 15 |
| `floor_fr10_on10_v210_off15_nms1` | 0.2443 (0.1850/0.3596) | 0.2624 (0.1908/0.4204) | +0.0182 | 178 → 157 | kept 154 / inserted 3 / dropped 24 |

ΔF1 is **+0.0055 … +0.0227 on all eight points** — the repairer is a real but
small positive, and it is the reason the repaired level is the best level on
every point of the sweep. It does not close the gap to Basic Pitch.

### 5.4 It is not a timing artefact, and it is not a pitch artefact

On the BYPASS arm's note list (130 s, repaired level), three sweeps of the
matcher, holding the notes fixed:

* **a constant onset offset**: the best offset is **0 ms** (−40 ms and +20 ms
  are the neighbours, both worse: F1 0.228 vs 0.232). dettato is not late.
* **a constant pitch offset**: the best offset is **0 semitones** (every other
  offset, including ±12, is far worse: −12 st → F1 0.017, +12 st → 0.151).
  dettato is not systematically an octave off.
* **a wider onset tolerance**: F1 0.232 at ±100 ms (the repo's gate), 0.280 at
  ±150 ms, **0.327 at ±200 ms**, 0.340 at ±300 ms, 0.361 at ±500 ms, 0.387 at
  ±1000 ms. So dettato only *reaches* Basic Pitch's best F1 (0.333) somewhere
  between ±200 ms and ±300 ms — i.e. only by loosening the gate to **two to
  three times** its width — and the R-04 gate is ±100 ms, so that is not a legal
  comparison. (The full sweep is in the record: `arms[0].diagnostics`.)

### 5.5 The reference proxy's upper register is not supported by the audio

`Tests/Spikes/reference_support_check.py` measures, in each proxy note's own time
span, the energy at the note's harmonic series (f0, 2f0, 3f0) against the energy
at its sub-harmonics (f0/2, f0/4). Where the sub-harmonics dominate, the label
has the signature of a harmonic being read as a fundamental.

| part | proxy notes | evaluated | supported | median own/sub |
|---|---|---|---|---|
| T1 | 97 | 96 | **0.302** | 0.52 |
| T2 | 66 | 66 | **0.515** | 1.03 |
| BARITENOR | 51 | 51 | 0.863 | 10.23 |
| BARITONE | 73 | 73 | 0.822 | 10.42 |
| BASS | 59 | 58 | 1.000 | 20.62 |

*(the proxy has 346 notes; 344 fall inside the 90–130 s window and can be
evaluated — the 2 that do not are skipped by the harness.)*

| MIDI band | evaluated | supported | median own/sub |
|---|---|---|---|
| 36–48 | 41 | 1.000 | 22.13 |
| 48–55 | 60 | 0.800 | 13.08 |
| 55–62 | 81 | 0.901 | 9.90 |
| **62–67** | 64 | **0.375** | 0.65 |
| **67–72** | 61 | **0.279** | 0.49 |
| 72–90 | 37 | 0.595 | 1.12 |

**So the proxy is demonstrably shaky in the tenor range** — the two weakest
bands are **67–72 (0.279 supported, median own/sub 0.49)** and **62–67 (0.375,
0.65)**, i.e. for a third to two-thirds of those proxy notes there is *more*
energy at the sub-harmonics than at the note's own series. The 72–90 band is
0.595 supported but its median own/sub is only **1.12** — marginal rather than
decisively supported. Below MIDI 62 the proxy is solid (0.80–1.00 supported,
median own/sub 9.9–22.1). This is exactly the range where Basic Pitch scores
best and dettato scores worst. It is a **real** caveat on the absolute numbers
and it is why the hand label (R-01 / **D-71**) is still the gate. It is reported
here as a pointer list (`unsupported_notes` in the record): this is where the
human's ear should go first.

**But it does not rescue dettato**, for three reasons:

1. The octave-equivalence table in §5.2 *is* the test for this hypothesis: if the
   proxy's high notes are octave errors, an engine that reports the true (lower)
   pitches still hits them under `tol_midi = 12`. **Basic Pitch wins there too**
   (F1 0.556 vs 0.430; per part, 0.763 vs 0.268 on T1, and Basic Pitch wins
   every part).
2. dettato's precision is *high* (0.840 at octave equivalence). If dettato were
   systematically mis-estimating the register, its precision would collapse; it
   does not. It is **missing** notes, not inventing them.
3. The union test in §5.6: if the whole discrepancy were "the proxy is wrong up
   high", the two engines would agree everywhere else. They do not — they agree
   on only 86 of Basic Pitch's 260 octave hits.

### 5.6 What dettato *does* contribute: it is complementary, not redundant

The overlap of the two engines' hits, on the same note lists (BYPASS arm):

| | strict | octave |
|---|---|---|
| Basic Pitch best — hits | 156 | 260 |
| dettato repaired — hits | 54 | 100 |
| **both** | 42 | 86 |
| **dettato only** | **12** | **14** |
| Basic Pitch only | 114 | 174 |
| reference notes **neither** finds | 178 | **72** |

A naive union chain (both note lists concatenated, no de-duplication) gives:

| | notes | recall | precision | F1 |
|---|---|---|---|---|
| union, strict | 709 | **0.486** | 0.237 | 0.319 |
| union, octave | 709 | **0.815** | 0.398 | 0.535 |

**This is R-22 material, not an R-05 conclusion.** The union's recall beats
Basic Pitch alone (0.486 vs 0.451 strict; **0.815 vs 0.751** octave) and its F1
does not, because the note lists are not de-duplicated. It is a signal that the
two engines see **different** notes, so a second-opinion chain is worth a proper
row — and a signal that **21 % of the proxy's notes (72 of 346) are found by
neither engine at all**, which is the real shape of the R1 recall gap.

dettato's own contribution is small but real: **12 reference notes in strict
mode, 14 in octave mode, that Basic Pitch does not find**. It is not a second
full transcription — it is a different, sparser slice of the same song.

dettato's repairer, measured on its own: 355 notes transcribed → **339 kept, 21
inserted, 16 dropped** (bypass arm); 342 → 328 kept, 19 inserted, 14 dropped
(demucs arm). It moves and adds notes; it does not transform the result.

### 5.7 Cost on this box (not device numbers)

| | BYPASS | DEMUCS |
|---|---|---|
| transcriber wall time | 953.5 s for 130 s of audio | 716.6 s |
| **transcriber RTF** | **7.33** | **5.51** |
| repairer wall time | 4.1 s (0.4 % of the transcriber) | 5.8 s |
| peak RSS | 1732.8 MB | 1712.7 MB |
| tuning estimate | 22.2 cents flat (shift applied −22.2, ratio 0.98726) | 19.5 cents flat (shift −19.5, ratio 0.98882) |

dettato estimated this recording **22 cents flat** and retuned it. The times map
back with `t_source = t_retuned × r`, which is dettato's own convention
(`dettato/grouper/retune.py`); the harness applies it and §5.4 shows no residual
timing error afterwards.

**These are not iPhone numbers and must never be quoted as such.** They are
Linux x86 CPU numbers with 4 torch threads, and they are **bad** in the way that
matters for R-07: RTF 7.3 means a 5-minute song takes **~37 minutes** here, and
peak RSS **1.73 GB** is already over the A14 separation-task ceiling of 1.5 GB
(§8 of AGENTS) before the repairer's hidden-state buffer is counted.

---

## 6 · The verdict

**dettato does NOT justify itself as the primary engine on this excerpt. The
R-05 row's question is answered: it does not overturn Basic Pitch.**

| | Basic Pitch **best** | dettato **best** | who wins |
|---|---|---|---|
| strict F1 (its own best threshold setting) | **0.333** | 0.262 | Basic Pitch |
| strict recall | **0.451** | 0.191 | Basic Pitch |
| octave F1 | **0.556** | 0.493 | Basic Pitch |
| octave recall | **0.751** | 0.358 | Basic Pitch |
| strict precision | 0.264 | **0.420** | dettato |
| octave precision | 0.441 | **0.790** | dettato |
| the 0.80 recall gate | **not met** (0 of 2240 settings) | **not met** | neither |

*(dettato's "best" column is the best point of its own threshold sweep, §5.3 —
`floor_fr10_on10_v210_off15_nms1`, repaired level: 157 notes in the 40 s cut,
strict R/P/F1 0.191/0.420/0.262, octave R/P/F1 0.358/0.790/0.493. The sweep
runs on the 40 s cut of the scored window, so its absolute numbers differ
slightly from the 130 s arm run in §5.1 (there, the same level reads
0.156/0.454/0.232 strict and 0.289/0.840/0.430 octave, on 119 notes); both
engines are scored against the same 346 reference notes in the same 90–130 s
window.)*

The human's stated priority for R1 is **note recall first**; on recall dettato is
**2.4× worse** than Basic Pitch at its best, and **neither** engine is anywhere
near the 0.80 gate. dettato's win is **precision**: on the full 130 s window it
emits 119 notes where Basic Pitch emits 590, and **84 %** of them land on a
proxy note under octave equivalence (79 % at the sweep's best point).

**The verdict is stated with its caveat, in this order:**

1. **What was measured:** dettato (transcriber + evidence repairer, no grouper,
   no drums) on the same real excerpt, the same matcher and the same reference
   proxy as Basic Pitch, at dettato's defaults **and** at its own swept best.
2. **The result:** Basic Pitch's best beats dettato's best in **both** matching
   modes, on recall and on F1.
3. **The caveat:** the reference proxy's upper register is **not supported by the
   audio** (§5.5) — so these are proxy numbers and the hand label (R-01/D-71)
   may move them.
4. **Why the caveat does not overturn the result:** under the octave-equivalent
   reading that the caveat calls for, Basic Pitch still wins (§5.2); dettato's
   high precision shows it is **missing** rather than mis-registering (§5.5);
   and the two engines' hits only partly overlap (§5.6), which a proxy error
   alone cannot explain.
5. **What survives the verdict:** dettato's note list is **complementary**. It
   contributes 14 reference notes under octave equivalence that Basic Pitch
   misses (12 in strict mode), and a union chain reaches recall **0.815** in
   that mode. dettato should therefore be carried into **R-22 (the bake-off)**
   as a **second opinion**, not discarded.

---

## 7 · What the verdict does and does not decide

**It DOES decide:**

* **R-05 is answered.** dettato does not overtake Basic Pitch's best setting on
  this excerpt; the row's "justifies dettato as primary — or overturns it"
  question resolves to **overturned as primary**.
* **The primary-chain decision (R-15) cannot be "dettato primary".** The
  evidence for that choice is not there; R-15 must now weigh Basic Pitch (with
  its app-side constants repaired), dettato as a second opinion, and the other
  engines R-08…R-14 bring in.
* **dettato must not be dropped.** Its precision profile and its complementary
  hits are a measured asset; **R-22** gets a union-chain row.
* **R-06 must be a sparse, reasoned grid.** The R-06 row asks for a grid whose
  full form is ~360 points; at 3–7 minutes a point on this box that is **40+
  hours** of compute. R-06 runs a sparse grid around the points measured here
  and records the cost reality.
* **R-07 (the ONNX/CoreML port) needs a memory design before it starts.** The
  repairer consumes the transcriber's hidden states: `H` is
  **(T, 88, 368) fp16** at 20 ms frames, i.e. **≈3.2 MB per second of audio**
  (421 MB at 130 s, 583 MB at 180 s), on top of a 1.73 GB peak RSS. On an A14
  with 6 GB the whole-song buffer is a no-go. **Upstream already has the
  answer**: `dettato/evidence/features.py` provides `gather_hidden_2pass` —
  "the same two vectors without holding the whole song's hidden state" — and
  `MAX_S_1PASS = 250.0` switches long recordings off the one-pass path. So the
  port's requirement is **not** "invent chunking" but **"reproduce upstream's
  two-pass gather"** (only 2 × 368 numbers per note ever survive into the
  evidence vector). The ONNX port has to do that, or the memory scales with
  song length.

**It does NOT decide:**

* **It is not an accuracy measurement.** The reference is a proxy; the hand
  label (R-01 / **D-71**) is still open and is the gate for R1.
* **It does not clear or condemn dettato as an engine.** It is one 90–130 s
  excerpt of one recording, one separator arm, one machine, no per-part
  grouping (the grouper is NC-encumbered and was never downloaded — so every
  dettato number here is **part-agnostic**), no live/streaming path.
* **It says nothing about the device.** No ONNX export exists, no CoreML
  export exists, no A14 number exists (§5.7's RTF and RSS are Linux x86
  numbers). R-07 is where the device question is answered.
* **It does not close R-15.** A bake-off over the other engines is still
  required; one candidate losing on one excerpt is evidence, not a ruling.
* **It does not validate the proxy's high register.** It only shows where the
  proxy is weakest. The correction is the human's ear.

---

---

## 8 · Reproducing it

```bash
# 0. the clone + the venv (NOT in git; the weights are NOT in git)
git clone https://github.com/kobimusic/dettato
python3 -m venv venv && ./venv/bin/pip install torch --index-url https://download.pytorch.org/whl/cpu
./venv/bin/pip install -e dettato

# 1. the BYPASS arm (the same f32 WAV R-04 used)
OMP_NUM_THREADS=4 MKL_NUM_THREADS=4 ./venv/bin/python \
  Tests/Spikes/dettato_accuracy.py \
  --input /path/to/input_bypass.f32.wav --label bypass-22050 \
  --window 90 130 --out r05-bypass-22050.json --notes-out r05-bypass-22050.tsv --threads 4

# 2. the DEMUCS arm
OMP_NUM_THREADS=4 MKL_NUM_THREADS=4 ./venv/bin/python \
  Tests/Spikes/dettato_accuracy.py \
  --input /path/to/input_demucs.f32.wav --label demucs-22050 \
  --window 90 130 --out r05-demucs-22050.json --notes-out r05-demucs-22050.tsv --threads 4

# 3. dettato's own threshold sweep (the symmetry R-04 demands)
./venv/bin/python Tests/Spikes/dettato_threshold_sweep.py \
  --input /path/to/win90_130_bypass.f32.wav --label bypass-90-130 \
  --window 90 130 --offset-s 90 --threads 4 \
  --out r05-sweep-bypass.json --csv r05-sweep-bypass.csv

# 4. is the REFERENCE supported by the audio? (the spectral own/sub check)
./venv/bin/python Tests/Spikes/reference_support_check.py \
  --audio /path/to/input_bypass.f32.wav \
  --reference Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv \
  --window 90 130 --out r05-reference-support.json

# 5. the merged record + the printed comparison table
python3 Tests/Spikes/dettato_compare.py \
  --basicpitch Tests/Spikes/GroundTruth/r04-threshold-sweep.json \
  --basicpitch-tensors /path/to/python_bypass_tensors.npz \
  --dettato r05-bypass-22050.json r05-demucs-22050.json \
  --dettato-notes r05-bypass-22050.tsv r05-demucs-22050.tsv \
  --sweep r05-sweep-bypass.json \
  --support r05-reference-support.json \
  --out Tests/Spikes/GroundTruth/r05-dettato-accuracy.json
```

**The weights and the audio never enter git**: the weights come from the HF Hub
into the local cache (the hashes are in §1.2), the audio stays on the dev box.
The committed artefacts are the *records* (JSON/CSV) and the harness — no model
file, no audio, no `.npz` of the reference tensors.

---

## 9 · What this row does not cover

* **No hand label.** The reference is R-02's **annotator proxy**. R-01 is
  `BLOCKED(human-ear)` and **D-71** is open. Every number here is a proxy
  number and none of them is an accuracy. §5.5 shows where the proxy is weakest
  and §5.5's `unsupported_notes` list is where the ear should go first.
* **No device measurement.** No ONNX export, no CoreML export, no iPhone run, no
  A14 RTF or RSS. §5.7's RTF 7.33 / RSS 1.73 GB are **Linux x86 CPU** numbers
  with 4 torch threads.
* **No per-part dettato tracks.** The **grouper** — the component that would
  assign notes to voices — is **NC-encumbered** and was never downloaded. Every
  dettato number here is **part-agnostic**; the per-part columns are the
  reference's parts scored against a part-agnostic estimate. dettato's
  suitability for **per-part** recall (the user's second priority) is therefore
  **untested**.
* **No drums model** (NC, never downloaded) and no drum/vocal separation from
  dettato's side.
* **Not the full R-06 grid.** The sweep here is 8 points on a 40 s cut. The
  R-06 row's full grid (~360 points at 3–7 min each) is **40+ hours** of
  compute on this box; R-06 runs a sparse grid and records the cost.
* **One recording, one excerpt, one separator arm.** 90–130 s of one SDA
  recording; only the **default** demucs arm was measured (no separator
  variants, no other songs). The R1 scope is the user's own library, so
  generalisation to other recordings is unknown.
* **No live/streaming path.** dettato is run offline over the whole excerpt;
  nothing here says anything about a real-time mic path (the mic path already
  works, per R-03/R-04).
* **The union chain is a diagnostic, not a design.** §5.6 concatenates two note
  lists with no de-duplication, no per-part assignment and no app-level
  cleanup. A real union chain is R-22's row, and it needs a de-duplication and
  a part-assignment rule before its numbers mean anything.
* **No licence conclusion.** dettato stays **Tier B** (D-45): recorded risk,
  human sign-off before any commercial/App Store distribution, **never**
  described as clean. Under D-68 `PERSONAL_RESEARCH_STACK` it is usable for the
  human's own research use. This row changes nothing in that classification.
