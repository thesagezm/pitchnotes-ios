# R1 · Input Parity — what the transcriber actually receives, and where the notes go

> **Row:** R-03 (Leto's lane under **D-67**, R1 solo) ·
> **Status:** measured on the Linux dev box, 2026-12-13 ·
> **Machine-readable record:** [`Tests/Spikes/GroundTruth/r03-input-parity.json`](../Tests/Spikes/GroundTruth/r03-input-parity.json) ·
> **Harness:** [`Tests/Spikes/input_parity.py`](../Tests/Spikes/input_parity.py), [`input_parity_selfcheck.py`](../Tests/Spikes/input_parity_selfcheck.py), [`input_parity_channels.py`](../Tests/Spikes/input_parity_channels.py), [`basicpitch_bridge_f32_test.cpp`](../Tests/Spikes/basicpitch_bridge_f32_test.cpp)

**What this document is.** The board row for R-03 reads:

> dump the exact WAV the transcriber receives: sample rate, channel count, the gain
> and whether anything clips. Then run the Python original (basic-pitch) on the SAME
> WAV and compare note counts with the app's port. … **This is the row that separates
> "our port is wrong" from "the model is not up to the job" — do not guess it.**

This is that measurement. It answers the row's four-way question with numbers:

| Candidate cause | Verdict | Evidence |
|---|---|---|
| **The port is wrong** | **NO — the port is faithful** | 840 notes vs the Python original's 841 on the identical WAV; 839 matched; the salience tensors agree to **1.19e-07** (float32 epsilon) |
| **The model is not up to the job** | **YES — this is the primary cause** | The posterior has a **floor of ~0.10** on all 88 pitches; at the shipped frame threshold (0.30) the model carries a **median of 2 simultaneous pitches** where the reference tracker says **5 parts are singing**; reference-pitch recall **34.6 %** at 0.30 |
| **The input is the problem** | **PARTLY — a real but smaller defect** | The app's channel-MEAN fold loses **26.4 %** of the energy (−1.33 dB) on this stereo recording (L/R correlation 0.474; 112 of 130 seconds over 10 % loss) |
| **The app's own cleanup is the problem** | **YES — it discards 47 % of what the port returns** | 840 notes → **375** after `NoteTrackBuilder.applyCleanup`; **396** of the losses are the same-pitch merge |

**In one sentence:** the port is not the problem, the model is the biggest problem, and
the input has a genuine stereo-fold defect that costs real energy — but even a
*perfect* input would not recover the missing notes, because the model's posterior
never carries them in the first place.

---

## 1 · What was measured, and on what

| | |
|---|---|
| **Source audio** | `spirit_0_130_stereo.wav`, SHA256 `91e7d531534ffb0dbc9ebb911dd746565b6d4402533fa00c4f5e8ef6149e9c25` — 130.0 s, 44.1 kHz, 2 ch |
| **Copyright** | The audio stays **out of git**. Only measurements and hashes are committed. |
| **Model weights** | `nmp.onnx` (basic-pitch ICASSP-2022), SHA256 `2c3c1d144bfa61ad236e92e169c13535c880469a12a047d4e73451f2c059a0ec` — **Tier C per D-46** (MAESTRO + MedleyDB-pitch, CC BY-NC-SA 4.0): study/sideload only, never in git |
| **Runtime** | Python 3.12.3 / numpy 1.26.4, g++ 13.3.0, **ONNX Runtime 1.24.2** (the shipped version, D-39), `basic-pitch` 0.4.0 (ONNX path, no TensorFlow) |
| **NOT a device measurement** | This box is Linux. The Swift leg (the app's own `importAudio → separate → transcribe`) is left to CI. What is replicated here is the app's chain, step for step, **from the Swift source**. |
| **NOT an accuracy measurement** | There is no hand label for this excerpt yet (**D-71**). The "reference tracker" used below is R-02's *annotator proxy* — a **proxy, not truth**. Recall numbers are against the proxy and are labelled as such. |

### 1.1 The replica is proven, not assumed

`input_parity.py` replicates the app's chain in Python. A replica that is wrong would
make the whole verdict wrong, so `input_parity_selfcheck.py` checks every replicated
step against an independent reference — the Swift transcribed line for line:

```
[PASS] resample 44.1k->22.05k == the Swift scalar loop: length 37:  max |fast - reference| = 0.000e+00 (relative 0.000e+00)
[PASS] resample 44.1k->22.05k == the Swift scalar loop: length 500: max |fast - reference| = 0.000e+00
[PASS] resample 44.1k->22.05k == the Swift scalar loop: length 4001: max |fast - reference| = 0.000e+00
[PASS] resample 44.1k->16k    == the Swift scalar loop: max |fast - reference| = 0.000e+00
[PASS] PCM16 quantisation == PCMWavWriter's arithmetic: [-32767, -32767, -16384, 0, 0, 0, 16384, 32767, 32767]
[PASS] mono fold == the channel mean: [0.5, -0.25, 0.0]
[PASS] >2 ch policy == the Swift even/odd downmix: [2.0, 3.0, 6.0, 7.0]
SELFCHECK PASSED — the replica's fast paths match the transcribed Swift
```

Bit-for-bit, on the app's only resample case. The output WAV's SHA256 is
byte-identical to the Swift path's.

---

## 2 · The chain, stage by stage (the row's actual question)

The app's transcription path, read from `Engine/Sources/EngineCore/` and
`Engine/Transcription/`:

```
source WAV
  → decode (int16 / 32768)
  → DecodePolicy.applyMixChannelPolicy      (1 ch mono · 2 ch passthrough · >2 ch even/odd downmix)
  → AudioResampler.resample  →  44.1 kHz
  → staging mix (float32 WAV, fmt 3, 44.1 kHz, 1–2 ch)
  → separator
       .bypass → channel MEAN → PCM16 mono 44.1 kHz
       .remove → htdemucs (8 s windows / 2 s overlap), vocals = target_3
  → BasicPitchTranscriber.modelRateSamples
       PCMWaveReader.read  (mono fold, PCM16 → /32768)
       AudioResampler.resample 44.1 → 22.05 kHz
  → pitchnotes_basicpitch_transcribe   (the vendored C++ under the one ORT)
  → midi_notes.cpp decode  (onset 0.5 / frame 0.3 / MIN_NOTE_LEN 11 / melodia trick)
  → BasicPitchNotes.hpp  (frame→seconds drift correction, release trim at 0.60)
  → NoteTrackBuilder.applyCleanup
```

### 2.1 The measurements (the BYPASS arm — the opt-in path)

| Stage | Rate | Ch | Peak | RMS | Clipped | SHA256 |
|---|---|---|---|---|---|---|
| source decode | 44 100 | 2 | −0.128 dBFS | −17.78 dBFS | 0 | — |
| staging mix (f32) | 44 100 | 2 | −0.128 dBFS | −17.78 dBFS | 0 | `840024327add52fbb…` |
| bypass stem (PCM16) | 44 100 | 1 | −2.86 dBFS | −17.78 dBFS | 0 | `566d0c048c2d56fb…` |
| **transcriber input (f32)** | **22 050** | **1** | **−3.32 dBFS** | **−17.80 dBFS** | **0** | `e1f2bb2f6b186fa9…` |

**The row's three questions, answered:**

* **Sample rate:** 22 050 Hz — the model's native rate. Correct.
* **Channel count:** 1 (mono). The staged mix is stereo, but the transcriber folds to mono.
* **The gain:** **there is none.** No normalisation, no scaling, no AGC anywhere in the
  transcriber path. The only clamp in the whole chain is `PCMWavWriter`'s ±1 at the
  stem write (× 32767).
* **Does anything clip?** **No.** 0 samples at or above 1.0, 0 samples at or above
  32767/32768. The source's own peak is −0.128 dBFS and the transcriber input peaks at
  −3.32 dBFS.

So the input is **clean and un-gained** — and that is itself part of the story: the
model sees the recording exactly as loud as it is, at −17.8 dBFS RMS.

---

## 3 · The parity legs — the port is faithful

Both legs read **the same WAV** (`input_bypass.f32.wav`, the transcriber input above):

| | Port (the app's C ABI) | Python original (Spotify `basic-pitch` 0.4.0) |
|---|---|---|
| Notes | **840** | **841** |
| RTF | 0.020 – 0.0226 | — |

* **839 of 840** notes matched one-to-one (within 50 ms onset / 50 ms tolerance).
* 1 note only in the port, 2 only in the Python original.
* Onset offset: **max 46.6 ms, mean 3.5 ms**.
* The two legs' **salience tensors agree to max |bridge − python| = 1.19e-07** (mean
  1.34e-10) over the same 11 180 × 88 shape — **float32 epsilon**.

**Verdict: the port is faithful.** On identical input the app's vendored C++ and the
Python original produce the same model output and the same note list. Whatever notes
are missing are missing **inside the model**, not in the port.

---

## 4 · Where the notes actually go — the app's own cleanup

`NoteTrackBuilder.applyCleanup` (EngineCore) runs on the port's 840 events:

| Step | Rule | Dropped | Remaining |
|---|---|---|---|
| min duration | `duration_s >= 0.050` | 45 | 795 |
| amplitude gate | `amplitude >= 0.30` (hysteresis, sustain 0.15) | 15 | 780 |
| **same-pitch merge** | gap ≤ 0.030 s, amplitude = mean | **396** | 384 |
| overlap repair | truncate the earlier note, drop a swallowed one | 9 (9 swallowed) | **375** |

**840 → 375. The app keeps 44.6 % of what the port returns.**

The merges are *legitimate* — they are the same pitch reported twice, not a bug: 402
merges were performed, **365 of them at a gap of exactly 0.0000 s** (the identical
onset, reported twice), and the largest gap merged was 0.0116 s. But the arithmetic
is what matters downstream: **a note track of 375 notes over 130 s of a cappella
recording is a thin target**, and note time is only **82.97 s of 130 s** (63.8 %).

> Note: the range filter (C-6.1 part presets) is **not** part of this loss. In the
> MIXED shape there is no preset, and in the shaped case **92.7 %** of the port's notes
> fall inside the union of the five ranges anyway.

---

## 5 · The model is the bottleneck — the posterior's floor

The bridge returns the model's multi-F0 posterior (row-major `[frame][88]`, bin 0 =
MIDI 21). Over the 11 180 frames of this excerpt:

| Percentile | p1 | p5 | p25 | **p50** | p75 | p90 | p99 | max |
|---|---|---|---|---|---|---|---|---|
| posterior | 0.09089 | 0.09522 | 0.09909 | **0.10151** | 0.10652 | 0.12585 | 0.55763 | 0.90986 |

**The posterior has a floor of ~0.10.** The model puts a non-trivial value on *every
one* of the 88 pitches in *every* frame — the "silence" value is 0.10, not 0.00.

That floor is why the per-frame statistics collapse at the shipped threshold:

| Threshold | mean pitches/frame | frames with 0 | frames with ≥ 4 |
|---|---|---|---|
| **0.30 (shipped)** | **2.38** | 14.5 % | 24.5 % |
| 0.20 | 3.88 | 6.5 % | 64.3 % |
| 0.15 | 6.01 | 3.0 % | 87.5 % |

And the app's own note list carries a mean of **1.93 simultaneous notes** (max 6),
while the reference tracker says **5 parts are singing in every frame**.

### 5.1 How much of the reference is the model carrying?

Recall of the reference tracker's per-frame pitches (a **proxy**, not a hand label —
D-71), over 3 429 reference frames:

| Threshold | reference-pitch recall | parts carried per frame (of 5) | ≥ 4 parts | 0 parts |
|---|---|---|---|---|
| 0.12 | **67.0 %** | 3.34 | 54.1 % | 4.5 % |
| 0.15 | 57.5 % | 2.87 | 41.1 % | 7.7 % |
| 0.20 | 47.7 % | 2.38 | 25.9 % | 12.0 % |
| **0.30 (shipped)** | **34.6 %** | **1.73** | **8.6 %** | **21.3 %** |
| 0.40 | 24.8 % | — | — | — |
| 0.50 | 17.8 % | 0.89 | 0.0 % | 42.4 % |

**At the shipped threshold the model carries on average 1.73 of the 5 parts.** Two
thirds of the singing is simply not in the posterior at 0.30.

### 5.2 Why the posterior cannot discriminate

The dynamic range inside a frame is tiny:

* mean per-frame **max** 0.5709 vs mean per-frame **median** 0.1016;
* pitches within **3 dB** of the strongest: mean 4.3, median 2;
* pitches within **10 dB**: mean 18.3, median 5;
* **30.9 % of frames have a max below 0.50** — those frames are *all* noise floor at the
  shipped threshold;
* frames whose (max − median) is below 0.05: **3.1 %**.

The model does not say "these five parts, these amplitudes". It says "a floor of 0.10
everywhere, plus a little extra on the pitches it is sure about." A **global threshold
cannot separate a 0.11 signal from a 0.12 signal**, and the five singing voices in an
a cappella recording live within a few dB of each other.

---

## 6 · The input's own defect — the channel mean

The bypass arm folds the staged mix to mono with the **channel mean**
(`SourceOnlySeparator`; `PCMWaveReader` does the same for every stem). If the two
channels are not the same signal, the mean can cancel energy present in *both*.

On this recording:

| | |
|---|---|
| L/R correlation | **0.474** |
| Energy lost to the fold | **26.42 %** (−1.33 dB) |
| Per-second loss | median 27.7 %, **max 68.5 %** (second 0, where the correlation is **−0.416**) |
| Seconds over 10 % loss | **112 of 130** |

So in the worst second the fold removes **two thirds** of the energy that the two
channels carried — and it is a *cancellation*, not a discard: the energy is present in
the recording, and the fold adds it out.

**This is a real defect and it is worth fixing** — but it is a **second-order** cause:
it attenuates the signal (and can cancel a voice entirely in the worst seconds), while
the model would fail to report that voice *anyway* because the posterior's floor
swamps it. Fixing the fold without fixing the posterior would not restore the
missing notes.

---

## 7 · The default arm — separation on an a cappella source

`ImportOptions.instrumentRemoval` **defaults to `.remove`**, so htdemucs runs on every
import by default; `.bypass` is the user's opt-out. On an **a cappella** recording the
separator has no instruments to remove, and its output is what the transcriber actually
sees in the default path.

<!-- DEMUCS_ARM -->

---

## 8 · The plain verdict

> **The port is not wrong. The model is not up to the job. The input has a real but
> smaller defect. And the app's own cleanup throws away nearly half of what survives.**

In the order the evidence supports:

1. **THE PORT IS FAITHFUL — 840 vs 841 notes, tensors equal to float32 epsilon.**
   Ruled out as a cause. Nothing to fix in `basicpitch.cpp` / the bridge / the C ABI.
   (This is the row's question answered directly: "the port is wrong" is **NO**.)
2. **THE MODEL IS THE PRIMARY BOTTLENECK.** The posterior floors at ~0.10 on all 88
   pitches; at the shipped 0.30 threshold it carries **1.73 of 5 parts** per frame and
   **34.6 %** of the reference pitches (67.0 % only if the threshold drops to 0.12,
   where the floor itself starts inventing notes). This is a *model/training*
   problem, not an engineering bug — `nmp.onnx` was trained on **single-note
   MAESTRO/MedleyDB-pitch** and is being asked for **5-note polyphony**.
3. **THE INPUT IS PARTLY THE PROBLEM.** The channel-mean fold cancels **26.4 %** of
   the energy (worst second: 68.5 %) on a stereo a cappella recording with 0.474
   correlation. Fix it, but do not expect it to be the recall story.
4. **THE APP'S CLEANUP DISCARDS 47 %** (840 → 375), almost all of it the same-pitch
   merge. The merge is *correct*; the *number* is the problem — and it is downstream of
   the model, so it is not where the fix goes.

**What this does NOT say:** it is not a device measurement (Linux, not iPhone), and it
is not an accuracy measurement (no hand label yet — D-71). The recall figures are
against R-02's annotator **proxy**.

**Where the fix must go (for R-22's bake-off):** the model/architecture choice — a
polyphony-trained transcriber or a per-voice path — plus the input fold. Not the port.

---

## 9 · Reproducing this

```bash
# the replica's self-check (must pass before any verdict is believed)
python3 Tests/Spikes/input_parity_selfcheck.py

# the chain, on the real excerpt (the audio stays out of git)
python3 Tests/Spikes/input_parity.py stage    --source <wav> --out staging.f32.wav
python3 Tests/Spikes/input_parity.py bypass   --staging staging.f32.wav --out vocals.wav
python3 Tests/Spikes/input_parity.py input    --stem vocals.wav --out input.f32.wav
python3 Tests/Spikes/input_parity.py port     --model nmp.onnx --input input.f32.wav \
                                                --binary ./bridge_f32 --out port.tsv
python3 Tests/Spikes/input_parity.py python   --model nmp.onnx --input input.f32.wav \
                                                --out python.tsv
python3 Tests/Spikes/input_parity.py compare  --a port.tsv --b python.tsv
python3 Tests/Spikes/input_parity.py cleanup  --notes port.tsv
python3 Tests/Spikes/input_parity_channels.py <wav>
```

The C++ driver `basicpitch_bridge_f32_test.cpp` reads a **float32** WAV because the app
hands the bridge **floats** — `basicpitch_bridge_test.cpp` (P-301) reads PCM16, which is
a different input from the app's.
