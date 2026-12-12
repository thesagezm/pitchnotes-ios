# Docs/BENCHMARKS.md — PitchNotes-iOS measured results

> **Owner:** Paul. **Version:** v1.6 (§4.1 P-202 L3 chunk-policy benchmark filled —
> D-25 protocol applied, Rule 3 escalation; §5–§6 fill at M3/M6).
> **Honesty rule (AGENTS §11 / PLAN §0):** every engine task logs measured numbers
> here; no overclaiming; CI-runner numbers are labeled as such (A14 device numbers
> come from human-assisted device runs).

## 1. Methodology (fixed v0 — do not drift without a Leto ruling)

- **RTF** = inference_time / audio_time (wall clock, single run on otherwise-idle
  machine; report the median of ≥3 runs). One CPU core pinned for pitch benchmarks
  (pitch-benchmark methodology); separation uses the ORT/thread config it ships with
  (ORT `intra_op_num_threads` 2–4 per §8, benchmarked not guessed).
- **Pitch F1@50c** = for each frame pair (est, ref): cents = 1200·log2(f_est/f_ref);
  hit iff both voiced AND |cents| < 50; F1 over hits vs voiced-ref/voiced-est sets
  (pitch-benchmark definition; raw-pitch accuracy variants RPA/RCA reported alongside).
- **Voicing** = hz > 0 (contract V11 semantics: 0.0 = unvoiced).
- **SDR / NSDR** (separation, M2+): mir_eval/museval definitions; NSDR vs the input
  mixture as reference for vocals/instrumental.
- **Note metrics** (M3+): onset/offset F1 @50 ms; part-aware macro F1 (PawCT-style,
  @50 ms) — reported WITHOUT overclaim (published SOTA ≈ 0.225 real).
- **RSS** = peak resident set size via task_info/RSS APIs on device, `/usr/bin/time -l`
  or equivalent on runners; thermal state (`ProcessInfo.thermalState`) logged alongside.
- **Latency** = mic capture → PitchFrame emitted (loopback measured, J-403 hook).
- **Parity (D-24/C-7, P-208):** Swift/ORT outputs vs committed Python reference tensors (Tests/Spikes/ReferenceTensors/, C-7 sidecars) on committed fixtures; pass = every element within abs 1e-3 OR rel 1e-4 of the reference; model+fixture sha256 binding asserted before comparison. Tolerance changes need a recorded ruling (never tightened silently).
- **Environment rows:** every result cites {runner/device, OS, build sha, model sha256}.
- Fixtures for repeatable runs: `Tests/Spikes/Fixtures/` (synthetic, seeded,
  byte-identical — P-001); real SDA songs local-only, results reported but audio
  never committed.

## 2. Targets (from PLAN §0 — ratification source)

| Metric | Target | Source of truth |
|---|---|---|
| Live monophonic pitch F1@50c (synthetic clean) | ≥ 0.75 | SwiftF0 0.781 / RMVPE 0.768 (pitch-benchmark) |
| Live pitch RTF on A14 | < 0.3 | SwiftF0 179.6× RT / NanoPitch RTF 0.1–0.3 WASM |
| Live feedback latency | < 100 ms | NanoPitch causal (0 lookahead); SwiftF0 176 ms grading-only |
| Separation SDR (vocals, synthetic) | ≥ 8 dB | htdemucs ~9.2; windowed-roformer 11.17 (MUSDB) |
| Per-part NSDR (real acapella, post-v1) | 4–14 dB by part | ACappellaSet S4.05/A4.41/T7.91/B10.50; jaCappella MRDLA |
| Part-aware note F1 (real, heuristic) | 0.2–0.4 honest | PawCT 0.225 macro @50 ms = published SOTA |
| Peak RSS during separation | < 1.5 GB | A14 6 GB jetsam ~3 GB |
| Core model bundle | < 200 MB | demucs fp16 81 + SwiftF0 ~0.06 + NanoPitch ~1.3 + basic-pitch ~2 + silero ~2 MB |

## 3. Results — live pitch (M1: P-101/P-102/P-105/P-106)

*Empty — fills at M1. Columns: engine | fixture | F1@50c | RPA | RTF (1 core) |
RSS | env {runner/device, sha}.*

| Engine | Fixture | F1@50c | RPA | RTF | RSS | Env |
|---|---|---|---|---|---|---|
| swiftf0 (pinned 6385e8c2…, 1 thread) | sweep_46_2100Hz_16k | **0.764** (prec 1.000, RCA 0.618; \|cents\| med 7.39 / p95 17.41 < 20 AC — F1 gap = pure-sine confidence gating, note ¹) | 0.618 | 0.0156 (4 s audio, med-5) | n/m (dev box) | Linux x86_64, Pop!_OS 24.04, py3.12 + ort 1.32.0, paul @291b084, 2026-11-21 (F1 @ P-106 harness) |
| swiftf0 (2 threads) | sweep | 0.764 (byte-equal output — determinism) | 0.618 | 0.0098 | n/m | same env |
| swiftf0 (4 threads) | sweep | 0.764 | 0.618 | 0.0089 | n/m | same env |
| swiftf0 | synthetic_voice_16k (±15c vibrato melody) | **0.986** (prec 0.986, RCA 0.986; \|cents\| med 3.06 / p95 9.35; 281/281 truth-voiced frames voiced) | 0.986 | — | — | same env |
| swiftf0 | silence_16k | n/a — all frames gated (conf→0, hz→0); empty voiced sets | — | — | — | same env |
| silero-vad (pinned 1a153a22…, 1 thread) | silence_16k | gated: max prob 0.009 | — | 0.23 ms / 32 ms chunk (med-500, p95 0.90 ms; budget <1 ms) | n/m | same env |
| silero-vad | synthetic_voice_16k | detected: max 0.961 (margin 0.952 over silence) | — | — | — | same env |
| silero-vad | noise_burst / click_track | correctly NON-speech: max 0.125 / 0.015 (speech-VAD semantics — M0 mock asserted energy-VAD) | — | — | — | same env |
| ribbon Swift MPM (RibbonEngine, P-102/P-105 live source) | 220 Hz sine 20 s, 640-sample (40 ms) pushes | n/a — tone acc ±10 c mid-frames (LivePitchFacadeTests) | — | **0.093 best-of-3 −O** (per-40 ms-chunk 3.7–4.0 ms; budget < 0.1 PLAN M1; est. 0.02–0.03 was optimistic — direct-NSDF Swift inner loop is scalar, no SIMD) | n/m (dev box) | Linux x86_64, Pop!_OS 24.04, swiftc 6.0.3 -O, paul @b2868ce+facade, 2026-11-21 |
| ribbon Swift MPM (RibbonEngine) | synthetic_voice_16k (P-106 bench) | **0.982** (prec 0.982, RCA 0.982; \|cents\| med 1.63 / p95 2.67; 280/281 truth-voiced) | 0.982 | — | n/m | same env (Tests/Spikes/bench_f1.py, window-center truth) |
| ribbon Swift MPM (RibbonEngine) | sweep_46_2100Hz_16k (P-106 bench) | **0.925** (prec 1.000; \|cents\| med 0.20 / p95 0.96 — direct NSDF, no circular-acorr leakage: beats the vendored FFT path on the chirp) | 0.861 (69 unvoiced ≈ the sweep's 1.15 s below the 80 Hz MPM floor — expected, not an error mode) | — | n/m | same env |
| ribbon vendored C++ sevagh (CI spike, app bind via X-009) | synthetic_voice / sweep / clicks | voice **0.977** (prec 0.979, RCA 0.975; \|cents\| med 1.32 / p95 5.80); sweep@1024 **0.896** (prec 0.972; med 5.86 / p95 42.47 — windowed-chirp lag + circular-acorr leakage, vendor note); sweep@2048 p95 19.4 | voice 0.975 / sweep@1024 0.831 | 0.0014 (≪ 0.1; ~66× faster than the Swift MPM — validates X-009 app-side vendor compile as the shipping hot path; Swift path = portable tests + facade semantics) | n/m | same env (Tests/Spikes/ribbon_real.py + bench_f1.py) |

¹ **swiftf0 × pure-sine sweep — F1 0.764 is confidence gating, not pitch error.** The
sweep fixture is a bare sine; when SwiftF0 voices a frame it is correct (precision
1.000, |cents| med 7.39). It voices 309/500 frames: voiced fraction 0.97 above
1 kHz, 0.70 in 100–1000 Hz, 0.03 below 100 Hz — the model (trained on real vocal
audio) is under-confident on harmonic-free tones, most of all in the sub-100 Hz
tail. The harmonic-rich synthetic_voice fixture voices 281/281 (F1 0.986). AC
carrier: F1 ≥ 0.75 holds on BOTH synthetic-clean fixtures (0.764 / 0.986).
RCA == RPA on every row: zero octave errors on clean synthetic. Regenerate:
`~/.venvs/pitchnotes/bin/python -I Tests/Spikes/bench_f1.py --assert`
(see Tests/Spikes/README.md §bench; report artifact
Tests/Spikes/bench_report_v1.json; CI job = X-012, non-blocking).

**CI-runner + A14 numbers: PENDING** — parked on the X-008/X-007-healed CI (first
green run on the fixed build.yml will add the macOS runner row via the swiftf0/
silero spike logs; A14 device numbers via Jess's debug screen J-103 at the M1
device demo). RTF method per §1 (median of 5; pitch bench pinned to 1 core
on-device via ORT session `intra_op_num_threads`, thread scaling 1→2→4 logged).
RSS measurement arrives with P-104 (device) — dev-box RSS not meaningful for the
A14 budget and is not faked.

## 4. Results — separation (M2: P-201/P-202/P-206)

*Columns: engine/model | fixture | SDR vocals | NSDR | chunk config | wall time
(4-min synth) | peak RSS | thermal | env. P-201 spike harness:
`Tests/Spikes/run_spike.py --spike separation` (demucs_real.py) — finite (S3),
**instrumental** non-silent (S4 — honest gate: the mix44k fixture is PURE
SYNTHETIC TONES and htdemucs routes that energy to OTHER, so vocals RMS
≈ −70 dB is correct semantic classification, NOT silence-defect; per-stem RMS
is logged for humans and the vocal-presence gate moves to real-audio fixtures
at P-205), shape (S5), byte-identical runs (S6), RSS < per-OS spike sanity
bound (S8 — Linux 2.0 GB / macOS-runner 3.75 GB sanity ceiling; AGENTS §8
1.5 GB stays the DEVICE target, measured on A14 at P-603);
reconstruction-SDR (mix vs vocals+instrumental) logged non-gated — demucs
sources do not sum exactly to the mix, so it is a sanity signal, not a quality
claim. Real SDR/NSDR vs known-truth stems fills when a truth-bearing fixture
lands (X-311 synthetic SATB prep for M3). Weights identity: htdemucs fp16
ggml 83,994,361 B, sha256 anchor 72b17c42…df0064 (D-32.6 FALLBACK Retrobear,
TIER B per D-30), load ~0.3–0.65 s, 533 tensors / 80.08 MB fp32-decoded.*

| Engine | Fixture | SDR | NSDR | Chunk | Time | RSS | Thermal | Env |
|---|---|---|---|---|---|---|---|---|
| demucs.cpp htdemucs fp16 ggml (stock serial, pristine intake vendor) | mix44k_short.wav 2.5 s (44.1 kHz mono→stereo, 1 zero-padded 7.8 s segment) | recon-SDR 38.28 dB | n/m (no truth stems on fixture) | vendor 7.8 s @ 0.25 | RTF 45.24 | 1.59–1.63 GB (§8 note: 1.5 GB = DEVICE target, P-603) | n/m (CI/dev) | Linux dev box g++ 13.3 -O2, 1 thread; runner sha @2923a9a; first real-weights run 2026-11-22 |
| demucs.cpp htdemucs + threading patch (env=1 → serial path, byte-identical to stock) | same | recon-SDR 38.28 dB | n/m | same | RTF 38.07 | 1623 MB | n/m | Linux dev box, clang++/g++ -O2 (patched scratch copy == origin/leto @d007780, diff-verified); same-session baseline for the rows below — 45.24 → 38.07 across sessions ≈ serial run-to-run variance (~16%), no patch delta on the serial path |
| demucs.cpp htdemucs + patch (DEMUCSCPP_NUM_THREADS=2 → freq∥time pairs) | same | recon-SDR 38.28 dB | n/m | same | RTF 40.52 | 1590 MB | n/m | **stems BYTE-IDENTICAL to serial** (sha256, 4/4 stems — patch safety argument holds); NO speedup vs serial (40.52 vs 38.07) |
| demucs.cpp htdemucs + patch (4 threads → capped to pairs) | same | recon-SDR 38.28 dB | n/m | same | RTF 34.50 | 1617 MB | n/m | **stems BYTE-IDENTICAL to serial**; −9% vs same-session serial — within the ±8–16% run-to-run variance band, NOT a reliable speedup |
| CI-runner row (macOS, separation-spike real path, 1 thread) | mix44k_short.wav | recon-SDR 38.48 dB; S3/S4/S5/S6 ALL PASSED incl. cross-run byte-identity (first green real-path run 45024720426, 1m35s) | n/m | vendor 7.8 s | **RTF 10.196** (M1-class runner ≈ 3.7× the Linux dev box; per-segment ≈ 10.2 × 2.5/7.8 ≈ 3.3 long-form, derived) | 3206 MB normalized < 3.75 GB darwin runner sanity bound (RSS unit fix proven on runner) | n/m | macOS runner, Xcode clang++; A14 number at P-603 |

### 4.1 P-202 L3 — D-25 chunk-policy benchmark (30 s synthetic mix, 3 paired repeats)

**What this measures (D-25, applied as written — no re-litigation).** Three arms,
ONE fixture, ONE weights file, ONE runner class, **paired** repeats (the same
repeat index of every arm shares the same input file), median + spread:
`reference` = the whole-song vendor path, `muskeyRecipe` = 4.5 s window / 1.0 s
overlap / linear crossfade (Muskey's shipping recipe, ideas only — AGENTS §9
study-only), `planDefault` = 8.0 s / 2.0 s (our §8 5–10 s plan).
Harness: `Tests/Spikes/demucs_chunk_bench.py` (+ `Tests/Spikes/demucs_runner.cpp`
chunked mode); report artifact `Tests/Spikes/.demucs-build/chunk_bench_report_l3_30s.json`
(gitignored), table `chunk_bench_table_l3_30s.md`.
Fixture `bench_mix_30s.wav` (30.0 s, deterministic music-shaped synthetic mix,
generated by the harness — **not committed**, >1 MB policy). Weights: htdemucs
fp16 ggml, sha256 `72b17c42…df0064` (D-32.6 FALLBACK Retrobear, **Tier B per
D-30** — human sign-off before any commercial distribution). Vendor threads: 1
(stock serial path — the §4 rows above use the same setting).

| Engine | Fixture | SDR | NSDR | Chunk | Time | RSS | Thermal | Env |
|---|---|---|---|---|---|---|---|---|
| demucs.cpp htdemucs fp16 ggml — **whole-song REFERENCE** | bench_mix_30s.wav (30.0 s) | n/m — the reference IS the baseline (no truth stems; its SDR against itself is not a quality number) | n/m | whole-song: 1 external window / 6 vendor segments | wall **692.2 s** (665.1–825.1); **RTF 23.07** (22.17–27.50) | **1829 MB** (1781–1885) | n/m (Linux dev box — no thermal API) | Linux x86_64 dev box, g++ -O2, 1 vendor thread, htdemucs fp16 ggml sha 72b17c42…df0064, paul @9e28910, 2026-11-23 |
| demucs.cpp htdemucs fp16 ggml — **muskeyRecipe arm** | bench_mix_30s.wav (30.0 s) | vocals 1.11 dB (⚠ not meaningful on this fixture — see note ²); **instrumental 8.07 dB**; **all-sources 1.63 dB** | all-sources **−21.28 dB** (vs the same-repeat reference reconstruction) | 4.5 s / 1.0 s crossfade → 9 external windows / 9 vendor segments | wall **1048.2 s** (995.8–1101.5); **RTF 34.94** (33.19–36.72) | **1767 MB** (1738–1785) | n/m | same env / same fixture / same weights / same repeat pairing |
| demucs.cpp htdemucs fp16 ggml — **planDefault arm** | bench_mix_30s.wav (30.0 s) | vocals 5.06 dB (⚠ same caveat ²); **instrumental 12.11 dB**; **all-sources 6.39 dB** | all-sources **−16.51 dB** (vs the same-repeat reference reconstruction) | 8.0 s / 2.0 s crossfade → 5 external windows / 10 vendor segments | wall **1298.5 s** (1215.9–1312.0); **RTF 43.28** (40.53–43.73) | **1778 MB** (1740–1788) | n/m | same env / same fixture / same weights / same repeat pairing |

² **The vocals-stem SDR is NOT a meaningful metric on this synthetic fixture.**
htdemucs routes the fixture's tone energy to **OTHER**, so the vocals stem sits
at ≈ −70 dB (near-silent) and the SDR of two near-silent signals is noise: the
muskey arm reads 1.11 dB while the composed-instrumental and all-sources SDRs
read 8.07 / 1.63 dB. **The all-sources and instrumental SDRs are the primary
quality numbers here**; the vocals column is reported, not hidden, and it is
not a claim about vocal separation quality. Real-vocals SDR lands with a
truth-bearing fixture (X-311 synthetic SATB prep, M3) — not from this row.

**D-25 PROTOCOL APPLIED AS WRITTEN — the outcome is Rule 3 (ESCALATION).**

- **Rule 1 (muskey within 1.0 dB SDR of plan AND RTF ≤ 1.25× plan AND peak RSS
  not higher ⇒ muskeyRecipe):** **FAILS on the SDR gate.** muskey's all-sources
  SDR is **4.76 dB behind** plan's (1.63 vs 6.39 dB; instrumental 4.04 dB
  behind: 8.07 vs 12.11 dB). Its other two gates pass (RTF 34.94 ≤ 1.25 × 43.28
  = 54.10; RSS 1767 ≤ 1778 MB), but the SDR gate is decisive — Rule 1 does not
  apply, so **no §8 window deviation is recorded** (muskey's 4.5 s window is
  outside §8's 5–10 s range and would have needed D-25's explicit deviation note).
- **Rule 2 (plan wins quality ≥ 1.0 dB OR memory, AND both stay in budget ⇒
  planDefault):** the plan arm **does** win quality (4.76 dB all-sources) — but
  the "both stay in budget" precondition **FAILS**: the §8 device budgets are
  RTF ≤ 2× song length and peak RSS < 1.5 GB, and **neither arm meets either
  one on this box** (RTF 34.94 / 43.28 against a budget of 2.0 — the whole-song
  REFERENCE itself is 23.07; RSS 1767 / 1778 MB against a budget of 1500 MB).
  Rule 2 therefore does not apply.
- **Rule 3 (NEITHER arm meets the RTF/RSS budgets ⇒ escalate to Leto WITH the
  numbers; reversible option = the better-quality arm at planDefault,
  flagged):** **TRIGGERED.** The numbers are the three rows above. **The
  reversible option, while Leto rules, is `planDefault`** (the better-quality
  arm, and the §8-native 5–10 s window) — **flagged**, not silently shipped.
  Escalated to Leto in QUEUE.md's P-202 row + LOG (2026-11-23, Paul).
- **Rule 4 (genuine tie ⇒ planDefault):** not applicable — the arms are 4.76 dB
  apart in SDR and 23.9 % apart in RTF.

**What the numbers say (honest reading, no spin):**
1. **Chunking LOSES on RTF, and that is structural, not incidental.** The vendor
   pads EVERY external window to a full internal 7.8 s segment, so a 4.5 s
   window costs 7.8 s of vendor compute (9 windows × 1 vendor segment each) and
   an 8 s window costs 15.6 s (5 windows → 10 vendor segments). The measured
   RTF ordering is exactly that cost model: reference 23.07 < muskey 34.94 <
   plan 43.28.
2. **Chunking buys essentially NOTHING in peak RSS at this length.** The peak
   is the vendor's per-segment working set (~1.7 GB), not our windowing: plan
   −2.8 %, muskey −3.4 % vs the reference. The memory case for chunking is
   therefore NOT "lower peak RSS" — it is (a) bounding the SWIFT-side
   accumulation of blended stems, and (b) bounding what a single vendor call
   must hold, at the cost of RTF. The 240 s run (L4(a), below) quantifies (a):
   the Swift driver accumulates the blended output for the whole song in memory
   (`ChunkedSeparationDriver.acc`), so **RSS grows with song length even with
   chunking** — a real finding for the streaming "decode→process→write" target
   in P-202's own task line.
3. **The quality gap is the one number that argues for the §8-native plan.**
   planDefault's 8 s / 2 s windowing is 4.76 dB better on all-sources SDR and
   4.04 dB better on instrumental SDR than muskey's 4.5 s / 1 s recipe, at a
   23.9 % RTF premium.
4. **These are NOT device numbers.** The budgets are A14 budgets; this is a
   Linux dev box, 1 vendor thread, and the §4 runner row above measures the
   macOS CI runner at ≈ 3.7× the dev box. Even at that factor the derived
   long-form RTFs would be ≈ 6.2 (reference) / 9.4 (muskey) / **11.7 (plan)**
   — all still far above the 2.0 budget. Derived, not measured. The **A14
   numbers are P-603** (device demo) and are NOT yet in.
5. **Mirror honesty (C++ vs Swift).** The benchmark harness runs the C++
   `demucs_runner` in chunked mode, which **mirrors** the Swift
   `ChunkedSeparationDriver`'s window plan and linear crossfade (the Swift
   blend math is separately unit-proven in EngineCore — 187/187 Linux green).
   The C++ mirror is NOT the shipping Swift path, and the two differ in one
   memory-relevant respect (the C++ mirror accumulates all four source stems
   for the whole song in RAM; the Swift driver accumulates the two blended
   output stems). The Swift blend/crossfade semantics are the unit-proven
   ones; the wall/RTF/RSS figures below are the mirror's.

**Threading benchmark verdict (D-25/P-603 input — honest):** the freq∥time
pair patch is BIT-SAFE (byte-identical stems at 1/2/4 threads, dev box AND
macOS runner) but delivers NO reliable speedup on this dev box: pairs wall =
max(freq-chain, time-chain), the time chain dominates, and the deliberately
serial per-source mask/ISTFT section carries a large share of the cost. The
34.5–40.5 RTF spread across thread counts is within observed serial variance
(45.24 → 38.07 across sessions). KEEP the patch (harmless, plausibly more
useful on A14's 2P+4E heterogeneous cores — verify at P-603) but do NOT count
on it as the device lever; the levers for the ≤2× song-length target are the
D-25 chunk-policy benchmark (Muskey 4.5 s/1 s/crossfade vs 5–10 s) and §8
quality-mode pacing. Long-form honesty note: the spike RTF pays a FULL
zero-padded 7.8 s segment for 2.5 s of audio (≈ 95 s compute ÷ 2.5 s = 38);
per-segment cost ÷ 7.8 s ≈ **RTF ~12–13 for long-form songs (derived
estimate, not measured)** — still ≫ 1× ⇒ offline quality mode remains the
only sane device path; real-song rows land at P-202.

**Threading patch note (D-32.4):** vendored src has ZERO OpenMP pragmas
(re-verified on the scratch extraction — 8/8 compile without -fopenmp). The
patch pairs the independent freq/time encoder+decoder chains (disjoint
buffers ⇒ bit-identical output, asserted); the per-source mask/ISTFT section
stays serial (shared stft_buf mutation — deferred by design). X-202 DONE:
applied to vendor/ @d007780 (Leto, + patches.log) with one ternary correction
— `apply_demucs_threading.py` mirrors it byte-for-byte (diff-verified vs
origin/leto). Device target: ≤ 2× song length (stretch ≤ 1×) — A14 rows land
at P-603 device runs.

### 4.2 P-202 L4(a) — the 4-minute no-OOM run (240 s planDefault arm)

**What this measures (P-202's ac leg: "4-min synthetic processes without OOM").**
One arm — the **planDefault** policy (8.0 s window / 2.0 s overlap / linear
crossfade), i.e. the Rule-3 reversible option — on a **240.0 s** deterministic
music-shaped synthetic mix, so the song is **8× the L3 fixture's 30 s**. The
question is narrow and it is the memory one: **does the peak RSS stay inside
the Linux 2.0 GB spike sanity bound while the song grows 8×?** (the D-25
quality comparison stays in the 30 s L3 rows — the reference outputs for that
length were deliberately moved aside, so no mismatched-length SDR could be
computed; the SDR/NSDR cells here read n/a honestly rather than n/m-by-mistake).
Harness: `Tests/Spikes/demucs_chunk_bench.py --seconds 240 --repeats 1 --arms
planDefault` (+ the `demucs_runner` chunked mirror); report artifact
`Tests/Spikes/.demucs-build/chunk_bench_report_l4a_240s.json` (gitignored),
table `chunk_bench_table_l4a_240s.md`. Fixture `bench_mix_240s.wav` (240.0 s —
**not committed**, >1 MB policy). Weights: htdemucs fp16 ggml, sha256
`72b17c42…df0064` (D-32.6 FALLBACK Retrobear, **Tier B per D-30**). Vendor
threads: 1 (the same setting as §4/§4.1). Model load: 0.893 s.

| Engine | Fixture | SDR | NSDR | Chunk | Time | RSS | Thermal | Env |
|---|---|---|---|---|---|---|---|---|
| demucs.cpp htdemucs fp16 ggml — **planDefault arm, 240 s (L4(a))** | bench_mix_240s.wav (240.0 s) | n/a — the 30 s reference outputs were moved aside, so no mismatched-length comparison was possible (the paired quality comparison lives in the §4.1 L3 rows) | n/a | 8.0 s / 2.0 s crossfade → **40 external windows / 80 vendor segments** | wall **8717.6 s** (2 h 25 min 18 s); **RTF 36.32** | **1805 MB** (1 848 088 KB) | n/m (Linux dev box — no thermal API) | Linux x86_64 dev box, g++ -O2, 1 vendor thread, htdemucs fp16 ggml sha 72b17c42…df0064, paul @b01cd9e, 2026-11-23 |

**THE VERDICT — the ac is MET: peak RSS stays under the Linux 2.0 GB spike
bound while the song grows 8×.**

| | 30 s (L3, §4.1 planDefault) | 240 s (L4(a), this row) | Δ |
|---|---|---|---|
| song length | 30.0 s | 240.0 s | **8×** |
| external windows | 5 | 40 | 8× |
| vendor segments | 10 | 80 | 8× |
| **peak RSS** | **1778 MB** (median of 3; 1740–1788) | **1805 MB** (1 repeat) | **+27 MB (+1.5 %)** |
| RTF | 43.28 (40.53–43.73) | 36.32 | −16 % (better, see below) |
| wall | 1298.5 s | 8717.6 s | 6.7× |

- **The peak does NOT scale with song length on this path.** Eight times the
  audio cost **+27 MB (+1.5 %)**, not 8× the memory: the peak is the vendor's
  per-segment working set (~1.7–1.8 GB), which is the same for every window,
  while the whole-song accumulation (the C++ mirror keeps the blended stems in
  RAM; the Swift driver keeps the two blended output stems) is a small
  additive term on top of it. **1805 MB < the Linux 2.0 GB spike sanity bound**
  ⇒ the 4-minute synthetic processed without OOM, with ~195 MB of headroom.
- **RTF improved with length (36.32 vs 43.28), and the cost model says why:**
  the vendor pads every external window to full internal 7.8 s segments, so a
  SHORT song pays proportionally more padding (a 30 s fixture = 5 windows, each
  costing 2 segments; the tail + the first window's padding are a big fraction
  of 30 s). At 240 s the same fixed overhead is amortised over 8× more audio.
  The 30 s number is therefore the PESSIMISTIC end of the range and the 240 s
  number the optimistic one — the long-form RTF is the one that matters for a
  real song, and it is still **36× the audio duration**, i.e. **far above §8's
  ≤ 2× song-length device budget** (unchanged by this run; the A14 numbers are
  P-603).
- **Honest scope of the row:** it is a **Linux dev-box** measurement of the
  **C++ MIRROR** of the Swift driver's window plan (the Swift blend math is
  separately unit-proven in EngineCore), **1 vendor thread**, **1 repeat** (the
  L3 rows carry the median-of-3 spread; this row is a single long run), and a
  synthetic fixture. It says nothing about the A14, the device RAM budget
  (§8's 1.5 GB is the DEVICE target — P-603), or real-music quality.
- **THE STREAMING FOLLOW-UP (RESOLVED by P-209 — the Swift-side term is
  gone; the C++ MIRROR still accumulates, which is what this row measures):**
  the Swift driver used to ACCUMULATE the blended stems for the whole song in
  memory (`ChunkedSeparationDriver.acc`), while P-202's own task line says
  "streaming decode→process→write". This row shows the accumulation is NOT the
  peak driver on the mirror (the vendor's working set is), but it was still a
  term that grew with song length. **P-209 removed it from the SHIPPING Swift
  path:** the driver now blends into a pending buffer bounded by ONE window and
  writes each window's blended stems to disk as they are finalised, and the
  staged mix is read window-by-window from disk (so the separation stage holds
  no O(song) buffer at all). The streamed output is asserted **BIT-IDENTICAL** to
  the old accumulate path (Linux test, same fixture + mock SegmentEngine) and
  the C-8 discipline is kept (cancel/failure aborts the sinks — no partial stem
  file). **The numbers in THIS ROW are unchanged** — they measure the C++ mirror
  harness, which still accumulates in RAM; the Swift-side saving is a CODE
  change, and the A14 device peak-RSS number remains **P-603's job** (the
  decode stage still holds the decoded song once — the decoder's own buffer).

## 5. Results — note tracking (M3)

**TWO FAMILIES, NEVER BLENDED (PLAN P-306 / AGENTS §11):** the **part-AGNOSTIC**
family asks *"did the system find the right PITCH and the right note EVENTS?"* —
the part is never consulted. The **part-AWARE** family asks *"was the right PART
assigned?"* — it is only meaningful where the truth names a part. They are
reported **separately** below and in **§5.3**, and no row mixes them.
**Real-fixture results remain outstanding** (§5.3's honest-limits block); the
numbers here are **synthetic**, with the truth known by construction.


| Stage | Fixture | Onset F1 @50 ms (part-AGNOSTIC) | Part-aware macro F1 (SEPARATE family) | Multi-f0 P/R/F1 (part-AGNOSTIC) | RTF | Env |
|---|---|---|---|---|---|---|
| P-302 salience + P-306 metrics | `satb5_22050` (frozen chord) | **1.000** (offset **1.000**) | **1.000** (macro part accuracy **1.000**) | 0.843 / 1.000 / **0.915** | n/a | metrics recomputed by the `bench-v2` CI job from the committed artifacts (no inference in that job); the artifacts were produced by the REAL models in the spike runs |
| P-302 salience + P-306 metrics | `satb5_prog_22050` (moving progression) | **0.974** (offset **0.947**) | **0.989** (macro part accuracy **0.989**) | 0.868 / 0.995 / **0.927** | n/a | same |

**READ THE TWO ROWS WITH THE TWO FAMILIES APART.** The **part-agnostic** row
says the engine found the right pitches and note events; the **part-aware**
column says the right *part* was assigned. The part-aware numbers are
**synthetic** numbers — §5.3 reports the STEADY-vs-TRANSITION split, and the
transition figure is the honest one.

### 5.1 P-301 — the basic-pitch note track on the synthetic fixtures

**WHAT THIS IS:** the note-timing accuracy of the vendored basicpitch.cpp
pipeline on the two committed synthetic fixtures, **side by side for the RAW
decode and the ENGINE OUTPUT** (the corrected frame → seconds mapping + the
release trim), plus the inference cost. It is a TIMING result on SYNTHETIC
audio at the model's native rate (22.05 kHz mono): it is **not** a real-choir
accuracy claim — the part-aware macro F1 table (real fixtures) is P-306's job.

**THE METHOD (the P-301 acceptance criterion):** every note in the committed
SYNTHESIS truth sidecar (`Tests/Spikes/Fixtures/bp_*_truth.json`, re-derived by
`scripts/fixtures/gen.py --check`) must be detected **with the exact MIDI**,
and both its onset and its offset must be within **50 ms**. The match is
one-to-one (a detected event may satisfy one truth note only).

**THE FIXTURES:** `bp_mono_22050` (5 s, C3–E3–G3–E3–C3, 0.9 s notes, 0.1 s gaps,
5 truth notes) and `bp_poly_22050` (8 s, C–F–G–C chords, 4 voices per chord,
1.9 s chords every 2 s, 16 truth notes). 21 truth notes in total.

| Stage | Fixture | Truth notes matched | Onset worst \|err\| | Offset worst \|err\| | Offset median \|err\| | Over the 50 ms budget | RTF | Peak RSS | Env |
|---|---|---|---|---|---|---|---|---|---|
| RAW decode (the vendor's events, corrected mapping, NO trim) | bp_mono_22050 | 5/5 | 11.6 ms | **55.1 ms** | 42.0 ms | **1 note** | 0.029–0.033 | ~67 MB | Linux dev box, ORT 1.32.0 wheel, model load included |
| **ENGINE OUTPUT (the release trim applied)** | bp_mono_22050 | 5/5 | 11.6 ms | **31.9 ms** | 18.7 ms | **0** | 0.029–0.033 | ~67 MB | Linux dev box, ORT 1.32.0 wheel |
| RAW decode | bp_poly_22050 | 16/16 | 11.6 ms | **100.0 ms** | 24.5 ms | **2 notes** | 0.022–0.024 | ~75–78 MB | Linux dev box, ORT 1.32.0 wheel |
| **ENGINE OUTPUT (the release trim applied)** | bp_poly_22050 | 16/16 | 11.6 ms | **39.3 ms** | 7.1 ms | **0** | 0.022–0.024 | ~75–78 MB | Linux dev box, ORT 1.32.0 wheel |

**READ THE TWO ROWS TOGETHER — that is the whole point of the trim.** The RAW
decode's offsets are late by +28.8 … +55.1 ms on the mono fixture and
+18.7 … +100.0 ms on the poly fixture (**3 notes over the 50 ms budget**); the
trimmed engine output brings every one of the 21 truth notes inside it, with a
worst case of 39.3 ms (the poly E3s, midi 52 — the model releases ~39 ms
EARLY there, while on the mono fixture's last note it releases ~32 ms LATE —
the model's own release estimate is the accuracy floor, not the trim).

**THE ONSET IS FRAME-QUANTISED:** the worst onset error is 11.6 ms on both
fixtures, which is exactly ONE model frame (256 samples @ 22.05 kHz). The onset
comes from the vendor's peak-pick and is not affected by the trim.

**THE TRIM RULE AND ITS EVIDENCE (the tuning constant's provenance):** the
release level is **0.60 × the note's own median sustain energy**, and the note
is cut at the **START of the LAST contiguous dip** below it (see ENGINE.md
§1.5). ~1 200 candidate rules were swept against ALL 21 truth notes; the
shipped rule is **at the family's floor** (39.3 ms worst offset) and **0.65 /
0.70 FAIL** (one note at 50.9 ms). The 50 ms budget was **not** loosened to fit
a rule. Reproducible: `python3 -I Tests/Spikes/basicpitch_trim_sweep.py`.

**THE DRIFT FINDING (why the naive frame mapping is wrong):** the vendored
`unwrap_output` concatenates the frames chunk-major while each chunk advances
by only `hop` samples, so the frame grid drifts **−188 samples (−8.5 ms) per
chunk ≈ 5.2 ms per second of audio**. On the 8 s poly fixture the naive
`frame * 256 / 22050` mapping puts the last chord's onsets **+37 ms late**; on a
4-minute song it would be **~1.25 s late**. The chunk-aware mapping drops the
measured onset error to 0 / +11.6 ms. **The corruption proof measures the
naive mapping at a worst offset of 52.8 ms** on the poly fixture — over the
budget — so the 50 ms gate does catch it (and the unit checks catch it too).

**THE PARITY (C-7):** the vendored C++ pipeline's three tensors and its note
events match an **independent Python ONNX Runtime reference** within the C-7
tolerance (abs 1e-3 OR rel 1e-4) — measured **0.000e+00** on every tensor of
both fixtures. The gate is **non-vacuous**: the corruption proof
(`Tests/Spikes/basicpitch_corruption_proof.py`) corrupts the C++ side in a
scratch copy and shows the parity comparison rejecting it
(52 843/60 544 elements outside tolerance, worst 7.5e-01) — and that the
truth gate alone would NOT have seen that corruption (the timing was
identical), which is exactly why the cross-implementation parity exists.

**HONEST LIMITS:**

- **3 SPURIOUS events** on the poly fixture: **midi 31 (G1, 49 Hz)** under the
  G2 bass note, at amplitude ≈ 0.36–0.40 — below the 0.5 CONFIRMED band; the
  app's part-range filter drops them. Logged, not hidden.
- **THE CONFIDENCE IS NOT A PROBABILITY** — the engine's note strength, clamped,
  never rescaled.
- **THESE RTF/RSS NUMBERS ARE DEV-BOX / RUNNER NUMBERS, NEVER DEVICE CLAIMS.**
  §8's 1.5 GB and the RTF targets are measured on an A14 at **P-603**. The
  macOS CI numbers (the shipped ORT configuration) land in the P-301 row + the
  QUEUE LOG when the run completes.
- **THE WEIGHTS BEHIND THESE NUMBERS ARE TIER C (D-46) — STUDY-ONLY FOR
  COMMERCIAL DISTRIBUTION.** The `nmp.onnx` weights inherit NC training data
  (MAESTRO + MedleyDB-pitch = CC BY-NC-SA 4.0; iKala = an academic-only,
  no-profit EULA), so D-46 superseded D-42's "Tier B": the vendored **code**
  (Apache-2.0/MIT) is unaffected and ship-safe, but the **weights** may not
  ship in a commercial / App Store build, and no human sign-off can promote
  them. **The M3 code path and sideloading are unaffected.** These numbers
  describe the ENGINE's timing behaviour, not a shippable-for-sale model.

### 5.2 P-305 — the SwiftF0 ↔ basic-pitch cross-check (the disagreement metric)

**WHAT THIS IS:** two **independent** estimators of the same audio, compared
against each other, so the engine can say how much they agree. SwiftF0
(lars76/swift-f0, MIT) is a **monophonic** neural pitch tracker — "what single
pitch is loudest here". basic-pitch (sevagh/basicpitch.cpp) is a **polyphonic**
transcriber — "which notes are sounding". The note track the app grades against
is basic-pitch's; if an independent estimator sees a different picture of the
same audio, that difference is exactly the doubt the user should see. The
metric is therefore **REPORTED, never used to filter, gate or hide a note**
(C-12 / AGENTS §11).

**THE METHOD (one definition, two implementations):**

1. Each model runs over the **same source audio at its own native rate**
   (SwiftF0 16 kHz, basic-pitch 22.05 kHz; the resampler is a deterministic
   windowed-sinc, anti-aliased on the downsample — so the numbers measure the
   two engines, not the resampler).
2. SwiftF0's frames are **segmented into notes** (a pitch change starts a
   note; an unvoiced gap ≤ 50 ms does not; a note < 50 ms is a blip).
3. The note sets are matched **one-to-one, greedily by overlap**: same MIDI and
   ≥ 50 % overlap of the shorter note.
4. The headline number is the **disagreement rate = 1 − F1** of the match
   (recall over the SwiftF0 notes, precision over the basic-pitch notes).

**THE FIXTURES + THE MEASURED NUMBERS** (the committed artifact:
`Tests/Spikes/Fixtures/crosscheck_swiftf0_vs_basicpitch.json`; the dump script:
`python3 -I Tests/Spikes/crosscheck_dump.py`):

| Case | Fixture | SwiftF0 notes | basic-pitch notes | Matched | Onset Δ (median) | Offset Δ (median) | Pitch mismatches | **Agreement F1** | **Disagreement** |
|---|---|---|---|---|---|---|---|---|---|
| (a) monophonic, 5 distinct notes | `bp_mono_22050.wav` | 5 | 5 | 5 | 7.5 ms | 46.5 ms | 0 | **1.000** | **0.000** |
| (b) monophonic + ±15 ¢ vibrato | `synthetic_voice_16k.wav` | 5 | 9 | 5 | 8.5 ms | 18.0 ms | 3 | **0.714** | **0.286** |
| (c) five voices at once (SATB) | `satb5_22050.wav` | 2 | 7 | 1 | 4.4 ms | 3842.6 ms | 6 | **0.222** | **0.778** |

**READ THE THREE ROWS AS THREE DIFFERENT STATEMENTS — this is the whole point
of publishing them separately:**

- **(a) The baseline is sound.** On monophonic audio the two engines agree
  **completely** (F1 = 1.000): the same five notes, the same MIDI, onsets
  within 7.5 ms. The offset difference (46.5 ms median) is the two engines'
  *release* semantics — SwiftF0's segment ends at its last voiced frame, while
  basic-pitch holds the note slightly longer — not a pitch disagreement.
- **(b) The disagreement is the TRANSCODER's artefact, and the metric says
  which one.** Every one of the five real notes is found by **both** engines
  (**recall = 1.000**), but basic-pitch emits **nine**: the five real notes,
  **three OCTAVE artefacts** (midi 76 and 78 — the octave images of C3/D3, the
  same artefact P-302 measured on the salience tensor) and **one note split in
  two** by the vibrato. The precision drops to 0.556; the three octave events
  are counted as **pitch mismatches**, separately from the plain extra note,
  because "the engines disagree about the pitch" is a different failure from
  "the engines disagree about whether there was a note".
- **(c) THE HONEST LIMIT OF THE CROSS-CHECK ITSELF.** A **monophonic** tracker
  fundamentally cannot see five simultaneous voices: SwiftF0 locks onto the
  baritone (midi 55) in two short fragments (mean confidence 0.64 — low, and
  honestly so) while basic-pitch sees all five voices plus two octave images of
  C4. **The 0.778 disagreement here is NOT a statement about the note track's
  quality and NOT a part-assignment number** — it is the statement that a
  monophonic-vs-polyphonic comparison cannot referee a five-part mix. The
  cross-check is a **monophonic-audio** instrument; the polyphonic case is
  included precisely so that its limit is on the record.

**THE TWO IMPLEMENTATIONS AGREE (the cross-implementation gate):** the metric
is implemented twice — in Swift (`EngineCore`'s `SwiftF0NoteSegmenter` +
`TranscriptionCrossCheck`, portable, Foundation-only) and in Python (the dump
script's mirror). The artifact stores the Python-computed values, and
`CrossCheckArtifactTests` recomputes them **in Swift** from the same committed
frames/notes and asserts **number-for-number** agreement — so the two sides
cannot drift apart silently. The Swift test also pins the three measured rows,
so a change in the metric's *meaning* is a visible, deliberate change.

**REPRODUCE:**

```bash
python3 -I Tests/Spikes/crosscheck_dump.py          # rewrite the artifact (real models)
docker run --rm -v "$PWD":/src -w /src/Engine swift:6.0 swift test --filter CrossCheckArtifactTests
```

**HONEST LIMITS:**

- **The artifact is a SNAPSHOT, not a byte-stable build product.** It was
  produced with the numpy `onnxruntime` 1.32.0 wheel on a Linux dev box;
  another ORT build may shift the raw frames' last digits (the METRIC is
  stable — the notes do not change — but the frame values can).
- **THE basic-pitch WEIGHTS BEHIND THESE NUMBERS ARE TIER C (D-46)** —
  study-only for commercial distribution; the vendored CODE is Apache-2.0/MIT
  and unaffected. SwiftF0's model is MIT (Tier A).
- **These are DEV-BOX NUMBERS, never device claims** (§8's budgets are A14
  numbers — P-603).
- **The metric measures AGREEMENT, not TRUTH.** A high agreement means two
  estimators tell the same story; it does not make either of them right.

### 5.3 P-306 — BENCHMARKS v2: the part-AGNOSTIC family and the part-AWARE family, reported SEPARATELY

**WHAT THIS IS:** the M3 gate's honest benchmark report. It is **generated by
`Tests/Spikes/bench_v2.py`** (stdlib-only; it runs under CI's `python3 -I`) and
**committed as `Tests/Spikes/bench_report_v2.json`**. The `bench-v2` CI job
**downloads no weights**: it **recomputes the METRICS** from the committed
artifacts (`assignment_satb5.json` from P-303, `crosscheck_swiftf0_vs_basicpitch.json`
from P-305), which were produced by the **real models** in the spike runs. The
part-aware metrics are recomputed **independently** and **checked against the
artifact's own expected block** (`matches_the_artifact_expected_block: true`
for both cases), so the Swift engine, the Python mirror and this harness cannot
silently disagree.

**REPRODUCE:**

```bash
python3 -P Tests/Spikes/bench_v2.py --assert     # exit 0 = the report is self-consistent
```

**THE TWO FAMILIES (PLAN P-306 / AGENTS §11 — they are NEVER blended):**

- **The part-AGNOSTIC family** asks *"did the system find the right PITCH and the
  right note EVENTS?"* — **the part is never consulted.** The frame metric
  matches the candidate pitch **SET** per frame at the generator's own salience
  threshold (`0.3`); the event metric matches same-MIDI notes with the onset
  within **50 ms** (one-to-one, greedy); the offset metric additionally requires
  the offset within **50 ms**.
- **The part-AWARE family** asks *"was the right PART assigned?"* — it is only
  meaningful where the truth names a part, and it is computed from the
  assignment engine's own output.

---

#### 5.3.1 The part-AGNOSTIC family — pitches and note events

**Multi-f0 frame metric** (the SET of pitches per frame; the part is never consulted):

| Fixture | Frames | TP | FP | FN | Precision | Recall | **F1** | Salience threshold |
|---|---|---|---|---|---|---|---|---|
| `satb5_22050.wav` (frozen chord) | 344 | 1720 | 321 | 0 | 0.842724 | 1.000 | **0.91465** | 0.3 |
| `satb5_prog_22050.wav` (moving progression) | 688 | 3423 | 520 | 17 | 0.868121 | 0.995058 | **0.927265** | 0.3 |

**Note-event metric** (same MIDI + onset within tolerance; one-to-one, greedy;
the hypothesis source is **the assignment engine's note events with the part
dropped before matching** — so this stays part-agnostic):

| Fixture | Reference notes | Hypotheses | **Onset F1 @50 ms** | **Offset F1 @50 ms** | Onset P/R | Offset P/R |
|---|---|---|---|---|---|---|
| `satb5_22050.wav` | 5 | 5 | **1.000** | **1.000** | 1.000 / 1.000 | 1.000 / 1.000 |
| `satb5_prog_22050.wav` | 20 | 19 | **0.974359** | **0.947368** | 1.000 / 0.950 | 0.947368 / 0.947368 |

**Cross-model agreement** (the SwiftF0 ↔ basic-pitch metric of §5.2, recomputed
here from the same committed artifact — the three rows are the SAME three rows
§5.2 publishes, so they are not a second, contradictory claim):

| Fixture | Agreement F1 | Disagreement | Pitch mismatches | Median onset Δ | Median offset Δ |
|---|---|---|---|---|---|
| `bp_mono_22050.wav` | 1.000 | 0.000 | 0 | 7.5 ms | 46.5 ms |
| `synthetic_voice_16k.wav` | 0.714 | 0.286 | 3 | 8.5 ms | 18.0 ms |
| `satb5_22050.wav` | 0.222 | 0.778 | 6 | 4.4 ms | 3842.6 ms |

**THE EXTERNAL PART-AGNOSTIC REFERENCE — dettato's Dagstuhl ChoirSet row**
(RESEARCH Addendum A.1; the published external part-agnostic baseline our
part-agnostic numbers are read against):

| Reference | Onset F1 | Frame F1 | Offset F1 |
|---|---|---|---|
| **dettato · the Dagstuhl ChoirSet row** | **55.9** | **82.0** | **44.4** |

**THIS IS NOT OUR RESULT.** It is the published **external** part-agnostic
baseline, and it is **not** part-aware — the two families are never mixed. The
baseline is on **real** choir audio; **our** numbers above are on **synthetic**
fixtures, so this row is a **reference point for the metric's shape and scale**,
**not** a like-for-like comparison and **not** a claim that we beat it.

#### 5.3.2 The part-AWARE family — the part assignment

**The headline** (the `part_aware.headline` block of the report):

| Case | Fixture | Frames | Macro **part accuracy** | Macro part F1 | Frame accuracy | Frames with **all** parts correct |
|---|---|---|---|---|---|---|
| **FROZEN chord** | `satb5_22050.wav` | 344 | **1.000** | **1.000** | 1.000 | 344 / 344 |
| **MOVING progression** | `satb5_prog_22050.wav` | 688 | **0.988953** | **0.989385** | 0.976744 | 672 / 688 |

**Per-part frame accuracy on the moving progression:**

| Part | Per-part accuracy | Per-part frame F1 |
|---|---|---|
| BARITENOR | 0.991279 | 0.991279 |
| BARITONE | 0.988372 | 0.989811 |
| BASS | 0.988372 | 0.989091 |
| T1 | 0.989826 | 0.989826 |
| T2 | 0.986919 | 0.986919 |

**THE STEADY-vs-TRANSITION SPLIT — READ BOTH NUMBERS, THE LOWER ONE IS THE HONEST ONE.**
At a chord change the audio carries **BOTH** chords, so a frame near the
boundary legitimately sees both sets of pitches. The split says **where** the
engine's errors live; **it is NOT a way to hide them.** The window is **4
frames ≈ 46.44 ms** around each boundary.

| Case | Boundary frames | STEADY frames | Steady accuracy | TRANSITION frames | Transition accuracy |
|---|---|---|---|---|---|
| FROZEN chord | (none) | 344 | **1.000** (344/344) | 0 | (no transitions in this fixture) |
| **MOVING progression** | 173, 346, 519 | 661 | **1.000** (661/661) | 27 | **0.4074074074074074** (11/27) |

**On the moving progression the STEADY frames are ~100 % correct while the
TRANSITION frames are 40.7 %.** **BOTH numbers are reported** — the macro 0.988953
alone would hide the 0.4074 entirely.

**Note-level on the moving progression:** BASS 4/4, BARITONE 4/4, T1 4/4, T2 4/4,
**BARITENOR 3/4** — the missing one is the BARITENOR's 2.0–4.0 s note (expected
midi 60), which is one of the transition-window notes. **Per-note confidence is
carried in the report** (e.g. the moving progression's baritenor notes:
0.700967496 / 0.703313011 / 0.678236862) and the confidence on a wrong or
missing note is `null` — the engine does not invent a confidence for a note it
did not find.

#### 5.3.3 THE HONESTY PARAGRAPH (read this before quoting any number above)

**Every number in this section comes from the REAL models on SYNTHETIC fixtures
whose truth is known by construction. NONE of them is a measurement of real
acapella music, and NONE of them is a promise of perfect 5-way separation
(AGENTS §11).** The two part-aware fixtures are synthetic five-voice SATB — one
**FROZEN chord** (macro part accuracy **1.000**) and one **MOVING progression**
(macro part accuracy **0.988953**, whose **STEADY** frames are **1.000** but
whose **TRANSITION** frames are **0.4074074074074074**) — and **BOTH numbers
are reported, and the lower one is the honest one.** A perfect score on
synthetic input says the assignment **ENGINE** is correct on clean synthetic
voices; it says **NOTHING** about real acapella separation, which is where the
**bleed** lives. **We do not promise perfect 5-way separation: the app is
designed for bleed** — focus mixes, per-note confidence, note-track grading and
(the M4) score alignment are the mitigations, and the UI must say so.

**HONEST LIMITS:**

- **SYNTHETIC FIXTURES ONLY.** Two fixtures, one frozen chord and one moving
  progression. **No real acapella fixture is measured yet** — the real-fixture
  rows of §5 remain outstanding, and the part-aware numbers above must never be
  quoted as a real-music accuracy.
- **THE TRANSITION FIGURE IS THE ONE TO QUOTE FOR MOVING MUSIC.** On the moving
  progression the engine's part assignment degrades sharply around chord
  changes (0.4074) even though the macro figure stays high (0.989) — a macro
  average over mostly-steady frames hides it.
- **THE MULTI-F0 PRECISION IS BELOW 1 BY CONSTRUCTION.** 321 false positives on
  the frozen fixture and 520 on the moving one: the salience table keeps the
  **pitch SET**, so octave images and neighbouring-pitch candidates are present
  and are removed later by the assignment engine, not by this metric.
- **THE CROSS-MODEL ROWS IN §5.3.1 ARE THE SAME ROWS AS §5.2** — recomputed from
  the same committed artifact, not a second claim.
- **NO RTF / RSS COLUMN IN THIS SECTION — BY DESIGN.** The `bench-v2` job
  recomputes metrics from committed artifacts and **runs no inference**, so it
  has no RTF to report. The P-301 RTF/RSS numbers live in §5.1 and are
  **dev-box / runner numbers**. **The A14 device RTF / peak-RSS / thermal
  numbers remain P-603's job** — and the **device demo (J-210 / L-205) is NOT
  RUN**, so §6 is still empty and AGENTS §8's device budgets are **unmeasured**.
- **THE basic-pitch WEIGHTS BEHIND THESE NUMBERS ARE TIER C (D-46)** —
  study-only for commercial distribution; the vendored CODE is Apache-2.0/MIT
  and unaffected. SwiftF0's model is MIT (Tier A). The model SHA-256s are
  recorded in the report's `provenance` block.
- **THE METRIC MEASURES THE ENGINE ON CLEAN SYNTHETIC VOICES.** It does not
  measure bleed, reverb, breath noise, vibrato depth, or the real-acapella
  failure modes that the product will actually meet.

### 5.4 P-310 — the SCORE family: the C-17 Agreement, recomputed independently (D-57 §3)

The third reported input to the `bench-v2` harness (the committed P-304 score
fixture `satb5_prog_score.musicxml` + the synthesis truth
`satb5_prog_22050_truth.json`). The harness parses the MusicXML itself and
recomputes CONTRACTS v1.2 **C-17's pinned `Agreement` metric** — an
independent second implementation of the contract metric, so a drift between
the Python and Swift implementations goes red instead of publishing two
different numbers.

| Quantity | Value | Source |
|---|---|---|
| C-17 Agreement (RAW score vs the truth) | **1.000000** | recomputed by `bench_v2.py` (P-310) |
| Matched score notes / truth notes | 20/20 · 20/20 | recomputed |
| Parsed score shape | 5 parts · 4 measures · 96 BPM · 20 notes · span 0.0–10.0 s | recomputed |
| Bar-map max error (Swift-pinned) | **7.0 ms** (AC ≤ 50 ms) | `ScoreAlignmentTests` — CITED, not re-derived |
| Alignment confidence (Swift-pinned) | 0.990145 | `ScoreAlignmentTests` — cited |
| Score-informed vs heuristic frames | **688/688 vs 672/688** (the 16 transition frames) | `ScoreAlignmentTests` — cited |
| `before` / `after` agreement / `used` | 1.000000 / 1.000000 / **TRUE** (corroboration branch, D-58) | `ScoreAlignmentTests` + P-404 — cited |

**WHAT THIS IS:** the fixture's raw score already corroborates the synthesis
truth at the contract metric's own granularity (1.000000) — the measured
finding behind D-58: the v1.1.1 strict rule refused a score that fixes exactly
the 16 transition frames, and the v1.2 corroboration branch adopts it.

**HONEST LIMITS:**

- **SYNTHETIC ONLY, AND THE SCORE IS DERIVED FROM THE SAME TRUTH.** The fixture
  is machine-generated by `gen.py` from the synthesis truth with a deliberate
  tempo drift (96 BPM 4/4 → 10 s of score vs the recording's 8 s). Its
  agreement numbers say the FIXTURE and the METRIC IMPLEMENTATION agree — they
  say **nothing** about score alignment on real scanned or engraved scores, nor
  on real acapella audio.
- **THE ALIGNER IS NOT RE-IMPLEMENTED HERE.** The harness recomputes only the
  metric; the DTW aligner stays one implementation (the D-33 one-semantic
  rule) and its numbers are cited with provenance.
- **NO RTF / RSS** — the `bench-v2` job runs no inference (same as §5.3).
- **The single-time-scale limitation stands:** a tempo-DRIFTING score fails the
  agreement gate and is not adopted (ENGINE.md §1.7).

### 5.5 R-01 — the song-side reference: the resolution defect, and the model-free floor (R1)

R-01 set out to produce a hand-labelled reference for a real recording. What
exists is a **machine first pass plus a measured statement of how far it is
from a reference**. Nothing in this section is an accuracy on real audio:
no human reference exists for the recording.

**ENVIRONMENT FOR EVERY NUMBER HERE:** Linux dev box (7.6 GB RAM), Python
3.12.3, numpy 2.5.4, **no model**. Not device numbers. Tooling:
`scripts/groundtruth/` (`annotate.py`, `score.py`, `support.py`,
`regress.py`; CI job `groundtruth-regress`). Material:
`Tests/Spikes/GroundTruth/README.md`.

**(a) THE RESOLUTION DEFECT** — new fixture `satb5_prog_44100.wav`, the
committed progression rendered at the rate the app decodes songs at.

| n_fft | bin | distinct fundamental readings over MIDI 44..52 | notes, no peak spacing | notes, spacing 3 | frame F1@50c, spacing 3 |
|---|---|---|---|---|---|
| 4096 | 10.77 Hz | **4 of 9** (MIDI 46..49 read one identical value) | **8/20** | 19/20 | 0.997 |
| 16384 | 2.69 Hz | 8 of 9 | 19/20 | 19/20 | 0.995 |

Either fix alone carries this clean fixture; `regress.py` pins the plateau
and the no-spacing failure as MUST-FAIL rows. The earlier fixtures were
22.05 kHz and could show neither.

**(b) THE MODEL-FREE FLOOR on the synthetic fixtures, default settings:**
static chord 5/5 (frame F1 1.000); progression 19/20 at 22.05 kHz (0.994)
and at 44.1 kHz (0.995). The one miss is always the same re-articulated
pitch. A data point for the R-22 bake-off, **not** a comparison with §5.3:
that family is part-agnostic, this one is per part, and the engine has not
been run on the 44.1 kHz fixture.

**(c) SPLIT-HALF RELIABILITY ON THE REAL RECORDING** — 'Shower Power –
Spirit Of God' 90–130 s. The two channels of the stereo mix correlate 0.44
and were annotated separately.

| Left vs right channel | ALL | BASS | BARITONE | BARITENOR | T2 | T1 |
|---|---|---|---|---|---|---|
| notes matching (same MIDI, onset ≤ 100 ms) | 127 of 402 / 357 | 30 | 17 | 12 | 24 | 44 |
| note F1 | **0.335** | 0.541 | 0.234 | 0.174 | 0.310 | 0.419 |
| part-frames both voiced: same pitch and part | **58%** | 76% | 52% | 42% | 60% | 59% |
| … same pitch under another part's label | 12% | 4% | 11% | 31% | 10% | 6% |
| … a different pitch | 30% | 21% | 37% | 28% | 30% | 34% |

Smoothing does not move it (`jump_w` 0.35 … 1.5: 0.334 … 0.335), so the
defaults were not tuned. The proxy's 346 notes carry `support` (in how many
of four other mix balances they reappear): 48% in ≥ 3, 19% in ≤ 1.

**HONEST LIMITS:**

- **THE PROXY IS NOT GROUND TRUTH.** The same code is 19/20 on clean audio
  and unreliable on the recording: inner voices swap part labels (parts are
  the ascending pitches of the moment), pitch is unstable in 30% of
  part-frames, no part is silent in a single frame of 3446, a repeated pitch
  is never split. The R1 gate cannot be computed until a human corrects or
  replaces the file.
- **SPLIT-HALF IS A RELIABILITY BOUND, NOT AN ERROR RATE.** It says how much
  of the output depends on mix balance. A note wrong the same way in every
  balance is invisible to it.
- **THE FFT FINDING DOES NOT DESCRIBE THE APP'S CURRENT STAGE.** The
  song-side salience is the Basic Pitch posterior
  (`PitchSalience.swift`), not an FFT comb. It binds any DSP path and the
  bake-off's inputs. Where the app's own pipeline loses notes is R-02 —
  **and R-02's answer (2026-12-12, `Docs/R1-STAGE-LOSS.md`): in the Python
  annotator that produced this proxy, NEITHER the assignment NOR the part
  range filter discards notes (0 of 3446 frames each); 16% of the note
  hypotheses are dropped as too short, and the assignment moves 27% of the
  part-frames between parts rather than losing them.** That is the
  *reference generator's* pipeline, not the app's `Engine/` path — this box
  has no Swift toolchain, so the app's own stages are R-03/R-04/R-22's
  rows.
- **NO RTF.** 38 s wall and 338 MB peak RSS for five balances of 40 s on the
  dev box (measured); nothing here is a real-time claim. Uncapped, the same
  decoder allocated multi-GB temporaries; the candidate set is now
  hard-bounded. The committed proxy was regenerated from the committed tool
  and matched row for row.

## 6. Device report (M6: P-603 — CoreML EP, quantized models, battery)

*Empty — fills at M6 (human-assisted A14 run).*

| Model | EP | RTF | Speedup vs CPU | Accuracy delta | Battery/thermal | Env |
|---|---|---|---|---|---|---|

## 7. Change log

| Version | Date (UTC) | Change |
|---|---|---|
| v0 | 2026-11-21 | P-003 stub: methodology, targets (PLAN §0), empty result tables M1/M2/M3/M6. |
| v1 | 2026-11-21 | P-101/P-103 M1 table filled (local Linux evidence, env-labeled): SwiftF0 accuracy/gating/RTF-threads + silero timing/semantics. CI-runner + A14 rows pending (device numbers via J-103 debug screen). F1@50c proper (P-106 harness v1) fills the column at P-106. |
| v1.1 | 2026-11-21 | P-105: Swift MPM ribbon RTF measured (0.093 best-of-3, −O, Linux x86_64 — under the 0.1 budget, 3× over the optimistic estimate; honest note recorded + X-009 vendor path validated as the shipping hot path at 0.0014). Latency-relevant: facade ribbon answer ≈ 4 ms per 40 ms chunk on dev box (≪ 100 ms feedback budget; A14 number via J-103/P-603 pending). |
| v1.2 | 2026-11-21 | P-106: F1@50c column filled by bench harness v1 (Tests/Spikes/bench_f1.py + ribbon_swift_bench/, report artifact bench_report_v1.json, §1 methodology exact: hit iff both voiced AND \|cents\|<50, RPA/RCA alongside, window-center truth pairing). Synthetic-clean AC ≥ 0.75 MET on all 6 engine rows — swiftf0 0.986 voice / 0.764 sweep (note ¹: sine confidence gating, precision 1.000), ribbon-swift 0.982 voice / 0.925 sweep, ribbon-cpp 0.977 voice / 0.896 sweep@1024. RCA == RPA everywhere (zero octave errors on clean synthetic). CI bench job = X-012 (non-blocking, Leto lane). |
| v1.3 | 2026-11-22 | P-201c: §4 separation table opened — harness contract (S3/S4/S5/S6/S8 incl. RSS < 1.5 GB assert), reconstruction-SDR honesty note, threading-patch methodology (freq∥time pairs, bit-identical assertion, ISTFT serial rationale). Numbers PENDING the htdemucs ggml weights (Meta PRIMARY download stalled on dev box → D-32.6 FALLBACK Retrobear HF dataset in flight with sha256 trust anchor); CI-runner row fills at first green real spike post merge. |
| v1.4 | 2026-11-22 | P-201 real-weights rows FILLED: serial RTF 45.24 (pristine intake) / patched-binary rows 38.07 (1-thr) / 40.52 (2-thr) / 34.50 (4-thr) — **byte-identical stems at every thread count (dev box + macOS runner), NO reliable thread speedup on dev box (verdict for D-25: chunk policy + quality mode are the levers, patch kept as harmless)**; recon-SDR 38.28 dB; S4 → honest instrumental gate (tone fixture routes to OTHER); S8 → per-OS spike bound (Linux 2.0 GB / macOS-runner 3.75 GB ceiling after fixing the ru_maxrss bytes-vs-KiB bug found by runner run 45023115947 — S3/S4/S5/S6 all passed on the runner's first real-path run); long-form RTF ~12–13 derived estimate noted; §8 1.5 GB DEVICE target unchanged (P-603). |
| v1.5 | 2026-11-22 | P-208: §1 parity methodology bullet (D-24/C-7 — Python reference vs Swift/ORT, tolerance abs 1e-3 OR rel 1e-4, sha binding first). Parity is a CORRECTNESS check, not a benchmark row; no numbers change. engine-parity CI job spec = X-205 (Leto). |
| v1.6 | 2026-11-23 | **P-202 L3 (D-25 chunk benchmark) FILLED — §4.1 added.** 30 s deterministic synthetic mix, htdemucs fp16 ggml sha 72b17c42…df0064 (Tier B, D-30), 1 vendor thread, 3 PAIRED repeats, median + spread, Linux dev box (env-labeled — NOT A14 numbers). medians: reference (whole-song) RTF 23.07 / RSS 1829 MB; muskeyRecipe (4.5 s/1 s) SDR all-src 1.63 dB, instr 8.07 dB, NSDR −21.28 dB, RTF 34.94, RSS 1767 MB; planDefault (8 s/2 s) SDR all-src 6.39 dB, instr 12.11 dB, NSDR −16.51 dB, RTF 43.28, RSS 1778 MB. **D-25 protocol outcome = Rule 3 (ESCALATION):** Rule 1 fails on the SDR gate (muskey 4.76 dB behind plan), Rule 2's "both in budget" precondition fails (neither arm meets RTF ≤ 2× or RSS < 1.5 GB; the reference itself is RTF 23.07) ⇒ escalated to Leto WITH the numbers; reversible option = **planDefault, flagged** (not silently shipped). Recorded honestly: chunking LOSES on RTF by construction (the vendor pads every window to a full 7.8 s segment) and buys ~3 % peak RSS at 30 s; the vocals-SDR column is flagged as not meaningful on this fixture (htdemucs routes the tone energy to OTHER); the C++ harness is a MIRROR of the Swift driver's window plan + linear crossfade (Swift blend math unit-proven in EngineCore); the A14 numbers remain P-603. |
| v1.7 | 2026-11-23 | **P-202 L4(a) — the 4-minute no-OOM run — FILLED (§4.2 added).** 240.0 s deterministic synthetic mix (8× the L3 fixture), planDefault arm (8 s/2 s), 1 vendor thread, 1 repeat, Linux dev box (env-labeled — NOT A14 numbers): **40 external windows / 80 vendor segments, wall 8717.6 s, RTF 36.32, peak RSS 1805 MB**. **The ac is MET: the peak does NOT scale with song length — 8× the audio cost +27 MB (+1.5 %) vs the 30 s row's 1778 MB, and 1805 MB stays under the Linux 2.0 GB spike sanity bound (~195 MB of headroom), because the peak is the vendor's per-segment working set (~1.7–1.8 GB), not the whole-song accumulation.** The SDR/NSDR cells read n/a honestly (the 30 s reference outputs were moved aside, so no mismatched-length comparison was possible — the paired quality comparison stays in §4.1). RTF improved with length (36.32 vs 43.28) because the vendor's fixed per-window padding amortises over a longer song — and it is still 36× the audio duration, far above §8's ≤ 2× device budget (A14 numbers remain P-603). Recorded as a follow-up, not refactored into this gate: the Swift driver still accumulates the blended stems for the whole song (`ChunkedSeparationDriver.acc`) while P-202's task line says "streaming decode→process→write". Also: the missing "## 5" header above the M3 table is restored. |
| v1.8 | 2026-11-23 | **P-209 — the streaming writer — the Swift-side O(song) term is GONE (no numbers change in §4).** The separation stage no longer holds the song: the driver blends into a pending buffer bounded by ONE window and writes each window's blended stems to disk as they are finalised, and the staged mix is read window-by-window from disk. The streamed output is asserted **BIT-IDENTICAL** to the old accumulate path (Linux test, same fixture + mock SegmentEngine) and cancel/failure aborts the sinks (no partial stem file). **The §4 / §4.1 / §4.2 numbers are UNCHANGED** — they measure the C++ MIRROR harness (which still accumulates in RAM); the Swift-side saving is a CODE change, and the A14 device peak-RSS number remains **P-603's job** (the decode stage still holds the decoded song once — the decoder's own buffer). |
| v1.9 | 2026-11-25 | **P-301 — §5.1 added: the basic-pitch note track on the two synthetic fixtures, RAW decode vs ENGINE OUTPUT side by side.** The raw decode's offsets are late by +28.8…+55.1 ms (mono) and +18.7…+100.0 ms (poly) — **3 notes over the 50 ms budget**; with the release trim (0.60 × the note's own median sustain energy, cut at the START of the LAST dip) **all 21 truth notes pass**, worst onset 11.6 ms (= one model frame) and worst offset **39.3 ms**. RTF 0.022–0.033 and peak RSS 67–78 MB are **dev-box numbers** (Linux, ORT 1.32.0 wheel, model load included) — **never device claims**; the A14 numbers are P-603's job. The tensor parity vs the independent Python reference measured **0.000e+00** on every tensor, and the corruption proof shows the gate is non-vacuous. The drift finding (the vendored frame grid drifts −188 samples/chunk ≈ 5.2 ms per second of audio; the naive mapping is ~1.25 s late on a 4-minute song) and the honest limits (3 spurious midi 31 sub-octave events at amplitude 0.36–0.40; the confidence is the note strength, clamped and never rescaled) are recorded in ENGINE.md §1.5. |
| v1.10 | 2026-11-25 | **X-219/X-220 (D-46):** §5.1 gains the honest-limit bullet — the `nmp.onnx` weights behind these numbers are **TIER C** per D-46 (NC training data ⇒ study-only for commercial/App Store distribution; the vendored code is Apache-2.0/MIT and unaffected; the M3 code path and sideloading are unaffected). No measured number changed — only the provenance claim. |
| v1.11 | 2026-11-25 | **P-305 — §5.2 added: the SwiftF0 ↔ basic-pitch cross-check (the disagreement metric), measured on the real models.** The headline metric is `disagreement = 1 − F1` over a one-to-one, overlap-matched note comparison. Three rows, three different statements: (a) monophonic `bp_mono_22050` — the two engines agree **COMPLETELY** (F1 **1.000**, 5/5 notes, onset Δ 7.5 ms); (b) monophonic + vibrato `synthetic_voice_16k` — recall **1.000** (both engines find all 5 real notes) but basic-pitch adds **3 octave artefacts** (midi 76/78) and **1 vibrato split** ⇒ precision 0.556, F1 **0.714**; (c) five-voice `satb5_22050` — F1 **0.222**, and the honest reading is that a **MONOPHONIC tracker cannot referee a five-part mix** (SwiftF0 locks onto the baritone in two fragments, confidence 0.64; basic-pitch sees all five voices + 2 octave images) ⇒ the cross-check is a MONOPHONIC-audio instrument, and its limit is on the record. The metric is implemented TWICE (Swift `EngineCore` + a Python mirror) and the Swift test asserts **number-for-number** agreement with the committed artifact, so the two sides cannot drift silently. The metric is REPORTED, never a filter (C-12). |
| v1.12 | 2026-11-27 | **P-306 — §5.3 added: BENCHMARKS v2, the part-AGNOSTIC family and the part-AWARE family reported SEPARATELY.** §5's table is filled. **Part-agnostic:** multi-f0 frame F1 **0.91465** (frozen) / **0.927265** (moving); note-event onset F1 **1.000** / **0.974359** and offset F1 **1.000** / **0.947368** @50 ms; the external reference row is dettato's **Dagstuhl ChoirSet** part-agnostic baseline (**onset 55.9 / frame 82.0 / offset 44.4**, RESEARCH Addendum A.1) — **NOT our result**. **Part-aware:** macro part accuracy **1.000** (frozen) / **0.988953** (moving), macro part F1 1.000 / **0.989385**, and the **steady-vs-transition split**: moving-progression **STEADY 1.000** (661/661) vs **TRANSITION 0.4074074074074074** (11/27) — **BOTH are reported and the lower one is the honest one**. **The honesty paragraph is explicit: SYNTHETIC fixtures with the truth known by construction; NONE of these numbers is a measurement of real acapella music and NONE is a promise of perfect 5-way separation (AGENTS §11) — the app is designed for bleed** (focus mixes, per-note confidence, note-track grading, score alignment). No RTF/RSS is reported by this section **by design** (the `bench-v2` job recomputes metrics from committed artifacts and runs no inference); the **A14 device numbers remain P-603's job** and the **device demo (J-210/L-205) is NOT RUN**, so §6 is still empty. The basic-pitch weights behind these numbers are **TIER C (D-46)**. The report artifact is `Tests/Spikes/bench_report_v2.json`, generated by `Tests/Spikes/bench_v2.py`; the part-aware metrics are recomputed independently and checked against the artifact's own expected block. |
| v1.13 | 2026-11-29 | **P-310 — §5.4 added: the SCORE family, the third reported input to bench-v2 (D-57 §3's optional claim).** The harness parses the committed score fixture `satb5_prog_score.musicxml` ITSELF and recomputes **CONTRACTS v1.2 C-17's pinned `Agreement` metric** — an independent second implementation of the contract metric (same-midi integer, no octave fold, both intervals extended by ±0.25 s before the overlap test, one-to-one, two-sided Dice, 0 when either side is empty). **MEASURED: the RAW score agrees with the synthesis truth at 1.000000 (20/20 score notes, 20/20 truth notes)** — matching the Swift-pinned `before` exactly, so a Python/Swift drift in the metric goes red instead of publishing two numbers. The parsed shape is pinned too (5 parts · 4 measures · 96 BPM · 20 notes · span 0.0–10.0 s). **THE ALIGNER IS NOT RE-IMPLEMENTED** — the Swift-pinned evidence (bar map **7.0 ms** vs the 50 ms AC, confidence 0.990145, score-informed **688/688** vs heuristic **672/688** = exactly the 16 transition frames, `used=TRUE` via D-58's corroboration branch) is CITED with provenance (the D-33 one-semantic rule). **HONEST LIMITS: synthetic-only AND the score is derived from the same truth with a deliberate drift (10 s of score vs 8 s of recording) — it says the FIXTURE and the METRIC agree, nothing about real scores or real acapella; no RTF/RSS (the job runs no inference).** Report artifact regenerated + committed; the `bench-v2` job green (run 46205295646@40c4ecb). |
| v1.14 | 2026-12-11 | **R-01 — §5.5 added (R1): the resolution defect on the new 44.1 kHz fixture `satb5_prog_44100.wav`, the model-free floor, and the split-half reliability of the real-recording proxy.** Environment: Linux dev box, numpy, no model — NOT device numbers and NOT accuracies on real audio (no human reference exists). At n_fft 4096 / 44.1 kHz MIDI 46..49 read one identical fundamental amplitude (4 distinct readings over 9 pitches) and the tracker finds 8/20 without peak spacing, 19/20 with it; default settings 5/5 static and 19/20 on both progressions (frame F1 0.994–0.997). Real excerpt 90–130 s of 'Shower Power – Spirit Of God': left vs right channel note F1 **0.335**, same pitch and part in **58%** of part-frames — the proxy is a first pass for human correction, **not ground truth**. CI job `groundtruth-regress` added. |
| v1.15 | 2026-12-12 | **R-02 — the stage table (`Docs/R1-STAGE-LOSS.md`): WHERE THE NOTES ARE LOST, measured on 'Shower Power – Spirit Of God' 90–130 s.** Environment: Linux dev box, Python 3, numpy, no model, no audio device — counts and coverage, NOT accuracies (no human reference exists; R-01/D-71). **Neither suspect named on the board discards notes in the Python annotator:** the part range filter starved a part in 0 of 3446 frames, the order constraint emptied 0, the assignment never left a part silent in 0; widening every register by six semitones moves 1.8% of the part-frames and changes the note count by 6 (346 → 352). **The assignment MOVES notes: 4662 of 17 230 part-frames (27%) change pitch and 99 of 346 notes change when the parts may cross.** What does cost notes: 64 of 410 note hypotheses (16%) dropped as shorter than 90 ms, 98 absorbed by de-glitching. **Coverage is saturated at 100% at every stage** (both energy gates mark the whole excerpt voiced — this recording never rests), so on this material the counts and the movement, not coverage, localise the loss. The instrumented annotator reproduces the committed proxy's 346 rows exactly. **The app's own `Engine/` path is NOT in this table: this box has no Swift toolchain** (R-03/R-04/R-22 own it). |
