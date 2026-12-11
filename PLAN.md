# PLAN.md — PitchNotes-iOS

> **Owner:** Leto. **Status:** DRAFT v0 — ratified at M0 open.
> **Companion files:** `AGENTS.md` (operating rules), `QUEUE.md` (live board),
> `CONTRACTS.md` (interfaces), `DECISIONS.md` (rulings), `Docs/RESEARCH.md` (sources).
> **Change protocol:** propose edits via an `X-###` queue task → Leto rules in
> `DECISIONS.md` → Leto edits this file → announce in `QUEUE.md` LOG.
> **Claim rule:** only tasks in the CURRENTLY OPEN milestone are claimable, unless
> Leto explicitly opens a later milestone early for independent prep work.
> **Seeding:** Leto copies the open milestone's task table into `QUEUE.md` (L-002).
> Every task below already has an owner, deps, and acceptance criteria (`AC`).
> Do not claim a task whose deps are not `DONE`. Do not invent tasks outside this
> plan without Leto's approval (use `X-###`).

---

## 0. How to read this plan

- IDs: `P-###` Paul (Engine/ML), `J-###` Jess (App/UX/Learning), `L-###` Leto
  (CI/Integration/Arbitration), `X-###` cross-cutting (Leto assigns owner).
  First digit = milestone.
- Sizes: `S` ≤ 1 session, `M` ≈ 2–3 sessions, `L` ≈ 4–6 sessions, `XL` > 6 → split it.
- `Deps` are task IDs. `CI` names the job(s) a task fires. **Fire-and-continue
  (AGENTS §5): push → dispatch → record run on the queue row → claim next independent
  task. Never wait on CI.**
- Each milestone ends with a **Merge Gate** (Leto checks), a **Device Demo** (human
  runs the unsigned IPA on the iPhone 12 Pro Max and logs results in QUEUE LOG), and
  **Parallelization notes** (what each agent does while the others' builds run).
- Contracts version bumps are additive within a milestone; breaking changes need a
  Leto ruling + migration task.
- **Honesty rule:** every engine task logs measured numbers (RTF, RSS, F1, SDR) in
  `Docs/BENCHMARKS.md`. No overclaiming. Per-part separation of close male harmony
  WILL bleed; design for it (confidence, focus mixes, score alignment, correction UI).

### Milestone overview

| M | Name | Goal (human-visible) | Primary gate |
|---|---|---|---|
| M0 | Scaffold & Contracts | Empty app boots from CI IPA; queue/contracts live | `build-ipa` + `logic-tests` green; contracts v0 |
| M1 | Live Pitch | Sing → live note name + cents ribbon | `swiftf0`/`ribbon`/`silero` spikes green (D-19 rename) |
| M2 | Import & Separation | FLAC → vocals/instrumental stems → mixer | `separation-spike` green; RSS/thermal logged |
| M3 | Per-Voice Note Tracks | 5-part piano roll + UltraStar export + score hook | `basicpitch-spike` green; honest F1 report |
| M4 | Learner & Grading | Sing a part → graded session + history | scoring `logic-tests` green |
| **R1** | **Song-side accuracy rescue** | **The song's notes are actually recognised — and the singers are visible** | **recall ≥ 0.80 @ ±50c/±100ms + coverage ≥ 0.90 on the REAL excerpt (D-70)** |
| M5 | Theory & Ear Training | Exercises generated from the uploaded song | offline notation + content license audit |
| M6 | Acceleration & Port Preflight | CoreML option, quantized models, RC IPA, portable core | Linux/NDK compile green; audits clean; v1.0.0 |

### Critical path (text)

```
L-003/L-004 (project.yml+CI) ─┬─> P-101 (SwiftF0) ──> P-105 (facade) ──> J-101 real swap (M1)
                              └─> P-001 (MockEngine) ─> J-101/J-201/J-301 (UI never blocked)
P-201 (demucs.cpp) ─> P-202 (chunking) ─> P-204 (bundle) ─> J-203 (mixer) (M2)
P-301 (basicpitch) ─┬─> P-302 (salience) ─> P-303 (assignment) ─> J-301 (piano roll) (M3)
P-304 (score align) ┘
J-401 (scoring) ─> J-402 (session) ─> J-404 (history) (M4)   [P-402 key/tempo alignment]
R-01 (ground truth) ─> R-02 (stage loss) ─┬─> R-04/R-05/R-06 (thresholds + dettato) ─> R-07 (port)
                                            ├─> R-13/R-14 (per-part separation) ─> R-15 (primary chain)
                                            └─> R-08…R-12 (Vamp + monophonic trackers) ─> R-16 (ensemble)
   R-17/R-18/R-19 (salience + honesty UI) ─────────────┘
   R-20 (external import hatch) ─────────────────────────────────> R-22 (bake-off) ─> R-23 (gate, tag r1)
J-501 (theory) ─> J-502 (notation) ─> J-504 (ear training) (M5, PAUSED for R1)   [P-501 synth]
P-601 (CoreML) ─> P-603 (device bench) ─> L-602 (RC) ─> v1.0.0 (M6)
```

### Benchmark targets (from Docs/RESEARCH.md — honest, not aspirational)

| Metric | Target | Source of truth |
|---|---|---|
| Live monophonic pitch F1@50c (synthetic clean) | ≥ 0.75 | SwiftF0 0.781 / RMVPE 0.768 (pitch-benchmark) |
| Live pitch RTF on A14 | < 0.3 | SwiftF0 180× RT / NanoPitch RTF 0.1–0.3 WASM |
| Live feedback latency | < 100 ms | NanoPitch causal (0 lookahead); SwiftF0 176 ms for grading only |
| Separation SDR (vocals, synthetic) | ≥ 8 dB | htdemucs ~9.2; windowed-roformer 11.17 MUSDB |
| Per-part NSDR (real acapella, post-v1 fine-tune) | 4–14 dB by part | ACappellaSet S4.05/A4.41/T7.91/B10.50; jaCappella MRDLA |
| Part-aware note F1 (real, heuristic assignment) | 0.2–0.4 honest | PawCT 0.225 macro @50 ms is published SOTA |
| Peak RSS during separation | < 1.5 GB | A14 6 GB jetsam ~3 GB |
| Core model bundle | < 200 MB | demucs fp16 81 MB + SwiftF0 ~60 KB + NanoPitch ~1.3 MB + basic-pitch ~2 MB + silero ~2 MB |

### Fixture policy (all milestones)

- All git-committed audio fixtures are **synthetic, seeded, ≤ 1 MB each**, generated by
  `scripts/fixtures/gen.py` (P-001): sine sweeps 46–2100 Hz, synthetic SATB mixtures
  (C3/E3/G3/C4 voicings), click tracks, silence, noise bursts. No copyrighted audio in git.
- Real SDA songs are used **locally on the device** for demos only; never committed.
- Model weights live in the project Hugging Face repo (L-005), SHA256-verified, never in git.

### Human touchpoints (the owner does these; agents queue-block on them explicitly)

1. Create HF model repo + grant CI access if private (D2). Public permissive models → no token.
2. Install unsigned IPA via SideStore/LiveContainer at each Device Demo; run checklist; log results.
3. Provide real SDA acapella files locally for M2–M5 demos (not committed).
4. Rule on bundle id / signing / App Store intent (D3) — sideload first.
5. Approve any post-v1 training run that uses external datasets (license gate).

---

## M0 — Scaffold & Contracts

**Open condition:** repo exists. **CI jobs:** `logic-tests`, `build-ipa`; spike stubs
(`swiftf0-spike`, `nanopitch-spike`, `separation-spike`, `basicpitch-spike`,
`silero-vad-spike`) created but `allow-failure` until models land.
**Contract:** v0.0 ratified (L-006).

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| L-001 | Leto | Repo init `pitchnotes-ios`; branches `main/paul/jess/leto`; protect `main` (Leto-only); `.gitignore` (weights, `dist/`, `*.xcodeproj`, fixtures >1 MB); commit `AGENTS.md`, `Docs/RESEARCH.md` (verified source pack), README stub. **AC:** 4 branches exist; protection on; AGENTS+RESEARCH committed; first push green. | — | S |
| L-002 | Leto | Instantiate `QUEUE.md` (AGENTS §2 format) with M0 header + seed every M0 task below; create `DECISIONS.md` with OPEN items D1–D12 (§End); commit this `PLAN.md`. **AC:** queue live; all M0 rows have owner/ac/deps; LOG seeded. | L-001 | S |
| L-003 | Leto | `project.yml` v0 (XcodeGen): app target `PitchNotes`, iOS min 16.0 (D3), SPM dep `thesagezm/onnxruntime-swift-package-manager` tag **1.24.2**, static-link flags, `NSMicrophoneUsageDescription`, no network entitlement, bundle id placeholder (D3). **AC:** `xcodegen generate` succeeds on CI; ORT resolves; no dynamic framework refs. | L-001 | M |
| L-004 | Leto | `.github/workflows/build.yml` v0: triggers push `main` + `paul/jess/leto` (path-filtered) + `workflow_dispatch` (any ref). Jobs: `logic-tests` (placeholder pass), `build-ipa` (patch dynamic SPM→static, unsigned archive, verify **no `@rpath`**, artifact `dist/PitchNotesIOS.ipa`), 5 spike stubs `allow-failure`. **AC:** dispatch on `leto` yields IPA artifact; `@rpath` check passes; artifact downloadable. | L-003 | M |
| L-005 | Leto | HF model repo (D2: `thesagezm/pitchnotes-models`, public). `Models/manifest.json` schema {name, version, url, sha256, size, license, runtime, io}; `scripts/models/download.py` (SHA256 verify + cache). **AC:** schema ratified; CI downloads a 1 KB test blob + verifies hash; manifest validated by logic test. | L-001 | S |
| L-006 | Leto | `CONTRACTS.md` v0.0: Part enum (`T1,T2,BARITENOR,BARITONE,BASS,SOPRANO,ALTO,VP,LEAD,INSTRUMENTAL`); SongBundle layout; NoteTrack/PitchFrame JSON schemas; `EngineAPI` protocol; `MockEngine` requirement; UltraStar note semantics; `contractVersion`. **AC:** v0.0 ratified; Paul+Jess ack in LOG; schema unit tests exist (J-004). | L-002 | M |
| L-007 | Leto | License audit baseline in `DECISIONS.md`: ship-safe vs study-only lists (AGENTS §9); create verify-before-use tasks (NanoPitch→P-102, soundfont→L-501, RMVPE→X-601). **AC:** baseline recorded; zero unknown-license deps in `project.yml`/`vendor/`. | L-001 | S |
| L-008 | Leto | `vendor/README.md` intake process: permissive C/C++ only, license file + version pin + patches log; reference demucs.cpp/basicpitch.cpp/TinySoundFont intake. **AC:** process committed; P-201/P-301/P-501 reference it. | L-007 | S |
| L-009 | Leto | M0 merge dry-run + real: review gate, merge `leto/paul/jess`→`main`, tag `m0`, LOG `MERGED M0 → main @sha`, open M1, seed M1 queue. **AC:** `m0` tag exists; all agents rebase per AGENTS §3; M1 queue live. | all M0 | S |
| P-001 | Paul | `Engine/` skeleton: `EngineAPI` protocol + `MockEngine` (contract-valid fake PitchFrames/NoteTrack/bundle); `scripts/fixtures/gen.py` (seeded synthetic fixtures ≤1 MB: sweep, SATB mixture, click, silence, noise). **AC:** fixtures regenerate byte-identically; MockEngine passes schema tests; J-002/J-101 can consume immediately. | L-006 | M |
| P-002 | Paul | `Tests/Spikes/` harness: assertion helpers (pitch range 46.9–2093.75 Hz, confidence [0,1], finite samples, non-silence, shape); wire 5 spike stubs to harness with mock model. **AC:** spike harness runs on CI and passes with mock; ready for real models. | L-004, P-001 | S |
| P-003 | Paul | `Docs/ENGINE.md` v0: model table (SwiftF0, NanoPitch, demucs.cpp, basicpitch.cpp, silero-vad) with versions/licenses/export plan/RTF targets; read ACappellaSet, PawCT, windowed-roformer, SwiftF0 papers; list open questions. **AC:** ENGINE.md committed; export plan per model; benchmark plan matches §0 targets. | L-007 | M |
| J-001 | Jess | `App/` shell v0: SwiftUI TabView (Learn, Library, Theory, Ear, Settings) placeholders, navigation, design tokens, dark mode, accessibility labels. **AC:** app boots to tabs in CI build; no crashes; VoiceOver labels present. | L-003 | M |
| J-002 | Jess | MockEngine integration + Library stub + debug bundle inspector: consume `EngineAPI` mock, fake song list, render parts/stems/notes placeholders. **AC:** mock bundle renders; contract mismatch fails logic test; UI never blocked on real engine. | P-001, L-006 | S |
| J-003 | Jess | `Docs/UX.md` v0 + learner ribbon wireframe spec: cents scale, tolerance band, note name, octave toggle, sharp/flat colors, voiced state; focus-mix + grading + theory/ear flow storyboards; content schema stub. **AC:** UX.md committed; ribbon spec complete enough for J-101. | L-006 | S |
| J-004 | Jess | `Tests/Logic/` harness: cents conversion, Part enum round-trip, manifest/NoteTrack/PitchFrame schema validation tests (red→green with P-001). **AC:** `logic-tests` runs real tests (not placeholder); all green. | P-001, L-006 | S |

**Merge Gate M0:** L-001…L-009, P-001…P-003, J-001…J-004 `DONE`; `logic-tests` green;
`build-ipa` green (IPA artifact, no `@rpath`); contracts v0.0 ratified; queue live;
`m0` tagged; license baseline recorded.
**Device Demo M0:** install IPA via LiveContainer → app boots to 5 tabs → debug
inspector shows mock bundle → airplane mode on, app still boots. Log in QUEUE LOG.
**Parallelization M0:** Leto builds CI (L-003/L-004) while Paul writes MockEngine+fixtures
(P-001) and Jess builds shell against mock (J-001/J-002). Jess never waits for Paul;
Paul never waits for UI. Fire-and-continue: Leto push L-004 → dispatch build-ipa →
start L-005; Paul push P-001 → dispatch logic-tests → start P-002; Jess push J-001 →
dispatch build-ipa → start J-003.

---

## M1 — Live Pitch

**Open condition:** M0 merged. **CI jobs:** `swiftf0-spike`, `ribbon-spike` (D-19: renamed from `nanopitch-spike`; tests the D-17 MPM/YIN ribbon — NanoPitch weights banned),
`silero-vad-spike` become REAL (remove allow-failure at gate); `logic-tests`, `build-ipa`.
**Contract:** v0.1 (PitchFrame `engine_id`, `lookahead_ms`; LivePitchEngine facade).

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| P-101 | Paul | SwiftF0 ONNX (MIT, lars76/swift-f0): export/verify bundled model → `Engine/Pitch/SwiftF0Engine.swift` ORT session; 16 kHz resample (AVAudioConverter); 16 ms frames; `fmin/fmax` band filter; output PitchFrame {t,hz,confidence,loudness_db}. **AC:** `swiftf0-spike` green on sweep/synthetic-voice/silence fixtures; pitch within ±20c of synthetic truth; RTF logged; SHA in manifest. | P-002, L-005 | M |
| P-102 | Paul | NanoPitch C engine (smulelabs/NanoPitch): **verify LICENSE first (D7)**; if ship-safe, train small model (gru-size 64, ~200K params; data HF smulelabs/NanoPitch-PreExtract; train on Linux/CI or human machine — 6–8 h risk, use smaller/fewer epochs), export weights, compile `nanopitch.c/h` (mel+GRU+Viterbi, causal, 16 kHz, VAD) into `Engine/Pitch/NanoPitch`. **Fallback if license fails or training stalls:** vendor `sevagh/pitch-detection` (MIT) MPM/YIN as zero-lag ribbon source; record ruling. **AC:** license verdict in DECISIONS; `ribbon-spike` green (pitch+VAD; D-19 rename of nanopitch-spike — the tested engine is the D-17/D-19 vendored MPM/YIN ribbon, NanoPitch weights banned); RTF<0.1 native; fallback = default per D-17. | P-002, L-007 | L |
| P-103 | Paul | silero-vad ONNX (MIT): mic gating, <1 ms/30 ms chunk, manifest entry. **AC:** `silero-vad-spike` green; silence fixtures gated; voiced fixtures pass. | P-002, L-005 | S |
| P-104 | Paul | Live mic capture: AVAudioEngine input tap, `.playAndRecord`, headphone policy (voiceProcessing OFF for fidelity; ON for speaker mode), 1024@48k→16k ring buffer, audio-thread→engine-queue model, loopback latency hook. **AC:** simulated stream spike shows no drops; latency budget documented (<100 ms target); permission string verified; interruption handling. | P-101, P-103 | M |
| P-105 | Paul | `LivePitchEngine` facade per CONTRACTS v0.1: D-17 ribbon (vendored MPM/YIN; NanoPitch banned) = causal ribbon source; SwiftF0 = accurate grading source; Part range presets (bass E2–G3, baritone A2–D4, baritenor C3–F4, T2 E3–A4, T1 G3–E5; calibratable); confidence fusion. **AC:** facade returns contract PitchFrames; synthetic-stream unit test; ENGINE.md updated with measured RTF/latency. | P-101, P-102, P-104, L-102 | M |
| P-106 | Paul | Benchmark harness v1: F1@50c on synthetic fixtures + RTF/RSS logging → `Docs/BENCHMARKS.md`; CI bench job (non-blocking). **AC:** report generated; targets §0 stated; synthetic clean F1≥0.75. | P-105 | S |
| J-101 | Jess | Tuner ribbon UI (MockEngine first, real swap at merge): scrolling cents deviation, note name+octave, tolerance band ±50 default, sharp/flat color, voiced state, octave-equivalence toggle, part selector (range presets), dynamic type. **AC:** renders mock stream smoothly; cents→UI mapping unit tests; swaps to real engine with ZERO UI changes (contract). | J-003, P-001 | M |
| J-102 | Jess | Mic permission + audio session UX: prompt flow, denied state, headphone banner, input level meter, latency slider stub (real M4). **AC:** permission flows tested; interruptions (call/background) handled; no crash on deny. | P-104 | S |
| J-103 | Jess | Live pitch debug screen: raw hz/confidence/loudness plot, engine selector (NanoPitch/SwiftF0/fallback), RTF meter. **AC:** shows live frames; used in M1 device demo. | P-105 | S |
| J-104 | Jess | UX.md update: ribbon finalized; learner session storyboard (M4 prep). **AC:** committed; M4 flow spec ready. | J-101 | S |
| L-101 | Leto | CI: activate swiftf0/ribbon/silero spikes as real jobs; HF model caching in CI. **AC:** spikes green on merge candidate; cache hit verified. | P-101, P-102, P-103 | S |
| L-102 | Leto | Contract v0.1: PitchFrame `engine_id`/`lookahead_ms`, LivePitchEngine facade signature; additive only. **AC:** ratified; both lanes ack. | P-105 | S |
| L-103 | Leto | M1 merge + Device Demo checklist; tag `m1`; open M2; seed queue. **AC:** demo logged (sing→ribbon, latency subjective, octave toggle); `m1` tagged. | all M1 | S |

**Merge Gate M1:** P-101…P-106, J-101…J-104, L-101…L-103 `DONE`; swiftf0/ribbon/silero
spikes green; logic-tests green; build-ipa green; RTF/latency logged; NanoPitch license
verdict (or fallback) recorded; contracts v0.1.
**Device Demo M1:** sing into mic (headphones) → live note name + cents ribbon → toggle
octave equivalence → select Bass range → sing low, ribbon filters → debug screen shows
RTF. Log latency feel + RTF.
**Parallelization M1:** Paul: push P-101 → dispatch swiftf0-spike → start P-102 (independent).
Jess: push J-101 (mock) → dispatch build-ipa → start J-102/J-103 spec. Leto: push L-101 →
dispatch spikes → start L-102. P-102 training is long → fire it, continue P-103/P-104;
check training at checkpoint, not by waiting.

---

## M2 — Import & Separation — **CLOSED 2026-11-24 (D-38)**

**Open condition:** M1 merged. **CI jobs:** `separation-spike` REAL; `logic-tests`, `build-ipa`.
**Contract:** v1.0 (SongBundle manifest FROZEN, additive thereafter; progress/cancel callbacks).
**CLOSE-OUT:** the whole M2 stack is on `main`; the M2 gate run on `main` is green with
**ALL 8 jobs** (including `build-ipa`, which compiles the REAL binding + the REAL ALAC
writer with `SEPARATION_IMPORT_ENGINE` ON, and `logic-tests`, which runs the swapped
suite); contracts are at **v1.0.3**; `m2` is tagged. **The UX §10.2 device demo and the
D-30 Tier B sign-off were NOT done** — both are HUMAN actions; the demo (with its
device RTF/RSS/thermal numbers, P-603's standing ask) is seeded into M3 as **L-205**,
and the Tier B ask is recorded in **DECISIONS D-38**. Nothing about them is claimed as
complete. **D-37 STANDS:** no separation arm meets §8's device budgets on any measured
environment, so M2 separation is an OFFLINE/QUALITY-MODE job and the RTF gap belongs
to M6 (CoreML EP) — the miss is RECORDED, not papered over.

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| P-201 | Paul | Vendor demucs.cpp (MIT, sevagh) per L-008; port OpenMP→std::thread/GCD; Eigen NEON; C++17→Swift bridge `Engine/Separation/DemucsEngine`; convert htdemucs fp16 ggml weights (81 MB) via `scripts/models/` → HF manifest; two-stems (vocals/instrumental) first, 4-stem optional. **AC:** `separation-spike` green on synthetic mixture; finite/non-silent output; SDR sanity logged; RSS<1.5 GB chunked; RTF logged (device target ≤2× song length, stretch ≤1×). | P-002, L-005, L-008 | L |
| P-202 | Paul | Chunked overlap-add: 5–10 s windows, crossfade, streaming decode→process→write; thermal pacing (`ProcessInfo.thermalState`); cancellation; progress callbacks per contract. **AC:** 4-min synthetic processes without OOM; progress monotonic; cancel leaves no partial bundle; thermal pacing unit-tested with mock states; benchmark Muskey's shipping recipe (4.5 s windows / 1 s overlap / crossfade) vs our 5–10 s plan per D-25 — pick by measured SDR/RTF/RSS logged in BENCHMARKS.md. | P-201 | M |
| P-203 | Paul | Import/decode: AVAudioFile/ExtAudioFile MP3/FLAC/WAV/ALAC; security-scoped bookmarks; SR policy (D8: 44.1k); mono/stereo policy (D8); BLAKE3 source hash; manifest fields. **AC:** each format fixture imports; hash stable; manifest v1 populated. | P-201, L-203 | M |
| P-204 | Paul | ALAC stem writer + SongBundle assembler: `stems/<part>.m4a` (native ALAC encoder), `song.json` manifest v1, atomic bundle write, cache index. **AC:** bundle validates against CONTRACTS; ALAC decodes natively; sizes logged (~5–6 MB/min/stem). | P-202, P-203, L-203 | M |
| P-205 | Paul | Instrumental-presence logic (D9): always run two-stems; if instrumental stem near-silent → flag `hasInstrumental=false` (acapella); expose mode. **AC:** heuristic unit-tested; manifest flag correct on synthetic acapella vs mixed fixtures. | P-204 | S |
| J-201 | Jess | Import flow UI: document picker (MP3/FLAC), Files integration, progress screen (decode→separate→assemble), cancel, error states, recent imports. **AC:** end-to-end with mock then real; progress/cancel tested; accessibility. | P-001, J-001 | M |
| J-202 | Jess | Library + bundle detail: song list (title/duration/parts/confidence badge), inspector, storage usage, delete bundle. **AC:** persists (JSON index v0; D4); delete frees space; empty states. | P-204, J-201 | M |
| J-203 | Jess | Stem mixer/player: per-part faders (mute/solo/focus mix −12 dB others), transport (play/pause/seek/loop), AVAudioEngine multi-player sync. **AC:** plays real stems in sync; focus preset works; seek/loop stable; CPU logged. | P-204, J-202 | M |
| J-204 | Jess | Settings v1: audio (headphone policy, latency stub), storage (cache limit/delete all), models (manifest list/sizes/status), about/licenses (auto from vendor). **AC:** settings persist; licenses screen lists all shipped deps. | J-202, L-007 | S |
| L-201 | Leto | DECISIONS: persistence (D4: JSON index M2, GRDB M4), stem SR/channels (D8), bundle id (D3), HF name (D2), instrumental policy (D9). **AC:** rulings recorded. | — | S |
| L-202 | Leto | CI: separation-spike real; 81 MB weight cache; IPA size check vs core budget; artifact retention. **AC:** spike green; IPA size logged. | P-201 | S |
| L-203 | Leto | Contract v1.0: SongBundle manifest frozen — **`tuning_cents` REQUIRED at the freeze** (pre-staged per D-22 / v0.1.1 optional); progress/cancel callbacks; stem naming. **AC:** ratified; both lanes ack. | P-204 | S |
| L-204 | Leto | M2 merge + Device Demo; tag `m2`; open M3; seed queue. **AC:** demo logged (import real FLAC→stems→mixer; RSS/thermal/RTF from device); `m2` tagged. **→ DONE 2026-11-24 (D-38): the code gate is green on all 8 jobs and `m2` is tagged; the device-demo leg was DEFERRED to M3 (L-205) by the human's order — it was NOT run and is NOT claimed.** | all M2 | S |
| P-207 | Paul | Tuning-reference estimation at import (D-22): circular-mean spectral-peak estimator (±50c clamp, dettato `retune.py` approach), emit `tuning_cents` into song.json (C-2.1 optional field); weak salience or <10c → 0. **AC:** unit tests on synthetic detuned fixtures (±35c) recover the offset within ±5c; manifest field validates; estimator RTF trivial. | P-203 | S |
| J-205 | Jess | Tuning indicator UI (D-22): chip/banner when tuning offset matters ("this recording is +32c sharp — reference adjusted") + settings override; consumes C-2.1 `tuning_cents`. **AC:** indicator states unit-tested; override persists; no grading change until M4 wires J-401. | P-207, L-203 | S |
| J-206 | Jess | Device-metrics readout for the import path (L-204 gate AC + P-603): separation wall-time + source duration → RTF; PEAK resident footprint (Darwin `task_info` phys_footprint, sampled during import); thermal state at start/end. **AC:** metrics visible in the import/debug screen; RTF arithmetic + peak tracking are pure functions in PitchLogic with unit tests; Darwin sampler behind a seam with a test fake; no Engine/ changes, no contract change. | P-204 | S |
| J-207 | Jess | Runtime model download (D-34 §2 — the AGENTS §0 rail): URLSession fetch of the manifest entry → SHA256-verify → cache under the EXISTING scheme `<name>-<sha256[:16]>` (so `SwiftF0ModelStore.modelURL` keeps working) → Models-screen action + on-demand/first-run trigger; offline-safe after first fetch. **AC:** htdemucs (84 MB) downloads, verifies, and is locatable on device; failure states honest (no silent pass); pure verify/compare logic unit-tested. Fallback if delayed: human places the ggml file in the app's Files container — SHA256 still verified. | P-203, L-204 | M |
| J-208 | Jess | Real-engine swap seam (D-34 §3) for the import flow: construct the REAL engine (DemucsEngine) behind a factory; mock retained for previews/tests; ZERO UI change (J-105 precedent). Consumes C-9 `importedBundleID` (prefers the protocol; may derive from a stem URL's parent per C-9 rule 3). **AC:** an import through the real engine produces a bundle the library can list + the mixer can play; swap is one seam, no view changes; swap seam #1 (interim C-8 types → EngineCore re-export) still mechanical. | P-204, L-204 | M |
| P-208 | Paul | Numerical-parity spike harness (D-24, Muskey `--dettato-check` pattern): Python-exported reference tensors vs Swift/ORT outputs, tolerance-based compare wired into Tests/Spikes. **AC:** one engine parity-asserted end-to-end (SwiftF0 maps vs Python tensors on ≥3 fixtures); tolerance documented; harness reusable for P-307. | P-002, P-101 | M |

**Merge Gate M2:** P-201…P-205 (P-206 stretch excluded), P-207, P-208, J-201…J-205,
L-201…L-204 `DONE`;
separation-spike green; logic-tests green; build-ipa green; RSS/thermal/RTF logged;
contracts v1.0; D2/D3/D4/D8/D9 ruled.
**Device Demo M2:** import a real SDA FLAC → watch staged progress → vocals/instrumental
stems appear → mixer: solo vocals, focus mix, mute instrumental → loop a section →
check storage usage. Log RTF/RSS/thermal. **→ DEFERRED TO M3 by D-38 (the human's order
so M2 could close); the steps are UNCHANGED and are seeded as L-205. The M2 demo rides
along with the M3 demo — same device, same weights, one trip, both results.**
**Parallelization M2:** Paul: push P-201 → dispatch separation-spike → start P-203 decode
(independent of separation). Jess: build J-201/J-202 against mock bundle → swap real at
P-204. Leto: rule D-items early so lanes don't stall. (P-206 moved to M6 by D-31 —
never an M2 item; X-task to Leto if demucs.cpp misses §0 targets badly enough to
warrant pulling the eval forward.)

---

## M3 — Per-Voice Note Tracks (the hard R&D milestone) — **CLOSED 2026-11-27**

**THE CLOSE (L-304, under D-48):** the gate run **45910600056@b24ce9a** is
**GREEN** — 9 jobs, 8 blocking, 1 informational (pitch-bench v1) — with
**`basicpitch-spike` and `bench-v2` BOTH BLOCKING**; **`m3` is TAGGED** at
`b24ce9a`; **M4 is OPEN** below with its board seeded from the M4 table below.
**P-304 is WAIVED (D-50) and CARRIED INTO M4; the M2+M3 device demo is EXPLICITLY
WAIVED (D-51) — it was NOT RUN, so neither M2 nor M3 is device-verified and
AGENTS §8's device numbers remain UNMEASURED.**

**Open condition:** ~~M2 merged~~ **MET** (M2 closed + `m2` tagged, D-38). **CI jobs:
`basicpitch-spike` REAL; bench v2; `logic-tests`, `build-ipa`.
**Also carried in:** **L-205** — the M2 device demo (UX §10.2) + the device RTF/RSS/thermal
numbers, deferred from M2 by D-38. Run it with the M3 demo.
**Contract:** v1.1 (NoteTrack metadata, correction overlay, optional salience).
**Honesty:** heuristic assignment + score alignment ship here; fine-tuned per-singer
separation is post-v1 (X-301/X-302 prep only). Expect bleed; show confidence.

> ### ⚠️ EXPLICIT WAIVER — P-304 (the MusicXML parser + the DTW aligner)
>
> **P-304 IS WAIVED FOR M3 AND CARRIED INTO M4.** The engine side of score
> alignment — the minimal Swift MusicXML parser, the DTW score→audio aligner,
> and the `score.musicxml` bundle entry — **DOES NOT SHIP IN M3.**
>
> - **WHAT STILL SHIPS:** Jess's J-304 **consumer** side (the score import +
>   the alignment review UI) ships the honest
>   `ScoreImportError.parserUnavailable` state, so the no-score path is
>   unaffected. **Nothing claims that score alignment works.**
> - **WHY:** the M3 window is the human's D-48 close-out; a parser + DTW
>   aligner landed blind (no local Swift toolchain, CI-only verification)
>   would put an **unverified feature** into the milestone rather than an
>   honest gap.
> - **IT IS NOT DROPPED:** the **P-304 row stays OPEN** on the board and moves
>   into **M4** (see the M4 section below).
> - **THE M3 CLAIM IS:** *"per-part note tracks + the salience + the correction
>   overlay"* — **NOT** "score alignment works" and **NOT** "voice assignment
>   works on real acapella" (the numbers are synthetic: macro part accuracy
>   **1.000** on the frozen chord and **0.988953** on the moving progression,
>   whose **STEADY** frames are **1.000** and whose **TRANSITION** frames are
>   **0.4074074074074074** — **both** are reported) and **NOT** "perfect 5-way
>   separation" (AGENTS §11 — the app is designed for bleed).
> - **THE RULING IS D-50** (DECISIONS.md), recorded so the waiver is a decision,
>   not a chat note.
>
> ### ⚠️ EXPLICIT WAIVER — the device demo (L-205 + J-210): **NOT RUN**
>
> The M2 + M3 device demo was **NOT RUN** (it needs an iPhone 12 Pro Max, the
> 84 MB `htdemucs` weights and a human). It is waived **explicitly** under
> D-48 §4 — never a silent omission. **Consequences, recorded:** **M2 is NOT
> device-verified and must never be described as such**; **M3 is NOT
> device-verified either**; AGENTS §8's device budgets (RTF / peak RSS /
> thermal) remain **UNMEASURED** — every separation and note-tracking number in
> `Docs/BENCHMARKS.md` is a **runner / dev-box number**; and the rows that
> depend on a device reading (J-206, J-207, L-205, J-210) stay **open**. The
> in-app honesty copy must not imply a device-verified separation quality.



| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| P-301 | Paul | Vendor basicpitch.cpp (MIT, sevagh) + ort-builder minimal ORT (trim ops, weights→.c/.h); C++20 bridge; per-stem note events → NoteTrack {start_s,end_s,midi,confidence}; Part range filter; min-duration/hysteresis cleanup. **AC:** `basicpitch-spike` green on mono+poly synthetic fixtures; onset/offset within 50 ms on synthetic; RTF logged; binary size reduced. | P-204, L-008 | L |
| P-302 | Paul | Multi-f0 salience: basic-pitch polyphonic salience (primary) OR Cuesta-style CNN (license-verify; fallback basic-pitch) → per-frame pitch candidates+salience. **AC:** synthetic SATB fixture shows 3–5 peaks; peak-picking unit test. | P-301 | M |
| P-303 | Paul | Voice assignment engine: Viterbi/HMM over candidates; costs = range prior + melodic smoothness (≤~240c/frame) + cross-part ordering (bass<baritone<baritenor<T2<T1, no-crossing) + harmonic plausibility; subset handling; unison→low confidence flag. **AC:** synthetic 5-voice assignment ≥70% frames (clean); real acapella logged honestly; per-note confidence; ADOPT grouper-style note-level embedding + distinct-tracks decode heuristics WITH voice priors (C-6.1 range presets, bass-lowest, no-crossing) per D-21.3; optionally fine-tune a small note transformer on clean synthetic SATB (X-301). Never ship NC grouper weights. | P-302, P-105 | L |
| P-304 | Paul | Score-informed alignment hook: MusicXML import (D10: minimal Swift parser for note events), DTW align score→audio salience/note track, snap NoteTrack when confidence high; `score.musicxml` in bundle; manual-correction API. **AC:** synthetic score+audio aligns ≤50 ms; alignment improves assignment on synthetic; optional (no score→heuristic only). **→ WAIVED FOR M3 (D-50) — CARRIED INTO M4.** The engine side does NOT ship in M3; Jess's consumer ships the honest `parserUnavailable` state; **nothing claims score alignment works**; the row stays OPEN. | P-303, L-303 | L |
| P-305 | Paul | NoteTrack v1 metadata: per-note confidence, part-presence per phrase, unison flags, engineVersion; SwiftF0 `segment_notes` cross-check vs basic-pitch; disagreement metric. **AC:** schema v1.1 ratified; cross-check metric logged. | P-301, P-101 | M |
| P-306 | Paul | Benchmark harness v2: note onset/offset F1, part-aware macro F1 (PawCT-style), multi-f0 P/R/F1 on synthetic + local real fixtures → BENCHMARKS.md honest report. **AC:** report committed; real part-aware F1 stated without overclaim; part-AGNOSTIC and part-AWARE metrics reported separately, citing dettato's Dagstuhl ChoirSet row (onset 55.9 / frame 82.0 / offset 44.4 — RESEARCH Addendum A.1) as the external part-agnostic reference point; targets §0. | P-303, P-304 | M |
| X-301 | Paul | **STRETCH, non-gating:** Synth SATB data pipeline spec + prototype: hymn MIDI/MusicXML → OpenUtau/DiffSinger/NNSVS (license-checked voicebanks) → 5 stems+mix+church IR (pyroomacoustics/pedalboard) → power-set subsets → training manifest. NC-data ban enforced. **AC:** spec + 1 synthetic song end-to-end on Linux/CI; license verdicts; training deferred post-v1. | P-303, L-007 | XL→split |
| X-302 | Leto | **STRETCH, non-gating:** per-singer model evaluation memo (SepACap/jaCappella MRDLA/HTDemucs fine-tune on synth data); license verification; post-v1 pursue/drop ruling. **AC:** memo in DECISIONS; no shipping without license+bench. | X-301 | M |
| J-301 | Jess | Per-part piano roll UI: scrolling canvas, notes colored by part, confidence shading, unison badge, part toggles, zoom, tap note→detail. **AC:** renders real NoteTrack; smooth on 4-min song; accessibility; ADOPT Muskey notes-UX patterns reimplemented AGPL-safe (D-26): static pages + moving line + split-half page turn, click-note-to-seek, drag-to-region-loop, arrows transpose, piano-roll/tab/sheet views. | P-305, J-202 | M |
| J-302 | Jess | Part calibration + correction UI: per-song range editor (presets+custom), part rename, assignment correction (drag note to part/delete/split) → corrected NoteTrack overlay (additive). **AC:** corrections persist; re-grade uses corrected track; correction-op unit tests. | P-303, J-301 | M |
| J-303 | Jess | UltraStar .txt import/export logic module + tests (Jess lane per AGENTS). **AC:** round-trip NoteTrack↔UltraStar lossless within schema; logic-tests green; export playable in external UltraStar player (manual check). | P-305, L-006 | M |
| J-304 | Jess | Score import + alignment review UI: import MusicXML, show aligned score vs detected, accept/reject, manual nudge. **AC:** flow works with P-304; no-score path unaffected. | P-304, J-301 | M |
| L-301 | Leto | Contract v1.1: NoteTrack metadata, correction overlay schema, optional salience; additive. **AC:** ratified; ack. | P-305 | S |
| L-302 | Leto | CI: basicpitch-spike real; extend synthetic SATB fixture generator; bench v2 job. **AC:** green; fixtures ≤1 MB. | P-301, P-001 | S |
| L-303 | Leto | DECISIONS: MusicXML parser (D10), assignment confidence thresholds (D12), score alignment optional-not-required for grading. **AC:** rulings. | — | S |
| L-304 | Leto | M3 merge + Device Demo; tag `m3`; open M4; seed queue. **AC:** demo logged (per-part piano roll on real song; correct a note; export UltraStar; honest F1); `m3` tagged. | all M3 | S |
| P-307 | Paul | Port dettato transcriber to ONNX + Swift (D-21 candidate): spectrogram front end in vDSP; peak picking ported from Apache-2.0 Python; thresholds onset .25 (voice2 .30) / offset .30 / frame .40; confidence = onset prob; 88 keys × 2 voices; parity-tested vs Python maps via P-208. Benchmark vs basicpitch.cpp per D-21 — **NO grouper/drums weights (NC)**. Log A14 RTF/RSS; adoption threshold: import RTF ≤ ~3× song length → dettato primary, else basicpitch.cpp fast path + dettato optional download. **AC:** parity within documented tolerance; benchmark report committed; RTF/RSS logged honestly. | P-301, P-208 | L |
| P-308 | Paul | Retune-before-transcribe (D-22): consume `tuning_cents`; when |tuning| ≥ 10c retune IN MEMORY (dettato `retune.py` approach: resample pitch+time, process, map times back) — stored audio never mutated. **AC:** detuned synthetic (±35c) transcribes with retune ≈ true-pitch quality; times mapped back within tolerance; unit tests. | P-207, P-307 | M |
| P-309 | Paul | **OPTIONAL, license-gated on X-310:** evidence-repairer-style note repair (drop wrong notes, fix onsets/ends, add missed notes) using the clean evidence weights; ELSE simple cleanup (drop low-conf notes, fix boundaries, merge same-pitch notes within 30 ms — grouper-decode heuristics, D-21.3). **AC:** repair improves onset/offset F1 on synthetic; the fallback path ships regardless of X-310 outcome. | P-307, X-310 | M |

**Merge Gate M3:** P-301…P-306, J-301…J-304, L-301…L-304 `DONE` (X-301/X-302 stretch
excluded); basicpitch-spike green; logic-tests green; build-ipa green; BENCHMARKS v2
honest report; contracts v1.1; D10/D12 ruled. **P-304 IS WAIVED FOR M3 AND CARRIED
INTO M4** (D-50 — see the waiver block in the M3 header above); the M2+M3 device
demo (L-205 + J-210) is **NOT RUN** and explicitly waived (D-51).
**Device Demo M3:** import real SDA song → 5-part piano roll with confidence shading →
tap a wrong note → drag to correct part → import hymn MusicXML → alignment improves →
export UltraStar .txt → play in external player. Log honest assignment quality.
**Parallelization M3:** Paul: P-301 → dispatch basicpitch-spike → start P-302; P-303 is
the long pole → Jess builds J-301/J-302 against mock NoteTrack meanwhile. X-301 fires
as background prep, never blocks gate. Leto rules D10/D12 early.

---

## M4 — Learner Mode & Grading — **CLOSED 2026-11-29** (the M4 gate run is green; `m4` is tagged) — **its open continuation rows are PAUSED for R1 (2026-12-11, D-70); it RESUMES after R1 with the new architecture**

**Open condition:** ~~M3 merged~~ **MET** (M3 closed, the gate run green, `m3` tagged).
**CI jobs:** scoring `logic-tests` suite expanded; session
fixture; `build-ipa`. **Contract:** v1.2 (SessionResult, GradingConfig, transposed note-track mapping).

**M4 RULINGS (D-53…D-58, 2026-11-27 — all RULED, none re-opening M3):**
D-53 the weights policy (`nmp.onnx` stays Tier C; sideload unaffected; a
commercial build excludes-or-replaces; **X-401 opened** — non-gating for M4,
GATING for L-602; no new Tier C weights in M4) · D-54 the grading confidence +
honesty policy (confidence REPORTED, never a weight; UNASSIGNED excluded
VISIBLY; steady vs transition reported SEPARATELY on the M3 template;
synthetic-only labelled) · D-55 the GRDB pin (`7.6.1`, MIT, tools-6.0 manifest,
wired by Leto, CI-proven static @92be390) · D-56 the device-demo gate policy
(ONE human trip covering M2+M3+M4 legs; run-or-explicitly-waive; D-51 §5 stands)
· D-57 the sequencing (P-304 merged INTO M4 @f159290; J-406 EARLY in Jess's
sequence; P-404 filed) · D-58/L-401 **CONTRACTS v1.2 RATIFIED** (C-17 the
adoption gate + the pinned Agreement metric — Paul's measured finding answered;
C-18 SessionResult; C-19 GradingConfig; C-20 transposition/tempo/latency).

**CARRIED IN FROM M3:** **P-304 — the MusicXML parser + the DTW aligner** (WAIVED for
M3 by D-50, **not dropped**). **DONE AND MERGED INTO M4** (paul→main #23
@f159290, run 46063008723@a65d0f8 — D-57; its measured numbers are pinned in
`ScoreAlignmentTests`), and its end-state lane migration is **J-406** (the
Jess-lane score-contract typealias, lands EARLY in Jess's M4 sequence). The
gate gains TWO rows the rulings filed: **P-404** (the C-17 corroboration branch
in the aligner's `used` predicate — M4-gating) and **X-401** (the Tier C
replacement path — non-gating here, GATING for L-602). **The engine-side score
types are NAMESPACED under `ScoreContract.*` with the IDENTICAL JSON
(C-13.1/C-13.2); `CONTRACTS.md` is now v1.2 (D-58).**

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| J-401 | Jess | Scoring engine (pure Swift): cents deviation; tolerance ±50 default (±25/±10 presets); octave-equivalence fold; onset grace 80–120 ms; sustain (continuous in-tune ms); vibrato tolerance (mean-centered ±extent); breath gate (loudness_db/RMS); per-note {hit,coverage,sustain,centsDev}; phrase aggregation; golden-note bonus; A–F grade + heatmap; configurable weights. **AC:** ≥30 unit tests (silence, octave error, vibrato, late onset, breath); deterministic; property test: closer pitch→higher score; grading MUST consume `tuning_cents` (D-22) — include a detuned-recording unit test proving a faithful singer is never marked flat. | P-305, J-101 | L |
| J-402 | Jess | Learner session flow: select song+part → focus mix → count-in → live ribbon over scrolling reference → real-time hit feedback → post-session grade (per-phrase, heatmap, sustain) → retry/loop weak phrases. **AC:** end-to-end with real engine; interrupt/resume; weak-phrase loop works. | J-401, P-401, J-203 | L |
| J-403 | Jess | Latency compensation: loopback calibration (play click→mic detect→offset) + manual slider; applies to grading alignment. **AC:** synthetic loopback offset within ±10 ms; slider persists per device. | P-104, J-401 | M |
| J-404 | Jess | History & progress: GRDB (MIT, per D4) sessions table (song/part/date/grade/metrics), trends chart, best/worst phrases, export session JSON. **AC:** persists+migrates; trends render; delete session. | J-402, L-201 | M |
| J-405 | Jess | Customization settings: tolerance, octave equiv, vibrato, onset grace, grade weights, guide level, count-in, metronome. **AC:** all persist; scoring reads config; config-effect tests. | J-401 | S |
| P-401 | Paul | Grading-grade pitch path: SwiftF0 accurate stream (176 ms lookahead OK post-hoc) for scoring; NanoPitch for ribbon; time-align both to bundle timeline; aligned PitchFrame batch for session. **AC:** alignment offset stable; grading uses SwiftF0; ribbon NanoPitch; consumes J-403 offset. | P-105, J-403 | M |
| P-402 | Paul | Reference playback sync + key/tempo: sample-accurate stem sync (AVAudioEngine scheduling), seamless loop, AVAudioUnitTimePitch shift **with NoteTrack transposition/time-scale mapping so grading stays aligned**. **AC:** key/tempo shift keeps grading aligned; loop seamless; drift <20 ms over 4 min; confirm varispeed pitch compensation = −12·log2(speed) semitones on top of any key change (Muskey-verified, RESEARCH Addendum A.2.8). | P-204, J-203 | M |
| P-403 | Paul | Session recording (optional, local-only, default OFF): mic→ALAC for replay, aligned to session, deletable. **AC:** optional/off default; replay aligns; delete purges; privacy copy. | P-401 | S |
| L-401 | Leto | Contract v1.2: SessionResult, GradingConfig, transposed NoteTrack mapping. **AC:** ratified; ack. | J-401, P-402 | S |
| L-402 | Leto | CI: scoring logic-tests expanded; synthetic sung-stream-vs-reference session fixture; build-ipa green. **AC:** green. | J-401 | S |
| L-403 | Leto | M4 merge + Device Demo; tag `m4`; open M5; seed queue. **AC:** demo logged (sing bass part→grade→history→shift key +2→re-sing→still aligned); `m4` tagged. | all M4 | S |

**Merge Gate M4:** J-401…J-405, P-401…P-403, L-401…L-403 `DONE`; scoring logic-tests green;
spikes green; build-ipa green; contracts v1.2. ⇒ **CLOSED (2026-11-29, L-403): every row
DONE (the +P-404, +J-406, the carried P-304), Leto's review CLEAN, the gate run green,
`m4` TAGGED.**
**Device Demo M4:** full learn-a-part loop: pick Bass → focus mix → count-in → sing →
live hits → grade A–F + heatmap → retry weak phrase → view history trend → shift key +2 →
re-sing → grade still aligned. Log latency compensation result. ⇒ **EXPLICITLY WAIVED at
the gate close (D-56) — NOT RUN; the human ask stays OUTSTANDING. M2, M3 AND M4 ARE NOT
DEVICE-VERIFIED; AGENTS §8's device numbers remain UNMEASURED; no device number may ever
be fabricated (D-51 §5). J-206/J-207/L-205/J-210 + the M4 device legs (P-402's <20 ms/4 min
drift, P-403's replay leg, J-403's route token) ride the ONE outstanding human trip.**
**Parallelization M4:** Jess owns the long pole (J-401→J-402). Paul: P-402 key/tempo
alignment is independent → fire build, continue P-401/P-403. Leto: expand CI fixtures
while Jess writes scoring tests.

---

## R1 — Song-side Accuracy Rescue — **OPEN 2026-12-11** (SOLO: Leto; M4/M5 PAUSED)

**Why this milestone exists (the human's report, 2026-12-11):** *"up to M4 the
app/engines/architecture work, EXCEPT the most important feature — song-side
note recognition fails badly on real SDA a cappella recordings. The mic-side
input tracking works well. Notes from the SONG are missed almost completely."*
**M5 is HALTED**; M4's continuation rows are PAUSED; no further milestone work
proceeds until this is fixed. **The failure is DOWNSTREAM of separation** — the
instrumental-stripping bypass is DONE and did not fix it — so **R1 does not
re-litigate separation.**

**Open condition:** none — R1 opens immediately (D-70). **CI jobs:** the
existing spikes stay green; **R1 adds its own real-audio bake-off job at
R-22**. **Contract:** **v1.4 (additive)** at R-22 — the winner's inputs and
outputs are pinned, never a breaking change to v1.3.

**The human's priorities, in order (D-70):** (1) **recall FIRST** — notes
recognised as completely as possible from the song; (2) separating the voices
is **SECOND**; (3) the **SONG is the primary reference**, the hymn score is a
**SECONDARY AID** only; (4) **personal use** — licences deprioritised (D-68's
`PERSONAL_RESEARCH_STACK`); (5) a **TRUTHFUL VISUAL REPRESENTATION** is wanted
**even if the note extraction stays imperfect**.

**The architecture is a hypothesis until R-22 measures it (D-70 §2):**
- **PRIMARY hypothesis:** mix → **per-part separation** (jaCappella MRDLA/XUMX,
  SepACap) → **monophonic pitch per stem** (SwiftF0 + Praat-style
  autocorrelation cross-check) → notes. *The mic-side monophonic tracker
  already works well — give it monophonic input.*
- **FALLBACK A:** **recall-first polyphonic ensemble** on the mix (dettato +
  evidence repairer ∪ Silvet ∪ Melodia ∪ Basic Pitch → merge/dedupe →
  confidence-weighted NoteTrack; keep the hypotheses, let confidence + manual
  correction absorb false positives).
- **FALLBACK B:** **CQT / harmonic-salience** spectrogram + lasso-to-select-a-line
  → a monophonic tracker follows that line.
- **SECONDARY AID:** score alignment (MusicXML + DTW) **only when a score
  exists**; a missing score degrades to **detection**, never to failure.
- **IMMEDIATE HATCH:** external analysis import (MIDI / MusicXML / CSV from
  Melodyne / RipX / AnthemScore / Sonic Annotator) — local, offline at runtime.
- **The winner is ruled at R-22** and may be **none** of the three above.

**The engine verdict to adopt (D-70 §3):** **dettato is PRIMARY; Basic Pitch is
a fast fallback only.** Evidence: dettato's published Dagstuhl ChoirSet row
(onset 55.9 / frame 82.0 / offset 44.4 vs MuScriptor's 14.4 / 80.7 / 11.5),
2 voices per key (unison), tuning estimation + retune (≥10 cents off A440), the
evidence repairer (adds missed notes, repairs boundaries), performance-timing
MIDI. Basic Pitch has **no comparable choral evidence**, is **failing in our
own bench** (P-306) and is **TIER C (D-46)**. **P-307 is promoted to gating
for R1.** **dettato's limits, recorded plainly: max 2 notes on the same key; no
metre and no downbeat; CPU cost — the author's figure is 15 s of clip → 87 s on
a laptop CPU, model load included.**

**R1's acceptance (D-70 §4 — MEASURED ON REAL AUDIO):** on the hand-labelled
excerpt, **note recall ≥ 0.80 at ±50 cents / ±100 ms onset tolerance** and
**voiced-time coverage ≥ 0.90**, **reported per part**. **If a target is
unreachable, the real number is reported and an amended target is ruled — a
number is never faked.** **A visual salience view ships** so the app is usable
regardless of detection quality. **Every number is environment-labelled
(runner / dev-box / device); no device result is fabricated (D-51 §5).**

**The two rows that come first (D-70 §6):** **R-01 (GROUND TRUTH)** and **R-02
(STAGE INSTRUMENTATION)** — they are the only two that can say whether the
notes were **never found** or were **found and then thrown away** by the
assignment / range-filter stages. Everything else is downstream of that answer.

**Scope and rules for this milestone:**
- **D-67** — Leto writes `Engine/**`, `App/**`, `Features/**`, `Tests/**`,
  `Models/**`, `scripts/models/**`, `vendor/**` during R1 on `leto`, with
  `leto:`-prefixed commits **that name the lane**. **The deviation ends with
  R1.** **NO SUBAGENTS** (AGENTS §1).
- **D-68** — GPL/AGPL/NC components permitted **in the personal build only**,
  behind **`PERSONAL_RESEARCH_STACK`**; **D-30's tiers, D-45, D-46 and L-602's
  commercial-exclusion path stay intact and switchable; no provenance record is
  deleted.**
- **D-69** — **CoreML/ANE + desktop preprocessing allowed**; the CPU-first rule
  is relaxed **for R1 only** and **a working ONNX CPU fallback path is kept**.
- The board is edited **only** through `Scripts/queue.py`; the LOG is rebuilt
  programmatically with every existing line carried through.

**Merge Gate R1:** R-01…R-23 `DONE`; **the bake-off table (R-22) exists and is
measured on the REAL excerpt**; the R1 acceptance numbers are met **or an
amended target is ruled with the real number**; the salience view ships;
**PLAN.md + CONTRACTS.md (additive) carry the winning architecture**;
`Docs/RESEARCH.md` / `Docs/ENGINE.md` / `Docs/BENCHMARKS.md` carry the
measured report; `r1` is tagged; **M4 resumes with the new architecture and M5
stays halted until the human agrees.**

---

## M5 — Theory & Ear Training — **PAUSED for R1 (2026-12-11, D-70); opened 2026-11-29 at the `m4` tag by L-403**

**Open condition:** M4 merged. **CI jobs:** theory `logic-tests`; notation offline check;
synth logic test (soundfont via HF, not git); `build-ipa`.
**Contract:** v1.3 (ExerciseSpec, GlossaryEntry, SynthRequest {notes, transposition, timbre, JI/ET}).

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| J-501 | Jess | Theory engine (D5: pure Swift core v0 — pitch-class sets→triad/7th/inversion/roman numeral, Krumhansl-Schmuckler key, meter from score/beat hint; tonal.js JavaScriptCore optional later). **AC:** unit tests on hymn-like progressions; key/chord labels correct on fixtures; no network. | P-305, L-501 | M |
| J-502 | Jess | Notation UI: OSMD+VexFlow (BSD/MIT) bundled offline in WKWebView; render SATB from NoteTrack→generated MusicXML or imported score; **clickable glyphs→glossary popover** (treble/G clef, bass/F clef, key/time sig, accidentals, ties, dots, dynamics); highlight current phrase on playback. **AC:** renders in airplane mode; tap glyph shows explanation; highlight syncs; ADOPT the Muskey notation/page-turn patterns (D-26-safe, same as J-301); prefer real hymn metre from P-304 over the 4/4-every-bar + sixteenth-rounding fallback (Muskey fallback only when no metre source exists). | J-501, P-304 | L |
| J-503 | Jess | "Arrange the notes" exercise: drag note blocks onto staff to reconstruct a song phrase; validate against actual harmony/melody; hints (range, chord tones); scoring. **AC:** generated from any bundle; validation correct; hints work. | J-501, J-502 | M |
| J-504 | Jess | Ear training / chord completion: pick chord from song → play N−1 voices (stems or P-501 synth) → user sings missing → grade via J-401; variants: octave up/down, different keys (re-synth transposed), interval drills, functional scale-degree drills; **JI/ET toggle** (barbershop JI: maj3 −14c, 5th +2c, dom7 −31c). **AC:** exercises generate from bundle; grading reuses J-401; JI/ET changes target cents correctly; octave variants fold. | J-401, P-501, P-502 | L |
| J-505 | Jess | Content pack v0: ≥20 glossary entries (in-house/PD/CC-BY text), ≥10 exercise templates, PD hymn metadata (title/key/meter/parts; hymnals/CyberHymnal/Hymnary — license-checked, no copyrighted scans in git); BarbershopTags link-out policy (D11). **AC:** content schema + items committed; per-item license audit. | L-501, J-502 | M |
| P-501 | Paul | Reference tone synth: TinySoundFont (MIT) + soundfont (D6: FluidR3 GM / GeneralUser GS / CC0 — license verdict L-501; choir GM52/53); render SATB from NoteTrack transposed/time-scaled; per-voice solo/mix. **AC:** synth renders chord fixtures; transposition exact; RTF trivial; soundfont license recorded; size logged; HF-hosted not git. | L-501, L-005 | M |
| P-502 | Paul | Chord/phrase audio extraction: pull chord segments from stems for "separate→together→omit one" flow; shift via AVAudioUnitTimePitch or signalsmith-stretch (MIT) quality mode. **AC:** extraction aligns to NoteTrack; omit-one mixes correct; shift quality acceptable. | P-204, P-501 | M |
| P-503 | Paul | **OPTIONAL, non-gating:** beat/tempo hint when no score (simple flux/autocorrelation Swift; avoid GPL madmom; beat-this license-check if used, D11). **AC:** tempo ±5% on click fixtures; deferrable. | P-203 | S |
| L-501 | Leto | DECISIONS: soundfont license (D6), tonal.js vs Swift theory (D5), beat estimator (D11), content policy BarbershopTags link-out vs intake (D11). **AC:** rulings; zero unknown licenses shipped. | — | S |
| L-502 | Leto | Contract v1.3: ExerciseSpec, GlossaryEntry, SynthRequest. **AC:** ratified; ack. | J-501, P-501 | S |
| L-503 | Leto | CI: theory logic-tests; MusicXML-generation logic test; synth logic test (minimal SF2 fixture or HF download); notation offline render verified in Device Demo (WKWebView snapshot hard in CI). **AC:** green; soundfont not in git. | J-501, P-501 | S |
| L-504 | Leto | M5 merge + Device Demo; tag `m5`; open M6; seed queue. **AC:** demo logged (theory view key/chords; tap treble clef→glossary; ear training hear 3 voices sing bass→grade; transpose key); `m5` tagged. | all M5 | S |

**Merge Gate M5:** J-501…J-505, P-501…P-502 (P-503 optional), L-501…L-504 `DONE`;
logic-tests green; spikes green; build-ipa green; offline notation verified; content
license audit clean; contracts v1.3; D5/D6/D11 ruled.
**Device Demo M5:** open imported hymn → Theory tab shows key + chord labels → tap
treble clef → glossary explains G-clef → "arrange the notes" exercise → Ear tab: hear
T1/T2/baritone, sing bass to complete chord → grade → toggle JI → transpose key +3 →
re-sing. Log offline render + grading.
**Parallelization M5:** Jess: J-501→J-502 long pole; Paul: P-501 synth independent →
fire, continue P-502. Content (J-505) can proceed in parallel with notation. Leto rules
D5/D6/D11 at M5 open so no stall.

---

## M6 — Acceleration, Polish & Port Preflight

**Open condition:** M5 merged. **CI jobs:** all spikes green; Linux compile job; Android
NDK compile job (compile-only); `build-ipa` RC. **Contract:** v1.4 (final additive).

| ID | Owner | Task & AC | Deps | Size |
|---|---|---|---|---|
| P-601 | Paul | CoreML EP: same ONNX models, explicit registration, fp16, STFT/iSTFT kept in vDSP outside model; CPU fallback always; per-model EP routing policy. **AC:** implement the D-23 split-at-GRUs strategy (conv/attention on CoreML/ANE; GRUs via Accelerate/BNNS — CoreML runs GRUs slow; ONNX Runtime CPU GRU is fine, M1–M5 stay single-graph); CoreML path green on macOS runner + device demo; speedup logged (target ≥3× separation, ≥2× pitch); accuracy delta ≤1% F1 / ≤0.3 dB SDR. | P-105, P-201 | L |
| P-602 | Paul | Quantization + minimal build: int8 dynamic for MatMul/transformer models; conv fp16 first; ort-builder ORT format + weights→.c/.h; per-model size/accuracy table. **AC:** size −≥30% where applicable; accuracy delta logged; manifest updated. | P-601, P-301 | M |
| P-603 | Paul | On-device benchmark report (human-assisted A14 run): RTF/RSS/thermal/battery all models vs CI runner → BENCHMARKS.md final; regression gates. **AC:** report committed; budgets met or Leto-ruled exceptions. | P-601, P-602 | M |
| P-604 | Paul | Optional heavy model manager: RMVPE (~180 MB, X-601 license), windowed-roformer (if P-206 positive) as user-selectable downloads with license+size labels; engine auto-selects best available fallback chain. **AC:** download/verify/delete flows; fallback chain documented. | P-206, X-601, L-005 | M |
| P-605 | Paul | **STRETCH, license-gated on X-310 (PENDING):** BS-RoFormer-SW CoreML quality-mode separation (Muskey's shipping stack, D-26-clean re-implementation only); benchmark vs demucs.cpp/windowed-roformer. **AC:** evaluation report in BENCHMARKS.md; swap proposal ONLY via a DECISIONS ruling. | P-601, X-310 | L |
| P-206 | Paul | **STRETCH, non-gating (moved from M2 per D-31):** windowed-roformer (MIT, Smule) ONNX export (replace FlexAttention with additive window+sink mask bias), fp16, benchmark vs demucs.cpp. **AC:** evaluation report in BENCHMARKS.md; swap proposal only via DECISIONS (Leto). | P-601, P-201 | L |
| X-601 | Paul | RMVPE/FCPE weight license verification + optional offline reference pitch integration if OK. **AC:** verdict in DECISIONS; if OK spike+manifest; if not SwiftF0 remains reference. | L-007 | M |
| J-601 | Jess | Model manager UI: list (size/license/status), download/delete, storage budget, core-vs-optional labels, offline guarantee copy. **AC:** flows work; airplane-mode after download verified. | P-604, J-204 | M |
| J-602 | Jess | Polish & accessibility: VoiceOver throughout, dynamic type, contrast, haptics, onboarding (import→pick part→sing), empty/error states, iPad layout bonus. **AC:** accessibility audit pass; onboarding tested. | J-402, J-504 | M |
| J-603 | Jess | Settings v2: advanced (EP selector CPU/CoreML, threads, thermal mode, quality-vs-speed), export bundle (share sheet local-only), diagnostics (bench results, local logs). **AC:** persist; diagnostics useful for device debugging. | P-603, J-204 | S |
| J-604 | Jess | Content pack v1: more glossary/exercises, ≥20 PD hymns metadata + optional PD MusicXML, ear-training curriculum levels. **AC:** content audit; curriculum coherent. | J-505 | M |
| L-601 | Leto | Port preflight audit: Engine/ has no UIKit/SwiftUI; C/C++ core compiles Linux (CI job) + Android NDK (CI compile-only); platform shim doc (audio I/O per platform); ORT SPM vs C API portability note → ARCHITECTURE.md. **AC:** Linux compile green; NDK compile green or documented blockers; port section committed. | P-602 | M |
| L-602 | Leto | Release candidate: v1.0.0-rc, CHANGELOG, license screen final, privacy manifest (no data collected), IPA artifact, sideload instructions, App Store readiness memo (GPL/NC audit, encryption export = none). **AC:** RC IPA produced; audits clean; memo committed. | all M6 | M |
| L-603 | Leto | Final license & privacy audit: every shipped dep verified; no NC-trained weights; no runtime network except model download; mic purpose string; recording default OFF. **AC:** audit in DECISIONS; zero violations; Apache-2.0 NOTICE attribution present for any dettato-derived code/weights (D-26.2); no NC weights shipped (grouper/drums banned, D-21.3); no Muskey-derived code shipped (D-26.1). | L-602 | S |
| L-604 | Leto | M6 merge + **v1.0.0 tag** + human handoff (full demo script); post-v1 backlog appended (§End). **AC:** v1.0.0 tagged; backlog in PLAN; queue closed for v1. | all M6 | S |

**Merge Gate M6:** P-601…P-604, X-601, J-601…J-604, L-601…L-604 `DONE`; all spikes green;
logic-tests green; build-ipa green; Linux/NDK compile green; bench report; license+privacy
audits clean; contracts v1.4.
**Device Demo M6 (full app):** import → separate → per-part notes → learn bass → grade →
history → theory → ear training → switch CoreML EP (faster) → download optional RMVPE →
airplane mode everything works → export bundle locally. Log speedup + battery.
**Parallelization M6:** Paul: P-601→P-602→P-603 chain; Jess: J-601/J-602/J-604 independent
of CoreML → fire builds, continue content/polish. Leto: L-601 port compile jobs fire
early (independent), audits last.

---

## End matter

### Open decisions for Leto (rule at M0/M1 open; record in DECISIONS.md)

| ID | Question | Proposal |
|---|---|---|
| D1 | Queue/branch naming confirmed? | `main/paul/jess/leto`, QUEUE.md per AGENTS §2 |
| D2 | HF model repo name/visibility | `thesagezm/pitchnotes-models`, public (permissive models, no CI token) |
| D3 | Bundle id + iOS min + signing intent | `com.thesagezm.pitchnotes`, iOS 16.0, sideload first (App Store later) |
| D4 | Persistence | JSON index M2; GRDB (MIT) M4 for history |
| D5 | Theory engine | **RULED (D-59, 2026-11-29): pure Swift core; tonal.js MIT optional accelerator, never a dependency** |
| D6 | Soundfont | **RULED (D-60, 2026-11-29): TinySoundFont MIT SHIP (code); the SF2 font is separate and UNVERIFIED ⇒ the reference voice rides the ALAC stems / pure DSP; no font in git** |
| D7 | NanoPitch LICENSE | Verify at P-102; fallback sevagh/pitch-detection MPM/YIN (MIT) ribbon |
| D8 | Stem SR/channels | 44.1 kHz; mono voice stems, stereo instrumental (save space) |
| D9 | Instrumental detection | Always two-stems; near-silent instrumental → acapella flag |
| D10 | MusicXML parser | Minimal Swift parser (note events only), avoid deps |
| D11 | Beat estimator + content policy | **RULED (D-61, 2026-11-29): madmom BANNED; beat_this license UNKNOWN ⇒ not shipped; plain Swift flux/autocorrelation; BarbershopTags link-out until verified** |
| D12 | Assignment thresholds + score requirement | Confidence thresholds tuned on synthetic; score alignment OPTIONAL boost, never required for grading |

### Risk register

| R | Risk | Mitigation / fallback | Owner |
|---|---|---|---|
| R1 | demucs.cpp too slow / OOM on A14 | two-stems only; htdemucs-6s 53 MB; windowed-roformer (P-206); overnight BGProcessingTask quality mode; chunk+thermal pace | Paul |
| R2 | SwiftF0 176 ms lookahead feels laggy on ribbon | NanoPitch causal ribbon (P-102); fallback sevagh MPM/YIN zero-lag; SwiftF0 grading only | Paul |
| R3 | NanoPitch license/training stalls | D7 fallback ribbon; SwiftF0-only acceptable; record ruling | Paul/Leto |
| R4 | Part assignment F1 low on real recordings | score alignment (P-304) + correction UI (J-302) + confidence display; grade on corrected/score track; honest benchmarks | Paul/Jess |
| R5 | Unison passages inseparable | flag unison, low confidence; target-speaker extraction is post-v1 research; do not promise | Paul |
| R6 | Model/dataset license unknown | verify-before-use (L-007); fallbacks listed; NC data banned; Leto audit every merge | Leto |
| R7 | QUEUE.md merge conflicts (3 chats) | per-agent sections, append-only LOG, tiny queue-only commits, Leto resolves | Leto |
| R8 | CI macOS minutes / IPA size / static link | path-filtered triggers, spike caching, ort-builder minimal, @rpath check, Leto owns | Leto |
| R9 | Thermal throttling long imports | chunk+pace, thermalState, BGProcessingTask, progress UI | Paul/Jess |
| R10 | Copyright (hymnal scans, tags, real songs) | PD/CC-BY/in-house only; link-out; real songs local-only never committed; Leto content audit | Jess/Leto |
| R11 | dettato CPU cost on A14 unknown (laptop CPU 5.8× RT is a warning) | D-21 threshold gate at P-307; transcriber-only/fp16/hop levers; basicpitch.cpp stays fast path; optional-download pattern (P-604) | Paul |
| R12 | dettato limits: max 2 voices per key (3+ unison singers drop voices); no metre/downbeat | Our assignment layer flags unison (D-12/R5); metre from score when present (P-304); 4/4 fallback documented honestly (Muskey pattern) | Paul |
| R13 | Author-self-reported benchmarks; brand-new single-author upstreams (dettato, Nov 2026) | Reproduce via kobimusic/dettato-benchmark; pin versions + SHA256; mirror weights to our HF repo (D-20); Apache-2.0 NOTICE attribution (D-26) | Leto |

### Out of scope for v1 (post-v1 backlog, L-604 appends)

- Fine-tuned per-singer separator (SepACap/HTDemucs on synth SATB — X-301/X-302 prep done).
- Target-speaker extraction for unison (VoiceFilter-Lite/SpeakerBeam research).
- Full Android/Linux apps (M6 does compile-only port preflight).
- Automatic lyrics ASR on singing (manual lyrics + LRC import first; whisper.cpp optional later).
- SAM-Audio prompted separation (watch for distilled mobile variants).
- App Store distribution (sideload first; L-602 readiness memo).
- Cloud sync / social features (violates offline constraint — never).

### Session bootstrap reminder (every chat)

AGENTS §10: identify yourself → fetch/checkout your branch → read AGENTS, QUEUE (your
section + BLOCKED + LOG top), PLAN (current M), CONTRACTS, DECISIONS (last 10), RESEARCH
if models → rebase if milestone merged → check BUILD_PENDING → claim next TODO → small
commits, push each, fire CI and continue → end with handoff notes. **If it isn't in the
repo, it didn't happen.**

### Suggested first claim order

- **Leto:** L-001 → L-002 → L-003 → L-004 → L-005/L-006/L-007 (parallel) → L-008 → gate L-009.
- **Paul:** P-003 (read research) → P-001 (MockEngine+fixtures) → P-002 (spike harness).
- **Jess:** J-003 (UX spec) → J-001 (shell) → J-002 (mock integration) → J-004 (logic tests).

*Leto opens M0 by seeding QUEUE.md from the M0 table (L-002). Start with Leto.*
