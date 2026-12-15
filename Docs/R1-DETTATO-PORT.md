# R1 · dettato's transcriber, ported on-device — what was ported, what it measures, what it does not

> **Row:** R-07 (P-307, PAUL's lane, executed by LETO under **D-67**'s R1 solo deviation) ·
> **Status:** the Swift port is written, the parity against upstream's Python is measured, the iOS compile proof is wired ·
> **Machine-readable records:** [`r07-onnx-export.json`](../Tests/Spikes/GroundTruth/r07-onnx-export.json) · [`r07-onnx-parity.json`](../Tests/Spikes/GroundTruth/r07-onnx-parity.json) · [`r07-front-end-validation.json`](../Tests/Spikes/GroundTruth/r07-front-end-validation.json) ·
> **The code:** [`DettatoFrontEnd.swift`](../Engine/Sources/EngineCore/Transcription/DettatoFrontEnd.swift) · [`DettatoWindowing.swift`](../Engine/Sources/EngineCore/Transcription/DettatoWindowing.swift) · [`DettatoDecoder.swift`](../Engine/Sources/EngineCore/Transcription/DettatoDecoder.swift) · [`OnnxDettatoTranscriber.swift`](../Engine/DettatoKit/Sources/DettatoKit/OnnxDettatoTranscriber.swift) ·
> **The evidence scripts:** [`dettato_hcqt_reference.py`](../Tests/Spikes/dettato_hcqt_reference.py) · [`dettato_frontend_validation.py`](../Tests/Spikes/dettato_frontend_validation.py) · [`dettato_frontend_golden.py`](../Tests/Spikes/dettato_frontend_golden.py) ·
> **Predecessors:** [`Docs/R1-DETTATO-SWEEP.md`](R1-DETTATO-SWEEP.md) (R-06) · [`Docs/R1-DETTATO-ACCURACY.md`](R1-DETTATO-ACCURACY.md) (R-05)

**What this document is.** R-05 measured dettato at its own defaults, R-06
measured its best configuration. Both ran **upstream's PyTorch** on this
Linux box. The app cannot do that (D-39: CPU-first via **ONNX Runtime**, no
second runtime, no Python on device). R-07 is the port: **dettato's
transcriber running through ONNX Runtime on the app's own code**, with the
front end and the peak picker transcribed into Swift, and the parity against
the Python path measured note by note.

**The caveats, stated up front so nobody reads a number as more than it is:**

| | |
|---|---|
| **NOT an accuracy measurement** | the reference is R-02's **annotator proxy** (346 notes in the 90–130 s window), **not a hand label** — R-01 is still `BLOCKED(human-ear)` and **D-71** is open. Every recall/precision number here is a **proxy number**, labelled as such. |
| **NOT a device measurement** | the RTF and RSS below are **this box** (Linux x86 CPU, under the human's own load). Nothing here is an iPhone number and nothing here may be quoted as one. |
| **STAGE 1 ONLY** | dettato has four stages. **Only the transcriber (stage 1) is ported.** The evidence repairer (stage 2) is not; the grouper (stage 3) and the drums (stage 4) were **never downloaded** (their weights are NC — D-21.3 / D-45). |
| **PART-AGNOSTIC** | with no grouper there are no per-part tracks: every dettato note is an **unassigned** note, and the app's own voice assignment decides the part. |
| **ONE TUNABLE** | R-06 measured the **onset gate** as the only axis that moves the score. Everything else is upstream's own decoder. |
| **NO weights, NO audio in git** | the weights come from the Hugging Face Hub by URL + SHA-256; the copyrighted recording stays on this box (only its hash is recorded). |

---

## 1 · What was ported, and where each piece lives

dettato's transcriber is four things in sequence: **an HCQT front end → a
network → a windowing (a Hann-weighted average over overlapping windows) →
a peak picker**. The export splits it in the middle:

```
 16 kHz mono audio
        │
        ▼
┌─────────────────────────────────────────────────────────────────┐
│ EngineCore (portable — Foundation only, no ONNX, no Accelerate)  │
│  DettatoFrontEnd   the HCQT (9 channels × 288 bins × 10 ms)      │
│  DettatoWindowing  8 s windows every 4 s, Hann-weighted average  │
│  DettatoDecoder    upstream's decode.py, rule for rule           │
└─────────────────────────────────────────────────────────────────┘
        │  spec: float32 [1, 9, 800, 288]
        ▼
┌─────────────────────────────────────────────────────────────────┐
│ DettatoKit (Apple-only — the ONNX Runtime seam)                  │
│  OnnxDettatoTranscriber   the exported graph (69.3 MB, opset 17) │
└─────────────────────────────────────────────────────────────────┘
        │  onset/frame/offset + onset2/frame2/offset2: [1, 400, 88]
        ▼
   six head maps (logits → sigmoid) → the peak picker → notes
```

**Why the front end is not in the graph:** `torch.stft` has **no ONNX
equivalent** — the ONNX operator set has no STFT. The exported graph therefore
starts **after** the spectrogram, and the spectrogram is computed natively in
Swift (`DettatoFrontEnd.swift`), on the repo's own portable `ComplexFFT`
(Cooley–Tukey, Double, Foundation only — no vDSP, so the sibling ports reuse
the file unchanged).

**Why the decoder is not in the graph either:** it is parameter-free peak
picking over the head maps, and the port must reproduce the Python path
*exactly* — so it is transcribed, not re-implemented. It lives in EngineCore
because it is portable and needs no runtime.

**The ported algorithm, one for one with upstream** (dettato @097b0bd,
Apache-2.0):

* the front end — 16 kHz, hop 160, a 2048-point Hann STFT (centred, zero
  padded) **plus** a 512-point one, the power spectrum projected onto a
  triangular log-frequency filterbank (3 bins/semitone from 27.5 Hz), logged
  with `eps = 1e-5`, then the harmonic shifts `-36, 0, 36, 57, 72, 84, 93, 101`
  (8 channels) **plus** the extra 512-point channel = **9 channels**;
* the windowing — an 8 s window (128000 samples = 400 output frames) every
  **4 s** (R-06's measured choice: the same accuracy as every 2 s for ~47 %
  less transcriber time), the signal zero-padded by `W/2` at both ends, the
  windows' head maps averaged with `np.hanning(Fw+2)[1:-1]`;
* the peak picker — upstream's `decode.py`: the local-maximum onset (a plateau
  keeps its **first** frame), the strength-ordered NMS, the three ways a note
  ends (an offset peak, a low-frame run, the next onset on the same key), the
  sub-frame refinement, the 20 ms minimum duration, the confidence frame and
  the output order.

---

## 2 · The parity, measured (the real 40 s excerpt)

The exported graph ran under **ONNX Runtime 1.32.0 (CPU, 4 threads)** over
the **real 90–130 s excerpt** of the user's own recording (the audio itself
stays out of git; its SHA-256 is in the record), and its notes were compared
with upstream's PyTorch path through the repo's own matcher
(`scripts/groundtruth/score.py`, same MIDI, onset within ±100 ms, one-to-one).

| | PyTorch (upstream) | ONNX Runtime (CPU) |
|---|---|---|
| notes | 230 | **230** |
| time | 141.9 s | 195.3 s |
| RTF (this box) | 3.55 | **4.88** |
| setup | — | 0.86 s (session + model load) |
| peak RSS | — | 2872 MB |

* **Note parity: 230 / 230 matched, in both directions** (recall 1.0 each way).
* **Tensor parity:** the worst relative difference over the six head maps was
  **1.59e-06** (per head: onset 9.4e-07, frame 9.3e-07, offset 8.7e-07,
  onset2 1.1e-06, frame2 9.6e-07, offset2 1.59e-06). That is float32 noise,
  not a semantic difference — and the notes are identical.

**What the parity does and does not prove.** It proves the **exported graph
and the upstream network agree**, and that the Python and the ONNX paths
**decode the same maps into the same notes**. It does **not** prove the Swift
front end is right — that is §3's job — and it does **not** measure accuracy
against a human label.

**The proxy numbers (for orientation only, not an accuracy claim):** against
R-02's annotator proxy (346 notes), dettato's transcriber at R-06's
configuration reaches **recall 0.211 / precision 0.317 / F1 0.253** with
**voiced-time coverage 0.951**. Per part (proxy): BARITENOR 0.353,
BARITONE 0.370, BASS 0.271, T2 0.182, **T1 0.031** — the tenor is the part
the transcriber misses. These are proxy numbers; R-01's hand label will
re-rule them.

---

## 3 · The Swift front end is anchored to upstream's own numbers

The parity in §2 compares the **graph** with the **network**. The Swift front
end (the part that is *not* in the graph) needed its own evidence, and it got
it in two steps:

1. **A numpy mirror of the Swift** — `Tests/Spikes/dettato_hcqt_reference.py`
   is the same algorithm as `DettatoFrontEnd.swift`, in numpy.
2. **The mirror against upstream's own torch HCQT** —
   `Tests/Spikes/dettato_frontend_validation.py` imports upstream's
   `dettato/transcriber/frontend.py` (at the pin) and compares:

   | case | max \|Δ\| (log domain) | mean \|Δ\| | argmax-bin agreement |
   |---|---|---|---|
   | synthetic 1 s | 9.24e-04 | 2.42e-05 | **100 %** |
   | the real 8 s excerpt | 8.23e-05 | 6.29e-07 | **100 %** |

   (the record: `r07-front-end-validation.json`).

The golden vector the XCTest reads
(`Tests/Spikes/Fixtures/dettato_frontend_golden.json`, sha256
`69c0d434…b1f3f`, 52 546 bytes) is produced by that mirror from a
**deterministic synthetic** signal — the copyrighted audio never enters git —
and regenerates byte-identically with
`python3 -I Tests/Spikes/dettato_frontend_golden.py`. The Swift test
regenerates the same signal from the fixture's own parameters and checks the
values (within 5e-3 absolute in the log domain) and the strongest bin of every
channel in every frame.

### 3.1 · The bug this evidence caught before the Swift ever ran on a device

The first Swift framing cut the frames at `nFFT/2 + t·hop` — **a whole window
(2048 samples = 128 ms) late**. `torch.stft`'s `center=True,
pad_mode="constant"` frames start at `t·hop − nFFT/2` in the original signal's
coordinates, not at `nFFT/2 + t·hop`. A shape-only test would never have
noticed: the spectrogram had exactly the right shape and was 128 ms out of
phase. The numpy mirror caught it because the mirror had to agree with
upstream **frame for frame**.

A second, quieter class of bug was found the same way: an **empty filterbank
row** (no FFT bin inside the triangle) is still logged by upstream —
`log(0 + 1e-5) = −11.5129`, not 0. A wrong fill shows up as exactly **11.5129**
in the log domain; the Swift was already right and the *mirror* was wrong.

---

## 4 · The two things R-06 handed over, and what became of them

R-06's note named three constraints for this row: **one tunable**, **hop 4 s**,
and upstream's **two-pass gather** (`gather_hidden_2pass`, `MAX_S_1PASS = 250`).

| R-06's constraint | What R-07 did |
|---|---|
| **ONE tunable** (the onset/voice-2 gate) | kept as such: `DettatoThresholds.bestOnRealAudio` is onset/voice-2 **.05/.05**, frame .10, offset .15, low-frames 2, NMS 1. The other five gates are upstream's own decoder. `upstreamDefaults` stays available and is tested. |
| **hop 4 s** | kept: `hopFraction = 0.5` is the wrapper's default (an 8 s window every 4 s), with upstream's every-2 s still available. |
| **the two-pass gather** (`gather_hidden_2pass`, `MAX_S_1PASS = 250`; the repairer's hidden state is 3.2 MB per second of audio) | **it does not apply to this stage.** The gather belongs to upstream's **evidence path** — the features the *repairer* (stage 2) reads from the network's hidden state. The transcriber's notes come from the head maps, which the exported graph emits directly. So the port needs **no hidden-state gather at all**, and the repairer's 3.2 MB/s hidden-state cost does not arise. This is recorded in the parity record's `stage_scope`. **If the evidence repairer is ever ported, this is the constraint that returns.** |

The **per-part cleanup measurement** (R-06's other open item — its cleanup
number was only an upper bound) is now measured *after* assignment, per part,
with the **oracle** assignment (the reference proxy decides the part):

| part | assigned | kept after the per-part cleanup | lost |
|---|---|---|---|
| BARITENOR | 27 | 18 | 9 |
| BARITONE | 35 | 24 | 11 |
| BASS | 15 | 15 | 0 |
| T1 | 2 | 2 | 0 |
| T2 | 13 | 12 | 1 |
| **total** | **92** | **71** | **21** |

The part-agnostic cleanup (no assignment) keeps **93 of 230**. So the truth
lies between **71** (oracle assignment) and **93** (no assignment): the app's
real assignment is a heuristic, and its number will be inside that band. Note
what the table also says: **only 92 of the transcriber's 230 notes were
assignable to a part at all**, and the T1 lane is nearly empty (2 notes) —
which is the same finding as the proxy recall table in §2, from the other side.

---

## 5 · The licence and the NOTICE

* upstream: **github.com/kobimusic/dettato**, pin `097b0bd3061ff367e36d4f9a1b9970aa0a62ae1a`;
* **CODE: Apache-2.0** — the front end, the windowing, the peak picker and
  the training scripts are transcribed/used under that licence;
* **WEIGHTS: Apache-2.0 but TIER B per D-30/D-45** — the training audio is
  in-house and unreleased and upstream does not name the ~20 source
  soundfonts, so **the training-data provenance is not verifiable**. Recorded
  risk; human sign-off before any commercial/App Store distribution; **never
  described as "clean"**;
* the **upstream NOTICE is carried verbatim** in the repo's `NOTICE` file,
  which also states what we use, what is **not** shipped (grouper, drums; the
  repairer is not ported), and that **the model files are never in this
  repository** (fetched by URL + SHA-256);
* the in-app licenses screen (J-204) must show the same statements;
* R1 runs under **D-68 `PERSONAL_RESEARCH_STACK`** — the licences are
  deprioritised for the human's personal use, **but the NOTICE and the tier
  statement are carried anyway**, because the tier is a fact about the
  weights, not about the distribution.

---

## 6 · The CI proof (and what CI has not proven yet)

The port is compiled by the repo's own pipeline, not by hand:

* `project.yml` declares **DettatoKit** as a package and puts the
  **DettatoKit** product into the app target — so `build-ipa` compiles the
  ORT seam **for iOS** (this is the compile proof; no app code calls it yet,
  R-22 wires the bake-off);
* the `logic-tests` job runs `swift test` in `Engine/DettatoKit` — the seam's
  contract tests (head names and order, the 20 ms output frame, the window
  layout, and that a missing model fails loudly);
* the EngineCore front-end / decoder / windowing tests run in the existing
  "Run EngineCore package tests" step (Linux, no device, no model, no
  network).

**The iOS build has already earned its keep:** the first archive failed with
one real compile error in the new seam — ONNX Runtime's Swift API takes the
output names as a **`Set`**, not an array — and it is fixed. The rest of
`DettatoKit` and all of EngineCore's new files compiled clean.

**Two earlier runs of this row were cancelled by the infrastructure, not by
the code:** in both, four jobs (the logic tests, the SwiftF0, the separation
and the Silero spikes) were **cancelled while still QUEUED for a macOS
runner** — no runner was ever assigned and **no step ran** — while the other
six jobs completed normally. They are not evidence of anything about the
port; they are recorded here so the next reader does not mistake them for
red builds.

---

## 7 · What is NOT done (and who owns it)

| item | owner |
|---|---|
| **The device measurement** — RTF and RSS on the A14 floor (iPhone 12 Pro Max), the pitch model's RTF < 0.3 budget, the app's memory ceiling | **R-16** (and the M6 acceleration preflight) — nothing in this document is a device number |
| **The bake-off** — dettato as a second opinion against Basic Pitch on the same excerpt, and the union chain that lifted the recall to 0.815 under octave equivalence | **R-22** |
| **The hand label** — the numbers above are proxy numbers until the human ears the excerpt and D-71 is closed | **R-01** (blocked on the human) |
| **The app wiring** — no app code calls the transcriber yet; DettatoKit is in the app target as the compile proof | **R-22** |
| **The evidence repairer (stage 2)** — not ported; its two-pass gather and its 3.2 MB/s hidden state are the cost if it ever is | a future row, if R-22's bake-off says the repairer earns its keep |
| **CoreML** — **not attempted, and deliberately so.** The row's CoreML clause was conditional ("*if* CoreML GRUs are slow, split the graph at the GRUs"); the CPU path is the contract (D-39, D-69: the CPU fallback is **kept, never deleted**), the split-at-the-GRUs recipe (the Muskey one) is a M6 acceleration item, and no device measurement exists yet that would justify splitting the graph today. |

---

## 8 · Reproducing this

```bash
# the front end's evidence (needs numpy; the upstream checkout for the torch side)
python3 -I Tests/Spikes/dettato_frontend_validation.py \
    --dettato-src /path/to/dettato/src \
    --audio /path/to/the/real/excerpt.wav \
    --out Tests/Spikes/GroundTruth/r07-front-end-validation.json

# the golden vector the XCTest reads (numpy only, no torch, no audio)
python3 -I Tests/Spikes/dettato_frontend_golden.py

# the ONNX export and the end-to-end parity need the upstream checkout + torch:
#   scripts/models/export_dettato_onnx.py  (the graph — NEVER committed)
#   Tests/Spikes/dettato_onnx_parity.py    (the parity harness)
# the records they produce are the two r07-*.json files in Tests/Spikes/GroundTruth/
```

The exported graph (69 293 596 bytes, sha256 `cdcbd064…a3094`) and the
upstream weights **never enter git**.
