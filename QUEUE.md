# QUEUE.md — PitchNotes-iOS task board

> The ONLY task board (AGENTS.md §2). Every agent: edit ONLY your own section,
> append to LOG (newest at TOP). Queue edits are tiny standalone commits
> (`queue: <claim/done/build> <task-id>`) — never bundled with code, pushed immediately.
>
> **THE BOARD WAS ROTATED on 2026-11-27 (D-49).** The closed M0/M1/M2/M3 history
> (983 lines / 598 KB) is archived **VERBATIM** in **`Docs/QUEUE-ARCHIVE.md`** —
> search it by task ID (`P-303`, `J-301`, `X-219`, …) or by `LOG`. **This board
> carries the LIVE work only.** The human owner asked for the rotation: *"the old
> one seems to be filled"*. Nothing was deleted; every closed row is still findable.

Task row format (one line per task, keep it short):

```
- [P-014] DOING | swiftf0 ONNX spike on macOS runner | branch:paul | dep:— | build:<run-url>@<sha> | ac:spike asserts pitch+confidence on 3 fixtures | note:<handoff/next-step>
```

- IDs: `P-###` Paul, `J-###` Jess, `L-###` Leto, `X-###` cross-cutting (Leto assigns owner).
- Status lifecycle: `TODO → DOING → REVIEW → DONE`, plus `BLOCKED(reason)`;
  `BUILD_PENDING` is a *flag on the row*, never a reason to stop working.
- `ac:` = acceptance criteria. A task without `ac:` is not claimable; write one first.
- `note:` = handoff. EVERY finished task ends with a note telling the next reader
  exactly what exists, where, and what's next.
- Max one DOING coding task per agent; unlimited pending CI builds (tracked on the
  row via `build:`, not in your head).

---

## Milestone: M3 — Per-Voice Note Tracks (Leto maintains this header + gate status)

- Status: **CLOSED** (opened 2026-11-24 by Leto at L-204; closed 2026-11-27 by
  Leto at L-304 under **D-48** — the human's order that Leto finishes M3 itself).
  **M3 CLOSED: the code gate is GREEN with BOTH `basicpitch-spike` AND `bench-v2`
  BLOCKING (run 45910600056@b24ce9a), `m3` IS TAGGED, and M4 IS OPEN below.**
  **M2 CLOSED** (the whole M2 stack is on `main`, the M2 gate run was green with all
  8 jobs, contracts were at v1.0.3, `m2` is tagged).
- Contract: **v1.1.1** on `main` (D-47's additive gaps: C-15 `corrections/song.json`,
  C-16 `corrections/score.json`, the C-13.2 optional `partMapping`, C-11's optional
  split confidence, the MusicXML document type + the two exported UTIs in `project.yml`).
- Gate (PLAN.md M3): P-301…P-306, J-301…J-304, L-301…L-304; `basicpitch-spike` green
  AND blocking; `logic-tests` green; `build-ipa` green; BENCHMARKS v2 honest report;
  D10/D12 ruled; `m3` tagged. **P-304 is WAIVED (D-50) and CARRIED INTO M4; the
  M2+M3 device demo is EXPLICITLY WAIVED (D-51) — it was NOT RUN.**
- **Honesty rail for this milestone (AGENTS §11 — binding):** heuristic assignment +
  score alignment ship here; fine-tuned per-singer separation is post-v1 (X-301/X-302
  prep only). **Do NOT promise perfect 5-way separation** — design for bleed (focus
  mixes, confidence, note-track grading, score alignment) and say so in the UI.
- **THE M2 DEVICE DEMO (L-205) rode along with the M3 one (J-210) — ONE trip, and
  it was NOT RUN.** M2 is NOT device-verified and must never be described as such —
  and neither is M3.
- **THE D-30 TIER B SIGN-OFF IS OUTSTANDING — TWO weight sets only:** `htdemucs`
  (D-30) and the `dettatto` transcriber/evidence weights (D-45). **`nmp.onnx`
  (basic-pitch) IS TIER C (D-46) and NO sign-off can promote it** — MAESTRO +
  MedleyDB-pitch (CC BY-NC-SA 4.0) and iKala (academic-only EULA) were training
  data. That blocks COMMERCIAL DISTRIBUTION only: not the M3 code path, not `m3`,
  not sideloading. **Do not stall on it.**
- **THE DEVICE DEMO (J-210 / L-205) — HUMAN, NOT RUN, EXPLICITLY WAIVED (D-51).**
  It needs an iPhone 12 Pro Max, the 84 MB `htdemucs` weights and a human: real
  SDA FLAC import → staged progress → cancel leaves NO partial bundle → re-import →
  VOCALS/INSTRUMENTAL → mixer (solo / focus mix / mute / fader glide) → seek +
  region loop → a detuned recording shows the tuning offset AND the ribbon
  reference adjusts → the 5-part roll with confidence shading → correct a note →
  import a hymn MusicXML → alignment improves → export UltraStar `.txt` → **play
  it in an external UltraStar-family player** → storage + delete → airplane mode
  AFTER the one-time model download. **LOG THE DEVICE RTF / PEAK RSS / THERMAL —
  the only source of AGENTS §8's device numbers.** It was NOT run, so **AGENTS
  §8's device budgets remain UNMEASURED** and every number in `Docs/BENCHMARKS.md`
  is a runner / dev-box number. **D-51 forbids any fabricated device result.**
  The rows that need a device (J-206, J-207, L-205, J-210) stay **OPEN**.

### M3 gate checklist — row → evidence (Leto keeps this current)

| row | status | evidence |
|---|---|---|
| P-301 basicpitch.cpp + the REAL spike | DONE (merged) | `basicpitch-spike` real, 24 checks — run 45513314284@426dd45 (Paul's row); the job is now BLOCKING and green on `main` (45904236220@c3f245e, 45910600056@b24ce9a) |
| P-302 multi-f0 salience | DONE (merged) | local EngineCore 245/245 (Paul's row) |
| P-303 voice assignment engine | **DONE (merged)** | Paul's measurement 344/344 frames, macro part accuracy 1.000 (his Python mirror + the committed artifact); the Swift test is in and the fixture `satb5_prog_22050.wav` is committed (sha 5ea7b042…) |
| P-304 MusicXML parser + DTW | **WAIVED — explicitly (D-50)** | Jess's consumer side is in and ships the honest "parser not in this build" state; **CARRIED INTO M4 as an OPEN row** |
| P-305 NoteTrack v1.1 metadata + cross-check | DONE (merged) | the cross-check artifact + its Swift mirror test |
| P-306 bench v2 (the honest report) | **DONE** | the harness `Tests/Spikes/bench_v2.py` + `bench_report_v2.json`; the `bench-v2` job is GREEN and now BLOCKING (45906329503@2d6f50e, 45910600056@b24ce9a); the human-readable section is `Docs/BENCHMARKS.md` §5.3 |
| J-301 per-part piano roll | DONE (merged) | run 45893306197@c944d79 (logic-tests + build-ipa green) |
| J-302 calibration + correction overlay | DONE (merged) | + D-47's device-local nudge (J-302 in Jess's lane, under D-48) |
| J-303 UltraStar codec | DONE (merged) | the round-trip unit tests are in the green run |
| J-304 score review UI | DONE (merged) | the CONSUMER side; its engine side (P-304) is waived |
| L-301 contract v1.1 | DONE | CONTRACTS v1.1.1 on `main` (D-47) |
| L-302 CI (the real basicpitch job + bench v2) | DONE | both jobs exist, are REAL and are **BLOCKING** as of b24ce9a |
| L-303 D10 / D12 / the score-alignment reading | DONE | D-39, D-40, D-41, D-42 in DECISIONS.md |
| L-304 the M3 close | **DONE** | the gate run 45910600056@b24ce9a is GREEN with both flipped jobs blocking; `m3` is tagged; M4 is open below |

### M3 explicit waivers (D-48 §5 — a waiver is NEVER a silent scope drop)

- **[P-304] WAIVED (D-50) — the MusicXML PARSER + DTW ALIGNER (the engine side of
  score alignment) does NOT ship in M3.** Jess's J-304 consumer ships the honest
  `ScoreImportError.parserUnavailable` state, so the no-score path is unaffected and
  **nothing claims that score alignment works**. **CARRIED INTO M4** (it stays on
  the board as an open P-304 row — it is NOT dropped).
  **Why:** the M3 window is the human's D-48 close-out; a parser + DTW aligner
  landed blind (no local Swift toolchain, CI-only verification) would put an
  unverified feature into the milestone rather than an honest gap. The M3 claim is
  therefore **"per-part note tracks + the salience + the correction overlay"** — and
  **NOT** "score alignment works" and **NOT** "perfect 5-way separation".
- **[THE DEVICE DEMO] WAIVED (D-51) — the M2+M3 device demo was NOT RUN.** It needs
  an iPhone 12 Pro Max, the 84 MB `htdemucs` weights and a human. **M2 is NOT
  device-verified and neither is M3; AGENTS §8's device RTF / peak RSS / thermal
  remain UNMEASURED.** No device number may ever be fabricated. The rows stay open.

---

## Milestone: M4 — Learner Mode & Grading (opened 2026-11-27 at the `m3` tag, by L-304)

- Status: **CLOSED (2026-11-29, by L-403).** Both lanes merged
  (`paul`→`main` #25 @9840992, `jess`→`main` #26 @7e8dcdd), Leto's review of
  every REVIEW row is CLEAN, the **L-402 scoring-suite gate is FLIPPED TO
  BLOCKING**, and the M4 gate run is GREEN with the whole suite — **`m4` IS
  TAGGED at the gate SHA and M5 IS OPEN below.** **M3 is CLOSED** — the code
  gate is green, `m3` is tagged, the waivers are D-50 (P-304) + D-51 (the
  device demo).
- **M4 RULINGS ARE IN (D-53…D-58, 2026-11-27):** the weights policy (D-53 —
  `nmp.onnx` stays Tier C; sideload unaffected; a commercial build excludes or
  replaces; **X-401 opened**, non-gating for M4, GATING for L-602), the grading
  confidence + honesty policy (D-54 — confidence is REPORTED, never a weight;
  UNASSIGNED excluded VISIBLY; steady vs transition reported separately on the
  M3 template; synthetic-only labelled), the GRDB pin (D-55 — 7.6.1, MIT, wired
  by Leto), the device-demo gate policy (D-56 — ONE human trip covering the
  M2+M3+M4 legs together; run-or-explicitly-waive; never fabricate), the
  sequencing (D-57 — P-304 merged INTO M4 @f159290, J-406 EARLY in Jess's
  sequence, P-404 filed), and **CONTRACTS v1.2 RATIFIED (D-58/L-401 @5b36be8:
  C-17 the adoption gate + the pinned Agreement metric — Paul's measured finding
  answered; C-18 SessionResult; C-19 GradingConfig; C-20
  transposition/tempo/latency)**.
- Contract: **v1.2** — RATIFIED @5b36be8. Additive over v1.1.1; every
  pre-existing file's on-disk `contractVersion` string is unchanged.
- CI: **the L-402 session fixtures are LANDED and ALWAYS blocking** (11
  scenarios in `Tests/Sessions/`, deterministic generator + integrity gate with
  a verified negative, @d0cf3c3); **the scoring-suite gate is FLIPPED TO
  BLOCKING (2026-11-29, L-403) — `continue-on-error` is REMOVED and J-401's
  suite IS on `main` (77 `func test` declarations in
  `Tests/Logic/Tests/PitchLogicTests/Scoring/`, the AC is ≥ 30), so the gate is
  REAL from the M4 gate run onward**; `basicpitch-spike` + `bench-v2` stay
  BLOCKING and `pitch-bench` v1 stays the ONLY allow-failure job
  (informational by design); `build-ipa` is green WITH GRDB 7.6.1 linked (run
  46067454452@92be390 — the D-55 static-link proof: otool -L shows system deps
  only) and WITH PlaybackKit in the app target (run 46200996645@d486ba5 — the
  X-402 compile proof, GREEN 9/9).
- **CARRIED IN FROM M3: [P-304]** — the MusicXML parser + the DTW aligner.
  **DONE AND MERGED INTO M4** (paul→main #23 @f159290, evidence run
  46063008723@a65d0f8; D-57). Its follow-up **[P-404]** (the C-17 corroboration
  branch in the aligner's `used` predicate) is filed below and is M4-GATING.
  **Its end-state lane migration is [J-406]** (the Jess-lane score-contract
  typealias) and lands EARLY in Jess's M4 sequence (D-57 §2).
- **Merge Gate M4 (PLAN.md verbatim + the D-57/D-58 additions):** J-401…J-405,
  P-401…P-403, L-401…L-403, the carried **P-304 (DONE)**, **J-406** and
  **P-404** `DONE`; scoring logic-tests green (the scoring-suite gate flipped to
  BLOCKING); spikes green (`basicpitch-spike` + `bench-v2` stay BLOCKING;
  `pitch-bench` v1 stays informational); build-ipa green; contracts v1.2.
- **THE GATE CHECKLIST (row → evidence), as of 2026-11-29:**
  J-401 DONE (the Scoring engine, 77 test methods) · J-402 DONE (the session
  flow + the real transport) · J-403 DONE (the latency calibrator) · J-404 DONE
  (the GRDB history, the D-55 pin `exact: "7.6.1"`) · J-405 DONE (the settings)
  · J-406 DONE (the ScoreContract typealias) · P-401 DONE (the grading pitch
  path) · P-402 DONE (the reference playback + the C-20 transform; the
  <20 ms/4 min drift is the D-56 leg) · P-403 DONE (the optional recorder) ·
  P-404 DONE (the C-17 corroboration branch) · P-304 DONE (merged in M4) ·
  L-401 DONE (contracts v1.2 — BOTH lanes acked: Paul's ack + Jess's
  2026-11-27T23:01Z ack; the L-006 precedent never triggered) · L-402 DONE (the
  fixtures in + the gate FLIPPED + the gate run GREEN) · L-403 DONE (the close
  itself — the gate run, the `m4` tag and the M5 open). **THE GATE RUN IS
  `46310250951@b644f6c` GREEN 9/9 (the ONE main push; the identical tree was
  proven on `leto` first — run 46281107440@b644f6c GREEN 9/9).**
  **THE DEVICE LEG IS EXPLICITLY WAIVED (D-56) — the human ask stays
  OUTSTANDING; M2, M3 AND M4 ARE NOT DEVICE-VERIFIED.**
- **Device Demo M4 (PLAN.md, verbatim):** full learn-a-part loop: pick Bass →
  focus mix → count-in → sing → live hits → grade A–F + heatmap → retry weak
  phrase → view history trend → shift key +2 → re-sing → grade still aligned. Log
  latency compensation result. **Per D-56: ONE human trip is asked for, covering
  the M2+M3+M4 legs together (J-210 + L-205 + this loop); at gate time the leg
  is RUN (logged verbatim in the rows) or EXPLICITLY WAIVED with the human ask
  outstanding; no device number may ever be fabricated (D-51 §5 stands).**
- **THE M4 DEVICE LEG IS EXPLICITLY WAIVED AT THE GATE CLOSE (D-56, 2026-11-29):
  IT WAS NOT RUN.** The leg needs a human with an iPhone 12 Pro Max and the
  84 MB `htdemucs` weights — no agent can stand in for it. **The human ask
  stays OUTSTANDING** (the ONE trip still covers the M2 + M3 + M4 legs
  together). **THEREFORE: M2 IS NOT DEVICE-VERIFIED, M3 IS NOT DEVICE-VERIFIED,
  AND M4 IS NOT DEVICE-VERIFIED — AGENTS §8's device RTF / peak RSS / thermal
  remain UNMEASURED, and EVERY number in `Docs/BENCHMARKS.md` is a RUNNER /
  dev-box number.** **NO device number may ever be fabricated (D-51 §5).** The
  rows that need a device — **J-206, J-207, L-205, J-210** — stay **OPEN** so a
  human with the device can still run them and log the truth; the M4 rows that
  still owe a device number (P-402's <20 ms/4 min drift, P-403's replay leg,
  J-403's route-token seam) ride the SAME trip.
- **THE TIER C EXCLUSION POLICY IS RECORDED (D-53 §3 — X-401 OPEN):** the
  basic-pitch `nmp.onnx` weights are **TIER C** (MAESTRO + MedleyDB-pitch are
  CC BY-NC-SA 4.0 and were TRAINING data; iKala is academic-use-only) — **NO
  human sign-off can promote them.** A **COMMERCIAL** build MUST exclude them
  or ship a replacement (**X-401** — the dettato port (Tier B + sign-off), a
  clean synthetic-SATB retrain (Tier A by construction), or exclusion; **X-401
  is NON-GATING for M4 and GATING for L-602**). The M4 code path, `m4` and
  sideloading are **UNAFFECTED**; the in-app licenses screen states the NC
  provenance and **NEVER says "clean"**.

### M4 board — PLAN.md's M4 table, VERBATIM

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

---

## Milestone: M5 — Theory & Ear Training (opened 2026-11-29 at the `m4` tag, by L-403)

- Status: **OPEN** (opened by Leto at L-403 the moment `m4` was tagged). **M4 is
  CLOSED** — the gate run is green with the flipped scoring-suite gate blocking,
  `m4` is tagged, and the device leg is EXPLICITLY WAIVED (D-56) with the human
  ask outstanding. M2 is NOT device-verified, M3 is NOT device-verified and M4
  is NOT device-verified; AGENTS §8's device numbers remain UNMEASURED.
- **CARRIED IN AND STILL OPEN, VISIBLY:** the **ONE device trip (D-56 —
  J-210 + L-205 + the M2/M3/M4 device-only legs)**; the **Tier B sign-off**
  (htdemucs D-30 + the dettatto/evidence weights D-45); **X-401** (the Tier C
  replacement path for the basic-pitch weights — non-gating for M4, **GATING for
  L-602**); **L-602** (the App Store memo gap); and the law of §11 — **never
  promise perfect 5-way separation**.
- Contract: **v1.3** — NOT YET RATIFIED (L-502's job this milestone).
- **Merge Gate M5 (PLAN.md verbatim + the D-57/D-58 additions):** J-501…J-505,
  P-501…P-502 (P-503 optional), L-501…L-504 `DONE`; logic-tests green; spikes
  green; build-ipa green; offline notation verified; content license audit
  clean; contracts v1.3; D5/D6/D11 ruled.
- **Device Demo M5 (PLAN.md, verbatim):** open imported hymn → Theory tab shows
  key + chord labels → tap treble clef → glossary explains G-clef → "arrange
  the notes" exercise → Ear tab: hear T1/T2/baritone, sing bass to complete
  chord → grade → toggle JI → transpose key +3 → re-sing. Log offline render +
  grading. **Per D-56: ONE human trip is asked for, covering the M2+M3+M4+M5
  legs together; at gate time the leg is RUN (logged verbatim in the rows) or
  EXPLICITLY WAIVED with the human ask outstanding; no device number may ever
  be fabricated (D-51 §5 stands).**

### M5 board — PLAN.md's M5 table, VERBATIM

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

---

## Paul (Paul edits ONLY this section)

_— M0/M1/M2 rows are closed: see `Docs/QUEUE-ARCHIVE.md` (search by task ID) —_

- [P-402-FIX] **DONE — run 46200996645@d486ba5 GREEN 9/9** (BUILD_PENDING cleared) | PlaybackKit never compiled on a Mac until X-402 wired it — the compile proof peeled MY defects five layers deep (API → type conversion → missing imports → a missing node attach → dictionary-order nondeterminism) | branch:paul | dep:X-402 | build:**46200996645@d486ba5 GREEN 9/9** (final) · 46200444514@ae562a5 RED — layer 5 (attach fix WORKED — 3/4; Dictionary order) · 46199843485@29bd497 RED — layer 4, RUNTIME · 46195852105@97b6e10 RED — layer 3, test import ONLY · 46195276522@82cdde7 RED — layer 2 · 46114959956@130c131 RED — layer 1 · 46194055410@2bcfd3c RED (the pre-fix rebase, same two jobs) | ac:the PlaybackKit swift-test step compiles + the smoke tests pass; X-402's compile proof goes green — **MET** | note:**THE DEFECTS WERE ALL MINE; Leto's wiring was correct every time.** The five fixes on `paul`: **1.** `playerTime(forNodeTime: AVAudioTime(hostTime:))` (the documented API — @ac15d5b); **2.** `Double(AVAudioTime.sampleTime)` (Int64) + the test target's declared DIRECT EngineCore dependency (@97b6e10); **3.** the tests' own `import AVFoundation` (@29bd497) — from this layer the SOURCE compiled and build-ipa stayed GREEN; **4.** `engine.attach(lane.timePitch)` before connecting (AVAudioEngine asserts on unattached nodes — also pre-empted the mixed-rate refusal) (@ae562a5); **5.** DETERMINISTIC stem iteration (keys sorted by rawValue — the `mixedSampleRates(existing, rate)` error's meaning must not depend on hash order; laneOrder/parts deterministic too) (@d486ba5). Reasoning-verified per layer; each CI run was the proof — the layer-by-layer shrink (compile → compile → compile → run → 3/4 → 4/4) is on the record above. **FOR LETO: X-402's compile proof now passes END TO END from `paul` @d486ba5 (the app-target build AND the package's own swift-test step) — the wiring can re-proof/merge from this branch; nothing in project.yml/CI needs to change. PlaybackKit's CI surface is no longer red-by-design.**
- [P-310] **DONE — run 46205295646@40c4ecb GREEN 9/9** (the bench-v2 job included) | `bench_v2.py` gains a THIRD reported input: the P-304 score fixture `satb5_prog_score.musicxml` — the C-17 Agreement(score, truth) RECOMPUTED independently in Python (the harness's own cross-check discipline: a second implementation of the pinned metric that goes red if it ever disagrees with the Swift tests' pinned numbers) + the Swift-pinned alignment evidence CITED (not recomputed — the aligner stays ONE implementation) | branch:paul | dep:P-304,P-404 | build:**46205295646@40c4ecb GREEN 9/9** | ac:the report carries the score family; the recomputed agreement matches the Swift-pinned 1.000000; `--assert` fails on drift; the committed report regenerated; bench-v2 job green — **MET** | note:**MEASURED: the RAW score agrees with the synthesis truth at 1.000000 (20/20 score notes, 20/20 truth notes)** — matching the Swift-pinned `before` exactly; the parsed shape is pinned too (5 parts · 4 measures · 96 BPM · 20 notes · span 0.0–10.0 s). The harness parses the MusicXML itself (note-events-only: divisions/tempo/time/alter honoured) and implements C-17's metric verbatim (same-midi integer, NO octave fold, both intervals extended by ±0.25 s before the overlap test, one-to-one greedy, two-sided Dice, 0 when either side is empty). **THE ALIGNER IS NOT RE-IMPLEMENTED** — the Swift-pinned evidence (bar map 7.0 ms vs the 50 ms AC, confidence 0.990145, 688/688 vs 672/688 = the 16 transition frames, `used=TRUE` via D-58's corroboration branch) is CITED with provenance (D-33's one-semantic rule). New asserts: the family present/non-empty; agreement == 1.000000 and 20/20 both sides; the parsed shape; the cited bar-map error within its AC; the cited frame counts show the improvement. The committed `bench_report_v2.json` is regenerated; the CI job's own "agnostic"/"aware" key scan is unaffected (`score_alignment` matches neither) and the dettato citations stay. Docs: BENCHMARKS §5.4 + the v1.13 change-log row. **ONE SELF-FOUND BUG (honest): my first bar-map assert was `abs(error − ac) >= 0` — always true; the harness caught it, it is now `error > ac`.**
- [P-301] DONE (merged to `main`) | basicpitch.cpp (MIT, sevagh) vendored + the REAL spike runner + the manifest entry + the mono/poly fixtures | branch:paul | dep:P-204,L-008 | build:45513314284@426dd45 (the real job, 24 checks) | ac:`basicpitch-spike` green on mono+poly synthetic fixtures; onset/offset within 50 ms; RTF logged | note:the code + the REAL runner are on `origin/paul`; the manifest entry carries D-46's TIER C wording
- [P-302] DONE (merged to `main`) | Multi-f0 salience: the per-frame pitch posterior + the peak picker + the C ABI's salience output + the five-voice SATB fixture | branch:paul | dep:P-301 | build:local EngineCore 245/245 | ac:synthetic SATB fixture shows 3–5 peaks; peak-picking unit test | note:the peak options are `minimum_salience 0.3`, local-max window 2 semitones
- [P-303] DONE (merged to `main` @c3f245e) | Voice assignment engine: the frame DP + the no-crossing ordering + the subset handling + the unison rule + the temporal beam Viterbi + D-41 §1's confidence | branch:paul | dep:P-302,P-105 | build:45897044406@4c77d52 (green snapshot) + the gate run 45910600056@b24ce9a | ac:≥70 % of the frames correctly assigned on the clean synthetic fixture (Paul measured 344/344 = 1.000); the Swift test asserts the Swift engine agrees with the committed Python mirror | note:PAUL'S CODE + THE SWIFT TEST are both on `main` (`VoiceAssignment.swift`, the committed artifact `Tests/Spikes/Fixtures/assignment_satb5.json` with TWO cases: the frozen chord 344 frames + the MOVING progression 688 frames). **THE MISSING PIECE HAD BEEN THE FIXTURE, NOT THE CODE** — `satb5_prog_22050.wav` was registered in `gen.py` but never committed; **LETO GENERATED AND COMMITTED IT UNDER D-48 @4c77d52** (352,844 B, sha 5ea7b042…). The moving progression's macro part accuracy is **0.988953** — but its **STEADY** frames are **1.000** and its **TRANSITION** frames are **0.4074074074074074**: **both** are reported (`Docs/BENCHMARKS.md` §5.3). **This is a SYNTHETIC number and NOT a real-acapella claim.**
- [P-304] DONE (on `origin/paul` @9438212 + the FIX @a65d0f8 — the M4 lane snapshot, merged by Leto INTO M4 per D-52 §7) | Score-informed alignment hook: the MusicXML parser + the DTW aligner + the `score.musicxml` bundle entry | branch:paul | dep:P-303,L-303 | build:46063008723@a65d0f8 **GREEN (all 9 jobs incl. logic-tests + build-ipa)** · 46060847003@9438212 (RED — logic-tests only: the C-13.2 JSON pin tripped a MEASURED macOS-vs-Linux double repr difference, 0.82 prints "0.81999999999999995" on macOS and "0.82" on Linux; fixed @a65d0f8) · 46055748633@bd4b5a5 (GREEN, the WIP files) | ac:synthetic score+audio aligns ≤50 ms; alignment improves assignment on synthetic | ac-met:**MEASURED + PINNED (EngineCore 316/316 locally, docker swift:6.0 — the 300 baseline + 16 new ScoreAlignmentTests):** bar-map max error **7.0 ms** (the AC is ≤ 50 ms), the alignment confidence **0.990145** (≥ D-41 §4's 0.70 gate), the score-informed frames **688/688** vs the heuristic's **672/688** — the score fixes EXACTLY the 16 transition frames; the ADOPTED branch of D-47 §9 demonstrated on a 60 BPM variant of the same truth (before 0.615385 → after 1.000000 ⇒ used=TRUE, 18.3 ms, 687/688). **SYNTHETIC fixtures only — not a real-acapella claim.** | note:**WHAT EXISTS (all on `origin/paul`):** `Engine/Sources/EngineCore/Transcription/ScoreAligner.swift` (the audio chroma = the MODEL'S salience candidates — no FFT in the portable core; the pitch-presence-only banded DTW, the salience is never a weight, C-12; the MEASURED duration-anchored warp — a path-read bar map is 58 ms and FAILS the AC, plain LSQ 23 ms, the anchor 7.0 ms; binned ≤ 2000 frames a side) + the WIP pair from bd4b5a5 (`MusicXMLScoreParser.swift`, the namespaced `ScoreContract.*` types with the IDENTICAL JSON, D-52 §4) + the fixture `Tests/Spikes/Fixtures/satb5_prog_score.musicxml` **DERIVED by `scripts/fixtures/gen.py` from `BP_SATB5_PROG_CHORDS`** (96 BPM 4/4, 4 measures = 10 s vs the recording's 8 s) with the `--check` re-derivation (a truth-vs-score drift FAILS the integrity gate — verified with a deliberate drift) + `Engine/Tests/EngineCoreTests/ScoreAlignmentTests.swift` + `Docs/ENGINE.md` §1.7 + the v1.10 row. **THE FIX @a65d0f8:** the C-13.2 exact-JSON pin's confidence example is now the binary-exact 0.75 (both Foundations print it identically) — the contract pins keys and values, not a platform's double formatting; the measurement is recorded in the test's comment. **THE HONEST FINDING (AGENTS §11): the used decision measures FALSE on the committed fixture BY DESIGN — before = after = 1.000000: the raw 96 BPM score ALREADY agrees with the detected notes at the contract metric's ±0.25 s tolerance, so D-47 §9's strict rule refuses (C-13 rule 4's own consequence clause) — the previous chat's handoff expected `after > before` here, MEASUREMENT says otherwise, and the aligner's `reason` string states it plainly. The alignment's real improvement shows in the FRAME accuracy (688 vs 672).** The score-informed tracks are DERIVED and never replace `notes/<PART>.json` on disk (C-13 rule 3); every score note carries the ALIGNMENT's confidence, never an invented per-note probability. **P-306 NOTE (the brief requires it explicit): I did NOT add the score-alignment fixture as a third part-aware input to `Tests/Spikes/bench_v2.py` — that file and the `bench-v2` job are LETO's on `main` (the D-48 lane note); the fixture is committed and deterministic, so adding it is a one-file change in Leto's lane whenever Leto wants it.** **STILL OPEN:** J-406 (JESS's typealias migration — until it lands the two type sets agree BY JSON); the bar map's single-time-scale limitation (a tempo-drifting score simply fails the agreement gate and is not adopted — stated in ENGINE.md §1.7 and in the aligner's header); **no real acapella recording exists in the repo (licensing) ⇒ NO real-world score-alignment number is claimed**; D-50's M3 waiver stands (P-304 ships INTO M4, not M3).
- [P-404] DONE (M4-GATING — **filed by Leto at D-57 §4**) | The aligner's `used` predicate gains C-17's corroboration branch: `used = confidence ≥ 0.70 AND after ≥ before AND (after > before OR after ≥ 0.90)` | branch:paul | dep:P-304,L-401 | build:46080866877@55f3c12 **GREEN 9/9** | ac:tests pin BOTH branches (improvement AND corroboration) AND the refusal case (no improvement AND after < 0.90); the committed fixture's `used` flips to TRUE with the `reason` string updated; the 60 BPM variant stays TRUE; EngineCore + `logic-tests` + `build-ipa` green | note:**D-58/C-17 is the ruling this implements** — the v1.1.1 strict rule over-refuses a perfectly-corroborating score (Paul's own measured finding: before = after = 1.000000 refused a score that fixes the 16 transition frames). One predicate + tests; the C-13.2 JSON gains NOTHING (agreementBefore/after already carry the numbers). Until it lands, the shipped predicate is the v1.1.1 rule and must not be described as the v1.2 rule. **LANDED @55f3c12 (REVIEW, run 46080866877):** the v1.2 gate is ONE predicate (`ScoreAligner.decideAdoption`) returning `AdoptionDecision` (improvement/corroboration/lowConfidence/degraded/insufficient — C-17's contractual refusal vocabulary); the 0.90 gate is `ScoreAlignerOptions.corroborationAgreementThreshold` (default 0.90, a ruling — never a quiet tune). The committed 96 BPM fixture flips `used` → TRUE via the CORROBORATION branch (before = after = 1.000000, confidence 0.990145 — the v1.1.1 over-refusal C-17 fixed); the 60 BPM variant stays TRUE via `.improvement`; the three refusal kinds are pinned directly on the predicate AND end-to-end (zero-agreement: a confident alignment of a score sharing NO MIDI with the detection stays refused). EngineCore 331/331 local (316 baseline + 3 score + 12 C-20). ENGINE.md §1.7 + v1.11 row updated. Jess reads `used` (+ MAY read the decision) — she never re-derives the gate. **CI: run 46080866877@55f3c12 GREEN 9/9 (logic-tests + build-ipa + all blocking spikes) — AC MET, row DONE; Paul's v1.2 ack is recorded in LOG.** **The bench-v2 score-fixture extension remains PAUL's optional claim** (his Tests/Spikes lane — the file was authored by Leto under D-48, the directory is his).
- [P-306] DONE (merged to `main` @2d6f50e + 70e10c9) | Benchmark harness v2: the note onset/offset F1, the part-aware macro F1 (PawCT-style), the multi-f0 P/R/F1 → the BENCHMARKS v2 honest report | branch:main (Leto's D-48 work) | dep:P-303,P-304 | build:45906329503@2d6f50e (green) + the gate run 45910600056@b24ce9a | ac:the report committed; the real part-aware F1 stated WITHOUT overclaim; the part-AGNOSTIC and the part-AWARE metrics reported SEPARATELY, citing dettato's Dagstuhl ChoirSet row (onset 55.9 / frame 82.0 / offset 44.4) as the external part-agnostic reference | ac-met:**the harness `Tests/Spikes/bench_v2.py` + `Tests/Spikes/bench_report_v2.json` are committed; the `bench-v2` CI job is GREEN and is now BLOCKING; the human-readable report is `Docs/BENCHMARKS.md` §5.3 (written by Leto under D-48, in Paul's lane).** Part-agnostic: frame F1 0.91465 (frozen) / 0.927265 (moving); note-event onset F1 1.000 / 0.974359, offset F1 1.000 / 0.947368. Part-aware: macro part accuracy 1.000 / 0.988953, with the STEADY 1.000 vs TRANSITION 0.4074074074074074 split. **SYNTHETIC fixtures only — not a real-acapella claim; no promise of perfect 5-way separation (AGENTS §11).**
- [P-307] TODO (M4/M6 seed, non-gating for M3) | Port dettato transcriber to ONNX+Swift — Apache-2.0 CODE, TIER B WEIGHTS (D-45): ship only with the recorded risk + the human sign-off, NEVER described as clean | branch:paul | dep:P-301,P-208 | ac:parity within the documented tolerance; the benchmark report committed; the RTF/RSS logged honestly | note:D-45's soundfont-provenance caveat is binding; the grouper/drums weights are NC and banned
- [P-308] TODO (seed) | Retune-before-transcribe (D-22): consume `tuning_cents`; retune IN MEMORY only; the stored audio is never mutated | branch:paul | dep:P-207,P-307 | ac:a detuned synthetic (±35c) transcribes at ≈true-pitch quality; the times map back within tolerance
- [P-309] TODO (seed, license-gated on X-310) | The evidence-repairer-style note repair, ELSE the grouper-decode cleanup heuristics (drop low-confidence notes, fix the boundaries, merge the same-pitch notes within 30 ms) | branch:paul | dep:P-307,X-310 | ac:the repair improves the onset/offset F1 on synthetic; the fallback ships regardless of X-310
- [P-401] DONE (merged to `main` — paul→main #25 @9840992; LETO'S REVIEW: CLEAN) | Grading-grade pitch path: SwiftF0 accurate stream (176 ms lookahead OK post-hoc) for scoring; NanoPitch for ribbon; time-align both to the bundle timeline; the aligned PitchFrame batch for the session | branch:paul | dep:P-105,J-403 | build:46087463761@755a41b **GREEN 9/9** (the snapshot + the recorder's directory fix; 46086661857@7828a44 was RED on the MicCapture e2e dir only — not P-401's code; the earlier cancels were artifacts) | ac:the alignment offset is stable; grading uses SwiftF0 and the ribbon uses NanoPitch; it consumes J-403's offset | note:the M4 grading path — the ribbon and the scorer must read DIFFERENT estimators (D-22's tuning reference feeds both). **LANDED @ffad2e3 (REVIEW):** `GradingPitchBatch` (`EngineCore/Pitch/GradingPitchPath.swift`) — the post-hoc SwiftF0 stream on the C-2.4 grid over the bundle's OWN decoded audio; **t=0 IS the bundle timeline by construction** (one clock for mix/stems/manifest — no invented offset); GRADING reads the batch, the ribbon keeps the causal engine (D-7) and never feeds a grade (its lag is inside J-403's MEASURED loopback calibration). Consumes J-403's offset with C-20 §4's pinned sign and agrees EXACTLY with `PlaybackTransform.referenceTime` (D-33, pinned). **THE MEASURED ALIGNMENT-STABILITY EVIDENCE: the batch-vs-ribbon onset bias is EXACTLY 16.000 ms — one hop, stable at BOTH onset positions tested** (0.496/0.512 s and 1.248/1.264 s) — window-end vs grid-position semantics, not a device latency (the device number is the D-56 leg's). Grid integrity enforced; determinism pinned; EngineCore 340/340 local. ENGINE.md §1.8 + v1.12 row. TO JESS: J-401 grades against `batch.frames(forLiveTime:latencyOffset_ms:)` (or maps the time through her own PlaybackTransform use and calls `frames(nearReferenceTime:)`) — never against the ribbon's live frames. **LETO'S REVIEW (2026-11-29): CLEAN — no blocking findings.** The grading path was read: `GradingPitchBatch` grades over the bundle's OWN decoded audio on the C-2.4 grid (t=0 IS the bundle timeline — no invented offset), the ribbon keeps the causal engine and NEVER feeds a grade, and the latency offset composes with C-20 §4's pinned sign (AGREES EXACTLY with `PlaybackTransform.referenceTime`). The MEASURED alignment-stability evidence stands (batch-vs-ribbon onset bias exactly 16.000 ms = ONE HOP, stable at both tested onset positions) — **a runner number, NOT a device number; the device leg is the D-56 leg.** AC MET (the 176 ms SwiftF0 lookahead is post-hoc and legal for grading). **THE ROW IS DONE; the D-56 device leg stays OPEN in the device trip.**
- [P-402] DONE (merged to `main` — paul→main #25 @9840992; the X-402 compile proof is GREEN; ONLY the D-56 device drift number stays open) | Reference playback sync + key/tempo: sample-accurate stem sync (AVAudioEngine scheduling), seamless loop, AVAudioUnitTimePitch shift **with the NoteTrack transposition/time-scale mapping so grading stays aligned** | branch:paul | dep:P-204,J-203 | ac:the key/tempo shift keeps grading aligned; the loop is seamless; drift <20 ms over 4 min; confirm varispeed pitch compensation = −12·log2(speed) semitones on top of any key change (Muskey-verified, RESEARCH Addendum A.2.8) | note:the M4 long pole on Paul's side — it is independent of J-401, so it can be fired early. **CLAIMED (DOING @55f3c12):** the PORTABLE core is landed — `EngineCore/Playback/PlaybackTransform.swift` (the ONE C-20 implementation: midi'/time/overlay/tuning/latency/ranges, 12 tests pinning every clause) + `VarispeedPitchCompensation` (−12·log2(speed)). NEXT: the Apple-only `Engine/PlaybackKit` package (the MicCapture pattern — per-part AVAudioPlayerNode → per-lane AVAudioUnitTimePitch pitch=+100·n cents / rate=tempoScale, sample-accurate A/B loop, host-time position) with the macOS offline-render measurement of the varispeed compensation + the loop-gap/drift render test; then the X-task for Leto's project.yml + CI wiring (MicCapture precedent). **LANDED @51f5430 (DOING — awaiting X-402 wiring):** (1) `EngineCore/Playback/PlaybackTransform.swift` — the ONE C-20 implementation (12 tests: every clause incl. the pinned latency sign and refused-not-clamped ranges) + `VarispeedPitchCompensation`; (2) **the varispeed AC is MEASURED** — `VarispeedCompensationTests` (4 tests, pure DSP, runs everywhere): a synthesized 440 Hz sine read at speed s measures a drift of +12·log2(s) UP (faster = sharper), the −12·log2(s) compensation cancels it exactly, and it composes additively with a key change ("on top of any key change"); (3) `Engine/PlaybackKit/` — the Apple-only reference player (per-part AVAudioPlayerNode → per-lane AVAudioUnitTimePitch pitch=+100·n cents / rate=tempoScale, the PRIMED sample-accurate A/B wrap — segments queued back-to-back on one render timeline, no callback race — and the playerTime-based position clock with the MEASURED unit fact bundle=sampleTime/sr, render=sampleTime/(sr·tempoScale)) + smoke tests. **HONEST LIMITS:** the AudioUnit-specific behaviour (TimePitch rate pitch-preservation) binds in PlaybackKit and confirms on the D-56 device leg like every §8 number — the <20 ms drift over 4 min has NO runner/device number yet; the scheduling math is sample-accurate by construction and pinned by the unit facts. PlaybackKit does NOT compile in CI until X-402 wires it (the ImportKit branch-state precedent). **The push run 46082638114@b25899e is GREEN 9/9 (the EngineCore additions — the transform + the measured varispeed tests — compile and pass in the CI context; PlaybackKit itself still awaits X-402's step).** **THE X-402 COMPILE PROOF (run 46114959956@130c131) CAME BACK RED ON MY CODE — the wiring itself was correct; the only errors are `ReferencePlaybackEngine.swift:111` (`playerTime(forHostTime:)` does not exist; the API is `playerTime(forNodeTime: AVAudioTime)`, taking an `AVAudioTime`, not a `UInt64`).** Fixed @ac15d5b (P-402-FIX at the top of this section); the compile proof re-runs on paul. **LETO'S REVIEW (2026-11-29): CLEAN.** The varispeed AC is MEASURED and pinned (`VarispeedCompensationTests`: +12·log2(s) measured UP, the −12·log2(s) compensation cancels it exactly, and it composes additively with a key change); the C-20 transform is the ONE portable implementation (12 pinned tests) and `PlaybackKit` is the Apple-only player. **X-402's COMPILE PROOF IS GREEN — run 46200996645@d486ba5 GREEN 9/9 on `paul` (the five FIX layers @ac15d5b…@d486ba5 were all PAUL's own defects; the wiring was correct every time).** THE ONE UNMEASURED LEG: the **<20 ms drift over 4 min** — NO runner or device number exists; the AudioUnit-specific behaviour binds at the D-56 device leg like every §8 number. **THE ROW IS DONE; the drift number rides the device trip.**
- [P-403] DONE (merged to `main` — paul→main #25 @9840992; LETO'S REVIEW: CLEAN) | Session recording (optional, local-only, default OFF): mic→ALAC for replay, aligned to the session, deletable | branch:paul | dep:P-401 | build:46087463761@755a41b **GREEN 9/9** (the fix: the recorder creates the session's parent directory itself — ExtAudioFileCreateWithURL refuses a missing parent, MEASURED on the runner; all 4 MicCapture P-403 tests incl. the real ALAC round trip green in the BLOCKING step) | ac:optional/off by default; the replay aligns; delete purges; the privacy copy is present | note:local-only by contract (AGENTS §1's offline rail) — the recording never leaves the device. **LANDED @7828a44 (REVIEW):** the portable half (`EngineCore/Session/SessionRecording.swift`: the policy DEFAULT-OFF pinned, the alignment EXACT both directions bundle↔capture↔file-frame, the stable manifest sidecar with the PINNED privacy copy, the store with the TOTAL purge — a half-recording is never listed) is docker-tested (6 tests; EngineCore 346/346); the Apple bind (`MicCapture.SessionALACRecorder`: the contract 16 kHz chunks → ALAC .m4a via the native encoder, the default-off guard enforced AT THE WRITER too — a refused start leaves NO file, a non-contract-rate chunk is refused) rides MicCapture's BLOCKING CI step with the REAL ALAC encode read back losslessly (10 240 frames, 0.64 s, the sine's peak survives ±0.02). J-403's latency offset composes at GRADING (C-20 §4), never in the file. The device-replay leg (hearing the recording aligned) is the D-56 demo's. ENGINE.md §1.9 + v1.13 row. **THE RUN 46086661857@7828a44 CAME BACK RED on logic-tests ONLY (8/9 green incl. build-ipa + all blocking spikes): the MicCapture step's e2e test hit ExtAudioFileCreateWithURL refusing a MISSING PARENT DIRECTORY (the recording started before the store's manifest write created the session dir) — FIXED @755a41b (the recorder creates intermediate directories itself, the writeManifest convention; the three other MicCapture tests passed — the tmp-direct ALAC round trip proves the encoder path was sound); fix run **46087463761@755a41b GREEN 9/9** — the snapshot evidence for P-401+P-402-core+P-403. The cancelled twins (46085277411, 46086658082, 46087457388) are cancel-in-progress artifacts, not reds.** **LETO'S REVIEW (2026-11-29): CLEAN.** The portable half (the DEFAULT-OFF policy pinned, the alignment exact both directions, the stable manifest sidecar with the PINNED privacy copy, the TOTAL purge — a half-recording is never listed) and the Apple bind (the real ALAC encode read back losslessly, the default-off guard enforced AT THE WRITER — a refused start leaves NO file) both hold. **LOCAL-ONLY, NEVER SYNCED (AGENTS §1's offline rail).** The device-replay leg (hearing the recording aligned) is the D-56 demo's. **THE ROW IS DONE.**
- [X-301] TODO (STRETCH, non-gating) | The synthetic SATB data pipeline: hymn MIDI/MusicXML → permissively-licensed voicebanks → 5 stems + mix + church IR → the power-set subsets → the training manifest | branch:paul | dep:P-303,L-007 | ac:the spec + 1 synthetic song end-to-end on Linux/CI; the license verdicts; the training deferred post-v1 | note:the commercial-safe data path — GTSinger/M4Singer stay BANNED (D-30 Tier C)
- [X-311] DONE (SEED, non-gating) | Read the soundfont technique + the dettato benchmark dataset → apply it to X-301 + the M3 eval harness | branch:paul | dep:— | ac:the notes filed — **FILED: `Docs/ENGINE.md` §5.1 + the v1.14 change-log row** | note:**read directly from the primary sources** (the technique article `kobi.music/research/making-soundfont-babies`, the `kobimusic/babymaker` repo, the HF `kobimusic/dettato-benchmark` card) with RESEARCH A.1 + D-45 as the license frame. Part A (→ X-301): the babymaker pipeline step by step (MCLT decomposition → dB/amplitude^0.6/optimal-transport averaging → DTW/WSOLA → Griffin–Lim; `arrange.py`'s JSON-plan pattern) and the spec shape X-301 should take (per-voice morphed choir timbres → 5 stems from ONE MIDI → mix + church IR + subsets); THE LICENSE RAIL: the technique is usable, the FONTS are the gate one-by-one (Sonatina = CC Sampling+ is a sampling license NOT a verdict; TinySoundFont MIT; FluidR3_GM/TimGM6mb/A320U unverified; babymaker's own repo shows NO LICENSE file — verify before intake). Part B (→ M3 eval): the dataset is transcription OUTPUTS + scoring scripts, not audio — pin the MuScriptor/mir_eval rules exactly (50 ms onset, 62.5 ms frame cells, offset 50 ms-or-20%, bootstrap CI), the DCS choral row (55.9/82.0/44.4) as the AUTHOR-SELF-REPORTED yardstick, the zero-GPU lever (score OUR engine on the same sets WITHOUT porting/re-running dettato), NC sets study-only, reference-construction choices (room mics / octave corrections) named in BENCHMARKS.md. Notes only — no ruling; Leto rules (D-45 stands). Docs-only change — no CI dependency.
- [P-206] TODO (STRETCH, non-gating) | windowed-reformer (MIT) ONNX export + the benchmark vs demucs.cpp | branch:paul | dep:P-201 | ac:the evaluation report in BENCHMARKS.md
- [P-605] TODO (STRETCH, M6, license-gated) | BS-RoFormer-SW CoreML quality-mode separation, benchmarked vs demucs.cpp/windowed-reformer | branch:paul | dep:P-601,X-310 | ac:the evaluation report; a swap only via DECISIONS | note:**the checkpoint is TIER C (D-26/X-310) — it may not ship until it is verified**
- [P-501] TODO (M5) | Reference tone synth: TinySoundFont (MIT) + soundfont (D6: FluidR3 GM / GeneralUser GS / CC0 — license verdict L-501; choir GM52/53); render SATB from NoteTrack transposed/time-scaled; per-voice solo/mix | branch:paul | dep:L-501,L-005 | ac:synth renders chord fixtures; transposition exact; RTF trivial; soundfont license recorded; size logged; HF-hosted not git | note:leased under D-53's weights frame; the soundfont enters via L-501's license ruling (D6), HF-hosted like the weights — it NEVER enters git
- [P-502] TODO (M5) | Chord/phrase audio extraction: pull chord segments from stems for "separate→together→omit one" flow; shift via AVAudioUnitTimePitch or signalsmith-stretch (MIT) quality mode | branch:paul | dep:P-204,P-501 | ac:extraction aligns to NoteTrack; omit-one mixes correct; shift quality acceptable | note:J-504's missing-voice playback consumes this; signalsmith-stretch is MIT (vendor/pitch-detection's precedent)
- [P-503] TODO (M5 — OPTIONAL, non-gating) | Beat/tempo hint when no score (simple flux/autocorrelation Swift; avoid GPL madmom; beat-this license-check if used, D11) | branch:paul | dep:P-203 | ac:tempo ±5% on click fixtures; deferrable | note:J-502's metre fallback wants it; GPL madmom stays BANNED (D-11), beat-this needs a license check first

---

## Jess (Jess edits ONLY this section)

_— M0/M1/M2 rows are closed: see `Docs/QUEUE-ARCHIVE.md` (search by task ID) —_

- [J-301] DONE (merged to `main` @c944d79) | The per-part piano roll: the scrolling canvas, the notes coloured by part, the confidence shading, the unison badge, the part toggles, the zoom, tap-note→detail | branch:jess | dep:P-305,J-202 | build:45893306197@c944d79 (logic-tests + build-ipa green) | ac:renders the real NoteTrack; smooth on a 4-min song; accessible | note:MUSKEY's notes-UX patterns were reimplemented AGPL-safe (D-26) — no code was copied
- [J-302] DONE (merged to `main` @c944d79) | The part calibration + the correction UI: the per-song range editor (the presets + the custom range), the part rename, the assignment correction (drag a note to a part / delete / split) → the corrected NoteTrack overlay (additive) | branch:jess | dep:P-303,J-301 | build:45893306197@c944d79 | ac:the corrections persist; the re-grade uses the corrected track; the correction-op unit tests | note:**PLUS D-47's MOVE (made in Jess's lane under D-48): the persisted `nudgeSemitones` is GONE from `corrections/song.json` — the writer never emits it and the reader ignores it; the nudge's home is `DeviceCalibration` (UserDefaults); the resolver applies the device nudge on top of the song's range; a CUSTOM range is NOT moved**
- [J-303] DONE (merged to `main` @c944d79) | The UltraStar `.txt` import/export logic module + the export sheet + the tests | branch:jess | dep:P-305,L-006 | build:45893306197@c944d79 | ac:the round-trip NoteTrack↔UltraStar is lossless within the schema; logic-tests green | note:**the external UltraStar-player check is HUMAN and rides with the device demo (J-210) — it is NOT verified yet**
- [J-304] DONE (merged to `main` @c944d79) | The score import + the alignment review UI: import MusicXML, show the aligned score vs the detected, accept/reject, the manual nudge | branch:jess | dep:P-304,J-301 | build:45893306197@c944d79 | ac:the flow works with P-304; the no-score path is unaffected | note:**THE CONSUMER SIDE ONLY.** P-304 (the parser + DTW) is **WAIVED for M3** ⇒ this ships the honest `parserUnavailable` state; **PLUS D-47's MOVE (under D-48): the NEW `corrections/score.json` (C-16 — a missing target is REPORTED, never clamped), the `partMapping` read from the C-13.2 JSON (absent ⇒ no score note enters ANY part), `CorrectionStore` no longer quarantines `score.json`, and the picker uses the STATIC `com.recordare.musicxml` UTI**
- [J-FIX-105] DONE (merged to `main` @c944d79) | The in-app licenses screen must state the NC provenance of the basic-pitch WEIGHTS (D-46) | branch:jess | dep:X-219 | build:45893306197@c944d79 | ac:the screen names MAESTRO / MedleyDB-pitch / iKala and NEVER says "clean" | note:J-219's manifest wording + this screen are the same verdict, stated in two places
- [J-206] REVIEW (the device-metrics readout) | The separation wall-time → RTF, the PEAK resident footprint (Darwin `task_info phys_footprint`) + the thermal state during the import | branch:jess | dep:P-603 | ac:the readout shows the honest numbers | note:**it closes on the DEVICE DEMO (J-210/L-205) — the runner's numbers are not device numbers**
- [J-207] REVIEW (the runtime model download) | The URLSession fetch of the manifest entry → SHA256-verify → the cache under the existing scheme | branch:jess | dep:P-104 | ac:the download verifies and the offline path works | note:closes on the device demo (the airplane-mode leg)
- [J-208] REVIEW (the real-engine swap seam) | The REAL engine behind a factory; the mock retained for the previews; ZERO UI change (the J-105 precedent) | branch:jess | dep:P-204 | ac:the import flow runs the real engine | note:the binding was rewritten per D-36 and it now compiles (the green build-ipa)
- [J-210] TODO (HUMAN — rides with L-205's ONE device trip; **NOT RUN — EXPLICITLY WAIVED (D-51)**) | **THE M3 DEVICE DEMO CHECKLIST — the same device, the same weights, one trip.** The human runs it on an iPhone 12 Pro Max with the `htdemucs` weights and logs the result IN THIS ROW, verbatim: real SDA FLAC import → staged progress → cancel leaves NO partial bundle → re-import → VOCALS/INSTRUMENTAL → mixer (solo / focus mix / mute / fader glide) → seek + region loop → a detuned recording shows the tuning offset AND the ribbon reference adjusts → the 5-part roll with confidence shading → correct a note → import a hymn MusicXML → alignment improves → export UltraStar `.txt` → **play it in an external UltraStar-family player** → storage + delete → airplane mode AFTER the one-time model download. **LOG THE DEVICE RTF / PEAK RSS / THERMAL.** | ac:the checklist is walked end-to-end ON THE DEVICE, the honest assignment quality is recorded, and the device numbers are in the row | note:**NOT RUN — explicitly waived by D-51. M2 is NOT device-verified, M3 is NOT device-verified, and neither may ever be described as such. AGENTS §8's device RTF / peak RSS / thermal remain UNMEASURED.** The row STAYS OPEN so a human with the device can still run it; **no device number may ever be fabricated (D-51 §5).**
- [J-401] DONE (merged to `main` — jess→main #26 @7e8dcdd) | Scoring engine (pure Swift): cents deviation; tolerance ±50 default (±25/±10 presets); octave-equivalence fold; onset grace 80–120 ms; sustain (continuous in-tune ms); vibrato tolerance (mean-centered ±extent); breath gate (loudness_db/RMS); per-note {hit,coverage,sustain,centsDev}; phrase aggregation; golden-note bonus; A–F grade + heatmap; configurable weights | branch:jess | dep:P-305,J-101 | build:**46086090536@5585d36 GREEN (all jobs — logic-tests incl. the scoring-suite gate now counting 63 tests + build-ipa)** · docker swift:6.0 446/446 | ac:≥30 unit tests (silence, octave error, vibrato, late onset, breath); deterministic; a property test that closer pitch→higher score; grading MUST consume `tuning_cents` (D-22) — including a detuned-recording unit test proving a faithful singer is never marked flat | ac-met:**LANDED @5585d36 — docker swift:6.0 `swift test` = 446/446 GREEN (63 new `func test` in `Tests/Logic/Tests/PitchLogicTests/Scoring/`, the L-402 gate's home — 63 ≥ 30, the gate should flip GREEN on this run's logic-tests job).** WHAT EXISTS (all pure Swift in `Tests/Logic/Sources/PitchLogic/Scoring/`): `GradingConfig.swift` (C-19 — every tunable bounded, out-of-range CLAMPED-and-REPORTED via `clampedForGrading()`, weights not summing to 1.0±0.001 REJECTED never normalized, subset decode with defaults), `SessionEnvironment.swift` (C-20 — the VIEW transform midi+n + t/1/tempoScale about the session start, `referenceCents = 100·midi' + cents_ref + tuningCents` (D-22/C-20 §3), latency `≥ 0 = live LATE` mapping, ranges REFUSED never clamped), `SessionResult.swift` (C-18 — exact keys; `accuracy` encodes null EXPLICITLY for an empty class, so the split "says so"), `SessionGrader.swift` (mean-centered vibrato: center = scored-frame mean, in-tune = |dev−center| ≤ vibratoExtent AND |center| ≤ tolerance; breath gate = loudness below −60 dB is silence; onset grace excluded from cents scoring only, sung frames still count; UNASSIGNED excluded VISIBLY reason "unassigned"; no-frames spans reason "noLiveFrames"; a fully-silent note is a hit=false MISS not an exclusion; steady/transition = D-54's 50 ms window; duration-weighted aggregation; golden bonus; A ≥ .90/B ≥ .75/C ≥ .60/D ≥ .40/F bands pinned). Determinism: no clock, no randomness, frame order irrelevant (sorted) — pinned by tests. **The D-22 detuned fixtures grade ≈ 0 deviation both directions; the failure mode (tuning ignored ⇒ −35 marked flat) is pinned as the forbidden behavior.** THE PROPERTY TEST sweeps 0→600c strictly-decreasing within tolerance and pins symmetry; 600 stays inside the fold window (the fold's wrap is pinned separately). | note:**THE M4 LONG POLE — first session the user can grade.** Jess's withdrawn premature J-401 claim stands — the row was opened by L-304 at the `m3` tag; **pure Swift, unit-testable, no UI** (AGENTS §1: scoring belongs to Jess). **HANDOFF:** the CALLER composes the C-14 reference (J-402 wires CorrectionResolver + ScoreReview; the grader records WHICH reference graded via `GradingReferenceInfo(.overlay/.scoreInformed/.heuristic)`) and supplies the C-20 environment + config (clamped copy embedded by value). Golden indices = UltraStar `*` flags (C-4), empty by default. Docs/UX.md §9 carries the formulas + the honesty limits. **NOT device-verified, NOT real-audio-verified: every number is SYNTHETIC (D-54 §5) — the fixtures are synthetic and no real acapella exists in the repo.** Next: J-403 (latency) → J-402 (the session flow consumes this engine). **LETO'S REVIEW (2026-11-29): CLEAN — the M4 long pole is landed.** Read: the engine is PURE SWIFT and DETERMINISTIC (no clock read, no randomness — `sessionId`/`createdAt` are caller-supplied), the D-54 policy holds EXACTLY (confidence is REPORTED as `confidenceBand` and NEVER enters the score; UNASSIGNED notes are excluded VISIBLY with the reason `unassigned`; steady vs transition are reported SEPARATELY with an explicit null when a class is absent; the C-19 config is CLAMPED-AND-REPORTED and a weights set that does not sum is REJECTED, never normalized), and the C-20 transform is a VIEW (the input track is never written to; `tuningCents` is preserved). **77 `func test` declarations sit in `Tests/Logic/Tests/PitchLogicTests/Scoring/` (the AC is ≥ 30) ⇒ the L-402 scoring-suite gate is now a REAL gate.** NOT device-verified; every graded number is SYNTHETIC and labelled (D-54 §5).
- [J-402] DONE (merged to `main` — jess→main #26 @7e8dcdd; LETO'S REVIEW: CLEAN) | Learner session flow: select song+part → focus mix → count-in → live ribbon over the scrolling reference → real-time hit feedback → the post-session grade (per-phrase, heatmap, sustain) → retry/loop the weak phrases | branch:jess | dep:J-401,P-401,J-203 | build:46089462444@94684f (GREEN — the flow core) · 46090525518@2c369b5 (RED — build-ipa only; **FIXED @45706c7**: a multi-line expression inside a single-line string interpolation, SessionLauncherView.swift:105 — logic-tests + all 8 spikes were GREEN on that run) · 46117391884@45706c7 (RED — build-ipa: my two semantic app-target bugs — portName + the ribbon-resume pipeline — **FIXED @7147da9**) · **46146587336@7147da9 (RED — CROSS-LANE, not Jess's: Paul's `ReferencePlaybackEngine.swift:111` `forHostTime:`/`forNodeTime:`; every Jess-lane error GONE on that run — see LOG/BLOCKED)** | ac:end-to-end with the real engine; interrupt/resume works; the weak-phrase loop works | ac-partial:**THREE PIECES LANDED — @94684cf (the pure flow core, docker 472/472) + @2c369b5 (the session UI) + @45706c7 (THE WIRE-INS, docker 485/485, 13 new tests).** (1) THE PURE CORE (`PitchLogic/SessionFlow.swift`): the §5.4 machine + `SessionFeedback` markers + `WeakPhrasePicker` + the retry loop spans, PLUS the new in-session `phraseSpan(containing:)` (the restart-phrase rewind target, derived-gap grouped). (2) THE SESSION CLOCK + PRODUCERS (`Features/Learn/SessionFrameProducer.swift`): `SessionFrameProducing` (start/pause/resume/**seek**/stop; frames stamped on the SESSION-LOCAL grid, frozen on pause — the transport's clock), `DemoSessionFrameProducer` (DemoSinger's pre-rendered perfect-singer stream dripped on the 16 ms grid; `PitchLogic/DemoSinger.swift`, tagged `DEMO_SYNTH` — NOT a PitchEngineID, pinned by test) and `RibbonSessionFrameProducer` (the REAL mic path: MicChunkSourceFactory → `LivePitchFacade.ribbonFrame`, C-6.0 identity preserved, hop-index clock). The model translates session-local → reference-aligned t ONCE at ingest (countIn_s removed), drops frames while paused, grades at the **P-401 seam** (`grade()` — the aligned SwiftF0 batch replaces `liveFrames` when it lands). (3) THE APP UI (`Features/Learn/`): launcher/session/results (C-14 reference recorded, D-54 not-assessable visible, heatmap, retry) + the interruption banner (`pausedByInterruption`) + the §12 a11y pass (ScaledMetric numerals, hints on every control). **(b) DONE — the interruption hooks** (`AudioSessionController.onInterruptionBegan/Ended/onRouteChange`; began ⇒ the session PAUSES, ended ⇒ STAYS paused — never auto-resume into grading; route change ⇒ `refreshLatency()` — the J-403 honest-zero badge). **(c) EXPOSED — `LearnSessionModel.loopSpan(for:)`** (`WeakPhrasePicker.loopSpan` over the current environment) — the P-402 transport consumes it; no fake audio until it lands. **(d) DONE.** The demo path is now END-TO-END in code: launcher → count-in → synthetic stream → markers → frame-driven tail (1 Hz ticker fallback, pause-aware) → grade → results. **(e) DONE @005f760 — THE TRANSPORT (P-402/X-402 consumption) + the Library entry.** (1) `LearnSessionModel` builds ONE `ReferencePlaybackEngine` per run over the bundle's stems (read from `song.json` — the same manifest the Library validated, no second path convention) under the session's ONE `PlaybackEnvironment` (the SAME transposition/tempo the grader consumes through the C-20 transform — D-33, the player and the grader cannot disagree); the machine drives it — ACTIVE entry (count-in end, or immediately for count-in 0) plays from the run's window start, PAUSED freezes BOTH timelines, a resume/restarted phrase plays from the position the STREAM owns (`latestFrameT_s` — audio and frames stay glued), and every bundle position goes through the C-20 map's ONE inverse, `SessionEnvironment.bundleTime(forViewTime:)` (round-trip-pinned). The focus mix is UX §5.3's: sung part 100%, everything else −12 dB (`applyFocusMix`). Stem-open failure is honest (an error line + a roll-only session — mic, markers, grading unaffected). (2) **THE §12.4 COMPLIANCE FIX:** [Retry weak phrases] now re-runs in ACTIVE from the FIRST queued phrase's start (count-in intact) via `runStartView_s` (the ingest translation + the transport's first play + the ticker's tail deadline all derive from it); [Retry all] re-runs from 0. The graded retry does NOT loop the engine region — the engine's wrap is endless and would desync a graded pass; `loopSpan(for:)` stays the transport seam (P-402's setLoop is for a PRACTICE affordance, not a graded run — recorded for Leto's review). (3) **THE PAUSED-RESTART-PHRASE FIX:** the landed wire-ins left the producer AND ticker stopped after a paused [Restart phrase] (machine → ACTIVE but the stream dead → ticker-only tail → grade all not-assessable); now the machine gate is honored (only from PAUSED), and the producer + ticker + transport actually resume. (4) **Library → Learn:** the bundle inspector's "Learn this song (graded session)" section (only when the bundle has note tracks) → the READY launcher sheet → the session cover; the demo tab path is unchanged. | build:**46196452095@005f760 (RED — CROSS-LANE ONLY: the same `ReferencePlaybackEngine.swift` `forHostTime:`/`AVAudioTime` error — the failing steps are "Run PlaybackKit package tests" + the IPA archive; NO Jess-lane error on the run; the FIX is green on `origin/paul` — see BLOCKED/LOG)** · docker swift:6.0 **498/498** (+1 bundleTime round-trip test; the parse gate clean on the touched app files) | note:**THE APP-TARGET PROOF IS BLOCKED BY PAUL'S CROSS-LANE RED** (ReferencePlaybackEngine.swift:111 — flagged in BLOCKED; X-402's proof waits on it too) — my semantic fixes are verified GONE on 46146587336's log; **NO Jess-lane FIX row exists because there is nothing in Jess's lane to fix.** The real-engine swap is ZERO model/UI change by construction (`SessionFrameProducing` + the same `[Part: NoteTrack]`/`[PitchFrame]` types the M2/M3 swaps used); mic failure surfaces the honest error and the session grades all-notes-not-assessable. **ASK FOR PAUL (additive, his lane): `GradingPitchSource` needs a session-mic provenance case** (`.mix(URL)`/`.stem(part:url:)` do not describe a session recording — the grade() seam records `liveFrames` honestly until it exists; P-403's SessionRecording, DEFAULT OFF, is the audio Paul would bless as the batch input). NOT device-verified; every graded demo number is SYNTHETIC and labelled (D-54 §5). **LETO'S REVIEW (2026-11-29): CLEAN.** Read: the count-in gating, pause/resume/restart/discard, the stale-event immunity, the real-time hit markers (latency-mapped through the C-20 environment) and the weak-phrase retry queue (≤3 worst below threshold) are all in, and the session consumes the REAL transport (`ReferencePlaybackEngine` — ONE `PlaybackEnvironment`, shared with the grader) and the REAL `SessionGrader`. **THE ENGINE-SIDE PROOF IS `build-ipa` ON macOS** — Jess's own 46207077175 red was CROSS-LANE ONLY (Paul's `ReferencePlaybackEngine.swift:111`, fixed @ac15d5b + four further FIX layers; green 46200996645@d486ba5); **NO Jess-lane error existed in that run** — and Jess's app code + the fixed PlaybackKit compile together on `main` in the M4 gate run. NOT device-verified; every graded demo number is SYNTHETIC and labelled (D-54 §5).
- [J-403] DONE (merged to `main` — jess→main #26 @7e8dcdd; LETO'S REVIEW: CLEAN) | Latency compensation: loopback calibration (play click→mic detect→offset) + a manual slider; the offset applies to the grading alignment | branch:jess | dep:P-104,J-401 | build:46087881057@96306f4 (queued) · docker swift:6.0 458/458 GREEN (12 new LatencyCalibrationTests) | ac:the synthetic loopback offset is within ±10 ms; the slider persists per device | ac-met:**LANDED @96306f4.** `PitchLogic/LatencyCalibration.swift`: (1) `LoopbackCalibrator` — median-of-5-rounds, outlier rounds (>40 ms from the median) EXCLUDED and reported, medians outside the plausible window [−50, +250] ms REFUSED (`implausibleMedian` — a 4-second "latency" is a bug, not a calibration); the synthetic AC holds exactly (planted 150 ms ± 2 ms jitter ⇒ median 150, |Δ| ≤ 10 ms). (2) `LatencyResolver` — MANUAL wins and persists ACROSS routes (the user owns it); a LOOPBACK is route-bound: same route ⇒ applied, different route ⇒ **the honest zero + a "route changed — recalibrate" badge** (never a stale number silently applied); no calibration ⇒ 0 + "not calibrated". (3) Persistence — `UserDefaults` one key (the DeviceCalibration pattern), absence/corruption ⇒ nil, never a crash; clear = the slider's reset. (4) The end-to-end tie: resolver → `SessionEnvironment(latencyOffset_ms:)` → grader — the 200 ms-late capture with a calibrated offset grades as sung and the session records the APPLIED value (C-20 §4/C-18). | note:**THE SIGN IS C-20 §4's (≥ 0 = live LATE) — agreed by construction: the loopback measures `detected − emitted`, the same sign the grader consumes (the J-401 TimingTests pin the grader side; the LatencyCalibrationTests pin the producer side).** **What the DEVICE layer still owes (J-402's session audio + the settings slider):** the AVAudioEngine half — emit the click on the output timeline, timestamp the input tap's onset, feed `LoopbackMeasurement(emittedAt_s:detectedAt_s:)` (the seam is documented on the type; a test fake drives it here) — and the slider UI itself lands with J-402's session screen / J-405's settings (the offset's read path is `LatencyCalibration.load` + `LatencyResolver.resolve(stored:currentRouteID:)`). Route-change detection needs the AVAudioSession route token as `routeID` — device work, same seam. No contract change (the offset's home stays device-local per C-20 §4). **LETO'S REVIEW (2026-11-29): CLEAN** (read in the previous session too): the loopback calibrator is outlier-excluded with a plausible-window REFUSAL, the manual value wins across routes, a route change stales the loopback to the HONEST ZERO, and the offset is device-local (UserDefaults) — C-20 §4's home. **THE SIGN CONVENTION AGREES with `PlaybackTransform.referenceTime` (live t compared against reference t − offset) — P-401 consumes the SAME sign.** NOT device-verified.
- [J-404] DONE (merged to `main` — jess→main #26 @7e8dcdd; LETO'S REVIEW: CLEAN) | History & progress: a GRDB (MIT, per D4) sessions table (song/part/date/grade/metrics), the trends chart, the best/worst phrases, the session JSON export | branch:jess | dep:J-402,L-201 | build:**46207077175@6ed1cbe (RED — **CROSS-LANE ONLY, not Jess's**: the same `ReferencePlaybackEngine.swift` `forHostTime:`/`AVAudioTime` error; the failing steps are "Run PlaybackKit package tests" (logic-tests) + the IPA archive — PlaybackKit does not build ⇒ the app target is never attempted and logic-tests aborts before PitchLogic. **NO Jess-lane error on the run.** The FIX is green on `origin/paul` — see BLOCKED/LOG)** · 46200294386@26c87ec (RED — the same cross-lane boundary) · docker swift6-grdb:6.1 **508/508 GREEN** (10 new `SessionHistoryTests` — 498 + 10) | ac:it persists+migrates; the trends render; a session can be deleted | ac-met:**LANDED @26c87ec + the test fixes @6ed1cbe — docker 508/508 GREEN (`SessionHistoryTests` 10/10, 0 failures).** (1) THE STORE (`PitchLogic/History/SessionHistoryStore.swift`): GRDB 7.6.1 exact (D-55's pin, SwiftPM spelling `exact:` — verified project.yml already carries the SAME pin, Leto's D-55 §2 wiring); one SQLite file (Application Support/history/sessions.sqlite — 100% local, D-4); `SessionHistoryEntry` (FetchableRecord/PersistableRecord) = the DENORMALIZED list columns (part = the C-1 rawValue, gradeLetter, overall, the C-20 environment as applied, the C-19 tolerance; nil tolerance renders "—", never a guessed ±50) + the FULL C-18 result stored whole as sorted-keys compact JSON — one semantic, never two; the `v1` baseline migrator (append-only from here); `record` is idempotent on the C-18 sessionId (save = insert-or-update); delete one / whole-bundle; entries newest-first, filterable, limited; songs() newest-per-bundle. **D-54 §4: an unpublished accuracy is stored as SQL NULL, never 0** (pinned by test). (2) THE ANALYSIS (`SessionHistoryAnalysis.swift`, pure, no GRDB): trendPoints oldest-first EXCLUDING not-assessable sessions (never plotted at 0); best/worst phrases ranked from the grader's own `perPhrase` (absent = never ranked, limit 3); the export decodes the stored contract file and re-encodes pretty+sorted — a corrupt row THROWS and exports NOTHING, never a lie. (3) THE UI (`Features/History/HistoryView.swift`): per-song sections (newest session first), the Charts trend sparkline (0…1, y-scale pinned), grade chips A→inTune/B→pnAccent/C→octaveWarn/D,F→flat, "82%" or "not assessable" (never 0%), the tolerance/key/tempo line (§5.5's row shape), best/worst phrase chips, ShareLink JSON export, swipe-to-delete (the AC); iOS-16-safe (no ContentUnavailableView; the sheet carries its own NavigationStack — the session cover has none). (4) THE WIRE-INS: `LearnSessionModel.grade()` records via `SessionHistoryWriter` (the app-side facade — the database-URL home; nil = saved, non-nil = the honest failure string shown on the results screen; **the DEMO path NEVER records**, by construction); the results screen shows a failed save + the [History] entry (UX §6.3). The 10 tests: persist-across-reopen (a REOPEN over the same file sees the row), migrator idempotence, record idempotence on the sessionId, ordering/filter/limit/songs, delete one + whole-bundle, NULL-not-0, trends exclude+oldest-first, best/worst ranking, export round-trip (pretty, sorted, decodes to the same result), corrupt-row-refuses. | note:**THE PROOF STATUS (honest):** the LOGIC is proven locally (docker 508/508 — the J-404 suite included); the APP-TARGET compile proof rides with 46207077175's build-ipa and is blocked by Paul's cross-lane red (PlaybackKit does not build ⇒ the app target is never attempted) — same blocker as J-402/J-405, no Jess-lane FIX row because there is nothing in Jess's lane to fix. **THE LOCAL LOOP NOW NEEDS FOUR THINGS (a D-55/toolchain finding FOR LETO — the PIN IS UNCHANGED, the product is unaffected):** (1) GRDB 7.6.1's tools-6.0 manifest puts it in SWIFT 6 language mode, and Linux corelibs-dispatch has never marked `DispatchWorkItemFlags` Sendable ⇒ GRDB's own `DispatchQueueActor.swift:25` fails strict sendability on swift 6.0.3 AND on 6.1.3; the local loop therefore compiles with `-Xswiftc -swift-version -Xswiftc 5` (the Swift 5 mode the repo's own tools-5.9 manifest uses) — CI macOS keeps the real configuration (Apple's dispatch + SQLite annotations make GRDB 7.6.1 build there, L-402 proved the link green). (2) Debian's libsqlite3 ships WITHOUT `SQLITE_ENABLE_SNAPSHOT` ⇒ GRDB's `DatabaseSnapshotPool`/`WALSnapshot` fail at LINK (GRDB's own WALSnapshot.swift:20 warns of exactly this); the local image builds SQLite 3.45.1 snapshot-enabled and replaces header + dev symlink + runtime lib so every lookup is consistent. (3) GRDB's checkout carries a custom-SQLite SUBMODULE (swiftlyfalling/SQLiteLib) that the system-SQLite path does not need and that this network truncates repeatedly — skipped in the local image. (4) a persistent SwiftPM cache mount (the per-container cache is ephemeral). **None of this touches the D-55 pin (7.6.1 in both manifests) or the shipped app** — it is the LINUX TEST TOOLCHAIN only; if Leto wants the docker fast loop to keep swift:6.0, the toolchain choice is a Leto ruling (not a re-litigation of D-55). NOT device-verified; the history is local-only (D-4); no session number is device-verified and the demo never records. **LETO'S REVIEW (2026-11-29): CLEAN.** Read: the store persists + migrates (a v1 baseline migrator), the C-18 result is stored WHOLE as sorted-keys JSON with denormalized columns for the list, the trend points EXCLUDE not-assessable sessions, and **an unpublished accuracy is stored as SQL NULL — NEVER a 0** (D-54 §4's "the split says so"). The app-side writer returns an HONEST failure string and never fakes a save; the demo path never records. **THE GRDB PIN MATCHES D-55 EXACTLY: `Tests/Logic/Package.swift` carries `.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.6.1")` — the SAME version project.yml declares, so the graph resolves ONE version.** The swift:6.0 docker-loop finding is LOGGED (the toolchain choice stays a Leto ruling; the pin itself is UNCHANGED — D-55 stands).
- [J-405] DONE (merged to `main` — jess→main #26 @7e8dcdd; LETO'S REVIEW: CLEAN) | Customization settings: tolerance, octave equivalence, vibrato, onset grace, the grade weights, the guide level, the count-in, the metronome | branch:jess | dep:J-401 | build:46146587336@7147da9 (RED — **CROSS-LANE, not Jess's**: Paul's `ReferencePlaybackEngine.swift:111`; every Jess-lane error on the run is GONE — see LOG/BLOCKED) · docker swift:6.0 **497/497** (12 new GradingSettingsTests in `Scoring/` — the gate home) | ac:all persist; the scoring reads the config; there are config-effect tests | ac-met:**LANDED @172dec0 (rebased @e3a0458, app-target fix @7147da9).** (1) THE STORE (`PitchLogic/Scoring/GradingSettings.swift`): device-local, one UserDefaults key (`grading.settings.v1`), absent/corrupt payload ⇒ contract defaults never a crash, EVERY payload key optional (the C-19 absence decode), the weights sum **REJECTED AT SAVE** (C-19 — never normalized; a rejected config never persisted), `haptics` is a UX pref that never reaches `asGradingConfig` (pinned by test). (2) THE CONFIG-EFFECT TESTS (the AC): the SAME synthetic input grades differently under two saved settings — tolerance ±50 hit vs ±10 miss on +25c, octave fold on/off, vibrato extent 50 vs 10 on a mean-centered wobble, pitch-heavy vs sustain-heavy weights reshaped by an in-tune-late + held-flat fixture — and an out-of-bounds hand-edited payload is **CLAMPED-AND-REPORTED at the grading path** (`clampedForGrading()`, every C-19 bound exercised); the session records the settings-derived config by value (C-18). (3) THE UI (`SettingsScreens.swift`): `GradingSettingsScreen` (tolerance ±50/±25/±10, octave toggle, vibrato/onset/breath/golden sliders — every control bounded BY the contract ranges, the live weights sum + the honest refusal line, reset-to-defaults) + `GuideAndTimingScreen` (the four C-19 guide levels, count-in 0/2/4, metronome, haptics); wired into SettingsView's two real NavigationLinks. (4) THE WIRE-INS: `LearnSessionModel.effectiveConfig` = stored settings BASE + the launcher's per-session picks for tolerance/octave/count-in; the launcher's defaults load from the store (nearest-stop mapping for the segmented pickers). | note:**the honesty rail holds: the settings cannot widen tolerance past ±50, cannot renormalize weights, cannot hide an unassessable note; a grade still records the config that produced it.** The app-target compile proof rides with 46146587336 (the semantic FIX commit — portName, the chunk-pipeline resume, doubleRange). NOT device-verified. **LETO'S REVIEW (2026-11-29): CLEAN.** Read: the settings store is DEVICE-LOCAL and survives an absent/corrupt payload with DEFAULTS, a weights set that does not sum is REJECTED AT SAVE (never normalized), every control is BOUNDED to C-19's ranges, and the settings feed the session config that the launcher defaults from — so the grading math reads the config. **THE HONESTY RAIL HOLDS: the settings cannot make the scoring dishonest, and a grade still records the config that produced it.** NOT device-verified.
- [J-406] DONE (merged to `main` — jess→main #26 @7e8dcdd) | The score-contract typealias migration: PitchLogic re-exports the engine-side score types as `public typealias ScoreNote = ScoreContract.Note` (etc., one line per type), so the two modules never export the same public name | branch:jess | dep:P-304 | build:**46080653148@eb6a6f6 GREEN (all jobs)** — EngineCore + PitchLogic suites AND build-ipa (the app target compiles with the `ScoreContract.*` types on the macOS runner) | ac:the EngineCore suite + `logic-tests` + `build-ipa` are green with the namespaced `ScoreContract.*` types in place; `ScoreReviewTests.swift` + `ScoreReviewView.swift` compile **UNCHANGED**; the JSON shape stays byte-identical to C-13.1/C-13.2 (pinned by a test) | note:**PAUL MEASURED WHY THIS ROW EXISTS:** two imported modules exporting the same public type name make an unqualified reference *"ambiguous for type lookup in this context"*, which would turn `logic-tests` AND `build-ipa` RED in files Paul may not touch ⇒ the same-name option is DEAD. The typealias makes it literally ONE type (D-33's "one semantic, never two" residue → zero) and the app's call sites do NOT change. **If Jess's lane is closed, the human may run this under D-48.** Until it lands, the two type sets agree BY JSON — the wire format that crosses the lane boundary. **LETO'S VERDICT: ACCEPTED — the row's concern (D-33's residue → ZERO) is met.** The typealias makes it literally ONE type; the app's call sites do NOT change; the JSON stays byte-identical (C-13.1/C-13.2). **THE TWO TYPE SETS NO LONGER AGREE ONLY BY JSON — they ARE the same type.**
  **JESS HANDOFF (2026-11-27): LANDED @eb6a6f6.** One line per type, exactly D-52 §5's
  shape — the eight struct definitions in `ScoreReview.swift` became
  `public typealias ScoreNote = ScoreContract.Note` (+ `ScoreNoteList`, `BarMapEntry`,
  `ScoreAlignment`, `ScoreAlignmentFile`, `ScoreAlignmentResult`, `ScoreAgreement`,
  `ScoreAlignedNote` = `ScoreContract.AlignedNote`); `ScoreImportError` +
  `ScoreImportService` + `GradingReference` + `ScoreReview` (the consumer logic) are
  untouched and stay Jess-owned. `ScoreReviewTests.swift` + `ScoreReviewView.swift` +
  `MockScore.swift` compiled UNCHANGED (zero edits). **Local docker proof:
  `swift test` (swift:6.0) on Tests/Logic = 383/383 GREEN @eb6a6f6** — the
  JSON-exact decode/round-trip tests passing unchanged against the ScoreContract types
  IS the C-13.1/C-13.2 JSON-identity behavior (Paul's byte-exact pin stays with the
  definition per D-57 §2; nothing re-pinned). Net −257 lines (45+/302−). CI run
  46080653148@eb6a6f6 covers EngineCore + PitchLogic + build-ipa; the row flips DONE on
  its green.
- [J-501] TODO (M5) | Theory engine (D5: pure Swift core v0 — pitch-class sets→triad/7th/inversion/roman numeral, Krumhansl-Schmuckler key, meter from score/beat hint; tonal.js JavaScriptCore optional later) | branch:jess | dep:P-305,L-501 | ac:unit tests on hymn-like progressions; key/chord labels correct on fixtures; no network | note:L-501 rules the tonal.js-vs-Swift split (D5) FIRST — the M5 header carries it as a carried-in ruling
- [J-502] TODO (M5) | Notation UI: OSMD+VexFlow (BSD/MIT) bundled offline in WKWebView; render SATB from NoteTrack→generated MusicXML or imported score; clickable glyphs→glossary popover; highlight current phrase on playback | branch:jess | dep:J-501,P-304 | ac:renders in airplane mode; tap glyph shows explanation; highlight syncs; ADOPT the Muskey notation/page-turn patterns (D-26-safe, same as J-301); prefer real hymn metre from P-304 over the 4/4-every-bar + sixteenth-rounding fallback | note:the M5 long pole; P-304's Shakespeare parser IS landed now (D-52), so the real-metre path is available
- [J-503] TODO (M5) | "Arrange the notes" exercise: drag note blocks onto staff to reconstruct a song phrase; validate against actual harmony/melody; hints (range, chord tones); scoring | branch:jess | dep:J-501,J-502 | ac:generated from any bundle; validation correct; hints work | note:the arrangement grading must reuse the J-401 engine, not a second scoring math
- [J-504] TODO (M5) | Ear training / chord completion: pick chord from song → play N−1 voices (stems or P-501 synth) → user sings missing → grade via J-401; variants: octave up/down, different keys (re-synth transposed), interval drills, functional scale-degree drills; JI/ET toggle (barbershop JI: maj3 −14c, 5th +2c, dom7 −31c) | branch:jess | dep:J-401,P-501,P-502 | ac:exercises generate from bundle; grading reuses J-401; JI/ET changes target cents correctly; octave variants fold | note:UX §13's forward spec; the C-20 transform is the answer key; the JI/ET toggle is a CENTS target, not a new tolerance
- [J-505] TODO (M5) | Content pack v0: ≥20 glossary entries (in-house/PD/CC-BY text), ≥10 exercise templates, PD hymn metadata (title/key/meter/parts; hymnals/CyberHymnal/Hymnary — license-checked, no copyrighted scans in git); BarbershopTags link-out policy (D11) | branch:jess | dep:L-501,J-502 | ac:content schema + items committed; per-item license audit | note:the license audit is Leto's L-501; the BarbershopTags link-out policy is D11's

---

## Leto (Leto edits ONLY this section)

- [L-623] REVIEW (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **#5.1 THE GRADED SESSION'S "START" IS GREYED OUT** | branch:leto | dep:— | ac:the READY sheet offers EVERY part that carries reference notes (the voice parts AND the two-stem VOCALS stem), the Start button is enabled whenever there is something to sing against, and the tolerance / count-in / octave controls are reachable and applied | ac-met:**the pure rule is GREEN in the local Docker `swift:6.1` scratch loop (7/7 new tests); the app-target compile proof is CI's** | note:**THE ROOT CAUSE WAS READ:** `SessionLauncherView.singableParts` filtered on `Part.isSingableVoice`, but `Part.vocals` is NOT a singable voice **and a real import writes exactly ONE note track — `notes/VOCALS.json`** ⇒ the list was EMPTY ⇒ Start disabled, no part chips, no session at all. **THE CONTRACT'S OWN RULE WAS RIGHT AND UNUSED** (`NoteTrackAssembly.carriesReferenceNotes` — the vocals stem DOES carry reference notes). **WHAT LANDED (@622ddb3):** the NEW pure `SessionPartChoice` (PitchLogic) — `offerableParts(tracks:)` / `defaultPart(tracks:)` / `isOfferable(_:tracks:)` — which asks the contract's question ("does this stem carry notes a singer can follow?"), requires a NON-EMPTY track (an empty track is the absence of a song, not a song), and returns the parts in **C-1's DISPLAY order** (`sortOrder` — the old `Part.allCases.filter { … }` used the enum's DECLARATION order and put BASS first, so a four-voice bundle defaulted to BASS). The launcher and `LearnSessionModel.init` both use it now (the model ALSO fell back to `.bass` — a part with no track — so the session graded silence). **7 new tests, GREEN locally.** NO CONTRACT CHANGE.
- [L-624] REVIEW (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **#4.6/4.8/4.9 THE REGION LOOP LOOPS THE SLIDER, NOT THE AUDIO** | branch:leto | dep:— | ac:arming OR clearing the loop re-cuts the AUDIO schedule in both directions (the audio plays the region and loops; clearing it plays on); the slider always tracks the audio clock; the transport's loop state and the audio's schedule can never disagree | ac-met:**the pure decision is GREEN in the local Docker scratch loop (9/9 mixer device-trip tests); the app-target compile proof is CI's** | note:**THE ROOT CAUSE WAS READ:** `MixerPlayer.toggleLoopAroundCurrent()` changed the UI MODEL only — the already-scheduled audio segment was never re-cut. Arm the loop while playing ⇒ the slider wrapped at the loop's end (the UI-only wrap in `TransportModel.setPosition`) while the audio played on to the end of the file ("only the slider loops"); clear it ⇒ the truncated segment stayed in force, so playback only resumed when the human dragged the slider (a drag re-schedules) ⇒ "loop off occurs only when I manually move the slider" and "it cannot play with loop off". **WHAT LANDED (@2ae0726):** the toggle's DECISION moved into the pure `TransportModel.toggleLoopAroundCurrent()` (pinned: arm a 10 s region around the position, clamped to the song's end; the second press RELEASES it — a real toggle, not a play/pause), and the app now **re-cuts the audio schedule on every toggle, in both directions** (`scheduleAll(from:)`), so the region really loops (the segment's completion handler re-arms it at the region's start) and releasing it plays on to the end of the file again.
- [L-625] REVIEW (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **#4.3/4.4 MUTING ONE TRACK MUTES BOTH** | branch:leto | dep:— | ac:any mixer change that can alter ANOTHER lane's resolved gain re-applies ALL lanes' gains; a solo-silenced lane reads "silenced by solo" (never "muted"); the mute and solo buttons stay independent and the fader never unmutes | ac-met:**the pure rule is GREEN in the local Docker scratch loop (9/9 mixer device-trip tests); the app-target compile proof is CI's** | note:**THE PURE MODEL WAS RIGHT (11 green tests) — THE AUDIO LAYER WAS THE BUG:** `MixerPlayer.setMuted` re-applied ONLY the changed lane's gain. **But muting the SOLOED lane silently DISARMS the solo** (a muted lane is not an *effective* solo), which changes EVERY OTHER lane's resolved gain — and those lanes were never re-applied, so they stayed at the solo's zero ⇒ **TOTAL SILENCE** ("pressing mute for one track mutes both tracks"). **WHAT LANDED (@2ae0726):** (a) `setMuted`/`setFader` now re-apply **ALL** lanes' gains (the unchanged ones are skipped, so it is still cheap); (b) the gain glide carries a per-lane GENERATION and runs as a cancellable main-actor Task, so a stale ramp can never overwrite a newer target; (c) the NEW pure `MixerModel.isSilencedBySolo(_:)` and the UI readout — a lane silenced by ANOTHER lane's solo says **"silenced by solo"**, never "muted" (the old readout said "muted" for both, so pressing S looked exactly like pressing M on every other lane — the human's "pressing solo(s) activates the mute button").
- [L-626] REVIEW (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **#7.5 + #10 THE LEARN TAB STILL SHOWS THE MOCK ENGINE** | branch:leto | dep:— | ac:the tuner and the session's live trace use the REAL microphone path by default (the mock singer is never the default and is labelled wherever it remains); the live pitch trace is drawn over the song while the song plays | ac-met:**the app-side change is written and COMMITTED (@b1a552d); the app-target compile proof is CI's** | note:**THE ROOT CAUSE WAS READ:** `RibbonModel.sourceMode` defaulted to `.demo` — the M1 **MockEngine** singer — so the "live" ribbon the human was watching was SYNTHETIC; only an explicit switch to `.liveMic` ran the real `LivePitchFacade` + `MicChunkSourceFactory` (and `MicCapture` IS in the app target, with `MicCaptureEngine` setting `.playAndRecord` itself). **WHAT LANDED (@b1a552d):** the default is now `.liveMic` — **the real microphone**. The demo path still exists (it is the M1 device-demo input and the regression fixture) but is never what a human sees first, and the meter's caption says which one is running ("Live: the input level is the real microphone" / "Preview: MockEngine singer… a SIMULATED input level"). If the mic is unavailable the live source answers UNVOICED — the honest no-signal state, never a fake singer. **THE SESSION'S OWN PATH WAS ALREADY REAL** (`RibbonSessionFrameProducer` → the causal MPM/YIN ribbon); it could not be reached at all because the session could not start (L-623).
- [L-627] REVIEW (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **#7.5 THE LATENCY CALIBRATION HAS NO UI AT ALL** | branch:leto | dep:— | ac:the calibration is SETTABLE from the app (a manual offset + a reset, and a route-bound measurement where it can be measured), it PERSISTS (`LatencyCalibration.save/clear` already exist), and the session + the Learn tab show the resulting badge (the honest "not calibrated" state when there is none) | ac-met:**the app-side change is written and COMMITTED (@b1a552d); the app-target compile proof is CI's** | note:**THE ROOT CAUSE WAS WORSE THAN A BROKEN WIDGET:** `LatencyCalibration` has `load`/`save`/`clear` in PitchLogic and the SESSION READS IT — but **nothing in `App/**` ever WROTE it**. The tuner carried a `LatencyStubRow` — a **DISABLED** slider on a DIFFERENT store (`@AppStorage("latencyCompensationMs")`, which the grader never reads) labelled "real loopback calibration ships in M4" long after M4 shipped — and Settings → Audio carried a STATIC row ("stub lives in the tuner today") that was not a control at all. **THE CHECKLIST'S "CI" VERDICT FOR 7.5 WAS WRONG ABOUT THE CONTROL ITSELF.** **WHAT LANDED (@b1a552d):** the NEW `LatencyCalibrationView` (the model + the shared control + the Settings page) — it writes the store the GRADER READS (`LatencyCalibration.defaultsKey`), so the number the user sets is the number the session applies; the control shows the resolver's own badge (uncalibrated / manual / route-changed) and offers Apply + Reset; it is reachable from **Settings → Audio → Latency calibration** AND from the Learn tab (the stub row is GONE — it is the same control now). The C-20 §4 sign is unchanged (≥ 0 = the live path is LATE). **THE LOOPBACK MEASUREMENT IS NOT IMPLEMENTED AND THE UI SAYS SO** — the app would have to emit a click and hear it on the mic; the manual offset is the honest way to set it today.
- [L-628] DOING (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP** + recommendation 3; D-64) | **#7.2 "USE FILE FROM FILES" NEVER OPENS A PICKER** — "7.2 = NV/fail" | branch:leto | dep:— | ac:the Models screen opens a REAL document picker for every manifest model; the picked file is verified against the manifest's SHA256 and cached under the canonical name; a file that does not match is REFUSED and stated, never cached | ac-met:pending | note:**THE ROOT CAUSE IS READ:** `ModelDownloadService.adoptFromDocuments` SCANS the app's Documents folder for a file whose SHA256 matches — **there is no document picker at all**, so the human cannot choose a file and the button can only ever say "no file in the Files container matches". **THE FIX: `fileImporter` (SwiftUI) → the SAME SHA256 verification → the cache.** This is ALSO recommendation 3 ("for tier B and other files with strict permissions we will need add the ability to import the files… so people can use them personally afterwards") — the SHA256 anchor is NOT weakened; an unknown or NC weight set does not become ship-safe.
- [L-629] DOING (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP** + recommendation 2 + item 9; D-64) | **#9 THE WEIGHTS MUST BE IN THE APP** — "add all necessary weights in the app for now. i expect the basic pitch" | branch:leto | dep:— | ac:the built IPA carries the manifest's weights (htdemucs, basic-pitch, swiftf0, silero-vad) so the app works offline from the FIRST launch with no download step; every bundled file is verified against the manifest's SHA256 at BUILD time; the app prefers the bundled copy and falls back to the one-time download | ac-met:pending | note:**THE RAILS ARE UNCHANGED (D-64 §4):** the weights NEVER enter git (AGENTS §4) — **CI DOWNLOADS them at BUILD time, verifies each against the manifest's trust anchor, and EMBEDS them in the app bundle as resources.** `nmp.onnx` stays **TIER C (D-46)**: study / sideload / personal use only, NEVER a commercial / App Store build (X-401 unchanged), NEVER called clean, and the in-app licenses screen keeps stating the NC provenance. **The human's own ruling is the authorization for the SIDELOADED build.** The app's model lookup grows a "bundled first" branch; the one-time download stays as the fallback.
- [L-630] TODO (M5-prep — recommendation 1; D-64) | **THE IMPORT MUST BE ABLE TO RUN IN THE BACKGROUND** — "allow the import to take place in background while a person does other things in the app" | branch:leto | dep:— | ac:the import keeps running while the user moves around the app; the app registers a `BGProcessingTask` so iOS can grant it time when the app is backgrounded; the UI states plainly what is true and never promises unbounded background execution | ac-met:pending | note:**THE HONEST VERSION (D-64 §3):** the import already continues while the user navigates (it is an async task, not a modal) and must KEEP doing so; **PLUS** a `BGProcessingTask` registration; **PLUS** an honest caption ("the import continues while you use the app; if iOS suspends the app, re-open it and the import resumes from its last completed stage"). **A FULLY RESUMABLE STAGE-BY-STAGE IMPORT IS A FOLLOW-UP ROW, NOT A CLAIM** — iOS decides how long a background task runs.
- [L-631] DOING (M5-prep — **THE HUMAN'S FIRST DEVICE TRIP**; D-64) | **THE VERIFICATION CHECKLIST GETS THE DEVICE COLUMN** — the human walked `Docs/VERIFICATION-CHECKLIST.md` and reported PASS / FAIL / NV for every item | branch:leto | dep:— | ac:the checklist carries the human's verdict for every item they walked, the FAILED items name the row that owns the fix, and the doc's "what is proven" table no longer claims a CI verdict where the device says otherwise | ac-met:pending | note:**THE FIRST REAL DEVICE FEEDBACK IN THE PROJECT'S HISTORY — IT FOUND DEFECTS NO AMOUNT OF CI PROVED** (the session could not start; the mixer's loop and mute/solo never touched the audio; the latency calibration had no UI; the tuner was the mock singer). **NO DEVICE NUMBER IS FABRICATED (D-51 §5):** the doc records WHAT THE HUMAN OBSERVED, never a measurement we did not take. The roots are in D-64 §2; the fixes are L-623…L-630.
- [L-620] DOING (M5-prep — the human's THIRD list, 2026-12-03; **D-63 extends D-62's lane deviation to this row**) | **#3 THE PER-VOICE SPLIT** — "everything is being taken as vocals and is not being seperated based on the voice e.g T1" | branch:leto | dep:L-613 | ac:the import produces the per-voice reference note tracks the human's voice set asks for (T1, T2, …), the parts reach the bundle + the learner + the mixer, and the split is LABELLED for what it is | ac-met:**the engine side is COMPILED and GREEN (359/359 EngineCore tests) — the WIRING is not done** | note:**THE ROOT CAUSE IS READ, NOT GUESSED: the basic-pitch bridge has ALWAYS returned the model's MULTI-F0 POSTERIOR (the per-frame pitch bins — "four voices here, here are their four pitches") and P-303's voice assignment has ALWAYS been able to turn that posterior into per-part note tracks — MEASURED at macro part accuracy 1.000 (frozen SATB fixture) and 0.989 (moving one) in Docs/BENCHMARKS.md §5.3, with the configuration pinned against the Python mirror by `VoiceAssignmentTests`. THE IMPORT PATH THREW IT AWAY: `BasicPitchTranscriber.runBridge` read only the bridge's DECODED note events (one flat pitch list) and the bridge's `salience` array was DISCARDED ⇒ every imported song was one VOCALS track and no voice ever existed. THIS IS A WIRING GAP, NOT A RESEARCH GAP.** **WHAT LANDED SO FAR (LOCAL, UNPUSHED at the handoff):** the NEW portable `Engine/Sources/EngineCore/Transcription/VoiceTrackAssembly.swift` — the `VoiceSetPreset` enum (`mixed` / `barbershopQuartet` [T1, T2, Baritone, Bass] / `barbershopQuintet` [T1, T2, Baritenor, Baritone, Bass]) with the picker's copy, and `VoiceTrackAssembly.tracks(salience:frameCount:parts:duration:)` — the PURE bridge from the posterior to the contract's per-part NoteTracks (the table → `VoiceAssignmentEngine.assign` → the D-41 4.0 s phrase grid → `buildTracks`), where EVERY asked-for part gets a track (an EMPTY one when the voice never sang — the absence is data, never a padding). The whole EngineCore suite is GREEN in the local Docker `swift:6.1` loop (359 tests / 0 failures). **WHAT IS STILL OPEN (the next chat's list):** (1) the app-side capture of the bridge's `salience` array (today it is dropped on the floor); (2) the import seam — `ImportOrchestrator` needs a voice-track seam and the per-voice parts must ENTER `parts[]`; (3) **THE STEM QUESTION — THE OPEN DESIGN DECISION:** a manifest part REQUIRES a stem file, so a per-voice part needs per-voice audio, and the two candidate shapes are (a) a pitch-tracked isolation (a BEST-EFFORT separation with audible bleed) and (b) a GUIDE stem (the mix gated to one voice's notes — NOT a separation). EITHER WAY the UI must say which one the human is hearing, and NEITHER may be called "an isolated voice" (D-63 §4); (4) the import setup sheet's VOICE-SET picker (the engine never guesses a voicing from the mix — D-63 §3) + the done screen's honest report of what was assigned; (5) the per-voice ranges/calibration then become real (L-621). **NOTHING HERE IS DEVICE-VERIFIED** (D-51 §5) — the split is a heuristic the human checks on the piano roll and corrects.
- [L-621] DOING (M5-prep — the human's THIRD list, 2026-12-03; **D-63 extends D-62's lane deviation to this row**) | **#2 THE VOCAL RANGES + CALIBRATION** — "when am i supposed to see the vocal ranges and calibration??" | branch:leto | dep:L-620 | ac:the ranges are VISIBLE without hunting, and the calibration is reachable and named | ac-met:**the app-side change is written (LOCAL, UNPUSHED at the handoff); the compile proof is CI's** | note:**THE ROOT CAUSE: the ranges EXISTED (C-6.1's presets in `PartRangeChips` — the same table the tuner draws and the assignment engine scores against) and the calibration EXISTED (`PartCalibration` + the per-song overlay inside `NoteTracksScreen`), but BOTH were buried — the ranges were only a band inside the tuner ribbon, and the calibration only sat at the bottom of a screen reached as "Piano roll" from a song's inspector. The human could not find either, and the honest answer ("they are there, somewhere") is not an answer. WHAT LANDED:** the LEARN TAB now carries a **"Vocal ranges"** card listing EVERY voice part's contract range (the same `PartRangeChips.all` rows the tuner and the assignment use) with a line that says exactly where the per-song calibration lives (Library → the song → Piano roll → ranges); the inspector's entry is renamed **"Piano roll & vocal ranges"** and its hint now names the range calibration; the library's state is hoisted into `RootTabView` so the Learn tab sees the same truth (one model, one disk scan). **THE RANGES BECOME PER-VOICE FOR REAL SONGS ONLY AFTER L-620 LANDS** — a two-stem bundle has only a VOCALS part, so there is no voice range to calibrate until the bundle carries T1/T2/… The copy says so.
- [L-622] DOING (M5-prep — the human's THIRD list, 2026-12-03; **D-63 extends D-62's lane deviation to this row**) | **#1 THE DEMOS GO AWAY ONCE THE HUMAN HAS CONFIGURED SOMETHING** — "remove the demos once you configure something" | branch:leto | dep:L-617 | ac:no demo content sits next to the human's own songs once a real song exists; the first-run demo survives only while the library is empty | ac-met:**the app-side change is written (LOCAL, UNPUSHED at the handoff); the compile proof is CI's** | note:**L-617 removed the demo ROWS from the library; these were the demo SURFACES that survived it, and they were the ones the human hit.** WHAT LANDED: (a) the LEARN TAB's "Start a graded session (demo)" is now a FIRST-RUN affordance — while the library holds no real song it is offered (labelled synthetic, everywhere); once the human imports something it is GONE and the tab points at the real path (Library → the song → "Learn this song (graded session)"); (b) a REAL SONG'S INSPECTOR carries NO demo entries any more — "Piano roll (demo mock tracks)" and "Score & alignment (demo mock tracks)" are REMOVED, and the UltraStar export NEVER falls back to the synthetic demo tracks for a real song (a file exported under this song's name must be THIS song's notes) — when the bundle has no note tracks it says so honestly instead; (c) the library's state moved into `RootTabView` so both tabs read one truth. **THE MOCK ENGINE ITSELF STAYS** — it is the engine lanes' test fixture and the mock import engine's source; only the shipped demo SURFACES go.
_— M0/M1/M2 rows are closed: see `Docs/QUEUE-ARCHIVE.md` (search by task ID) —_

- [L-205] TODO (HUMAN — carried from M2 by D-38) | **THE M2 DEVICE DEMO (UX §10.2) — DEFERRED to M3, NOT DONE.** It rides with J-210's ONE trip; the human logs the result in this row | ac:the checklist is walked on the device; the device RTF/RSS/thermal are logged | note:**NOT RUN — M2 is NOT device-verified**
- [L-601] DONE (M5-prep — the human's 2026-11-30 issue list; **the human ordered Leto to do EVERYTHING himself**) | **#1 THE FALSE "STORAGE FULL"** — the import pre-flight measured the PICKED FILE's volume (a Files/iCloud provider reports ITS quota, not the phone's) with the low-water OPPORTUNISTIC capacity key, so an import refused on a device with gigabytes free | branch:leto | dep:— | ac:the pre-flight measures the APP CONTAINER's volume with `volumeAvailableCapacityForImportantUsage`; a source-file volume reading and an unknown reading NEVER refuse an import; the decision is pure + unit-tested in PitchLogic | ac-met:**the run 46535096294@49d78af is GREEN 9/9 (build-ipa included ⇒ the IPA the human installs)** | note:the root cause was READ (not guessed): `ImportModel.beginImport()` asked `info.url` (the picked file) instead of `store.root` (Application Support) and used `volumeAvailableCapacityForOpportunisticUsageKey` (the low-water mark). The fix is `ImportModel.availableCapacityBytes(at:)` + `ImportDiskBudget.verdict(sourceBytes:availableBytes:measuredOn:)` with the new `ImportCapacitySource` enum; three new PitchLogic tests pin the rules. **THE HUMAN CAN INSTALL AND TEST THIS NOW** (run 46535096294's IPA artifact)
- [L-614] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#5 THE MIXER SEEKER** — the slider drifts, then restarts/looping while the song keeps playing | branch:leto | dep:L-601 | build:**46633261854@467a259 GREEN 9/9** (the earlier 46595842653@433414c was RED on ONE of my own new assertions — see the LOG) | ac:the seeker tracks the audio; no audible restart on a drag; no phantom loop | ac-met:**the run is GREEN 9/9 (build-ipa included ⇒ the IPA the human installs)** | note:the position now comes from the AUDIO CLOCK (the player node's own render timeline, one dedicated clock node) through the new pure `TransportModel.setPosition(_:)`; the drag only moves the playhead (`scrub`) and the audio jumps ONCE on the finger lift (`commitScrub`); every schedule carries a GENERATION so `node.stop()`'s stale completion handler cannot re-arm the schedule (that WAS the restart loop); with a loop armed the segment now ends AT THE LOOP'S END. **THE RED WAS READ, NOT ASSUMED: the two failures were BOTH in my own new assertion `testPreferredFocusTargetPrefersTheVoice`, which encoded the VOICE-RANK prose ("bass < t1") while the contract's NUMERIC `sortOrder` is the DISPLAY order (t1 = 2 < bass = 6 — C-1 + D-18.4 say `Part.bass < Part.t1` is FALSE). The implementation was RIGHT and the TEST was wrong; the fix is the test, and the behaviour is unchanged.**
- [L-611] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#2 THE OPTIONAL INSTRUMENT-REMOVAL BYPASS** — the setup sheet asserts "Instruments are removed automatically"; the user must be able to BYPASS the removal (a cappella songs have no instruments to remove) | branch:leto | dep:L-601 | build:**46645294953@f7e216f GREEN 9/9** | ac:the setup sheet offers the choice; the engine skips separation when bypassed and the bundle says so honestly | ac-met:**the run is GREEN 9/9 (build-ipa included)** | note:the bypass is a REAL engine path, not a label: `SourceOnlySeparator` (NEW, EngineCore) copies the decoded mix into ONE MONO vocals stem (D-8) and the bundle carries `hasInstrumental = false` with a single VOCALS part — the same shape D-9 already defines for an a cappella import, so NO contract key changes (V15 holds). It is PORTABLE (WAV only), so the whole path is Linux-tested in the EngineCore CI job. The separator is INJECTED, so the orchestrator's shape, the C-8 bands and the C-2.2 atomic publish are untouched. **A REAL CONSEQUENCE: a bypassed import needs NO MODEL — the 84 MB weights are only required when the accompaniment is actually removed.** V15 is now ENFORCED IN THE ORCHESTRATOR (a manifest may not claim `hasInstrumental = true` with no instrumental stem — that would have failed the import on a bundle the ENGINE produced). The choice persists in the device-local `ImportSettingsStore`, and the done screen says what actually happened ("Imported as-is — no separation was run"). 5 new EngineCore tests + 8 new PitchLogic tests.
- [L-612] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#3 THE OPTIONAL THERMAL REGULATOR** — the chunked driver's thermal pacing is hard-wired; the user must be able to turn the regulator OFF | branch:leto | dep:L-601 | build:**46645294953@f7e216f GREEN 9/9** | ac:the pacing is configurable and the choice reaches the driver | ac-met:**the run is GREEN 9/9 (build-ipa included)** | note:`ThermalPacing` is now a NAMED, TESTED value in EngineCore (`standard` / `disabled`); `DemucsEngine` takes the table as a parameter and the app passes `ThermalPacing.disabled` when the regulator is off. The driver still owns the waiting (it is the only thing that knows the window boundaries) — the choice is the TABLE, not the mechanism. The copy states the trade in both states (full speed, hotter device; iOS still protects the device on its own — PitchNotes only removes its OWN artificial waits). Proved by a new EngineCore test: with the regulator OFF the driver NEVER waits, even in the `critical` state.
- [L-613] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#4 THE NOTE-TRACKER PIPELINE** — the basic-pitch bridge + NoteTrackBuilder + VoiceAssignment exist on `main` but NOTHING called them: the bridge was absent from `project.yml`, `SongBundleImportEngine.noteTrack` threw, and `ImportOrchestrator` wrote no notes | branch:leto | dep:L-601 | build:**47084072450@f4dc2be GREEN 9/9** (the FIRST attempt 46740226221@ee90eac was RED on ONE C++ error — the root cause is in the LOG) | ac:the pipeline runs end to end OR the gap is documented honestly with the reason | ac-met:**END TO END, AND THE CI COMPILE PROOF IS GREEN 9/9** (build-ipa included ⇒ the IPA the human installs). The portable half is GREEN IN THE LOCAL DOCKER `swift:6.1` LOOP (8 new EngineCore tests; the whole EngineCore suite 359 tests / 0 failures) and 4 new PitchLogic tests run green in a scratch package (GRDB's clone still dies on network resets) | note:**WHAT LANDED:** (a) `project.yml` wires the bridge by the DemucsShim precedent — `Engine/Transcription/BasicPitchBridge.cpp` + the new `BasicPitchTranscriber.swift` + `vendor/basicpitch/src/{midi_notes,ort_inference}.cpp` are app-target sources; a NEW `Engine/Transcription/module.modulemap` makes `import BasicPitchShim` resolve; `HEADER_SEARCH_PATHS` gains `Engine/Transcription`, `vendor/basicpitch/src`, the ALREADY-VENDORED Eigen (D-39 §5 — no second copy) and `$(BUILT_PRODUCTS_DIR)/onnxruntime.framework/Headers` (the ONE ORT, D-39 — the iOS slice is a STATIC archive, so no new @rpath surface); `SWIFT_INCLUDE_PATHS` gains `Engine/Transcription`. (b) `vendor/basicpitch/src/ort_inference.cpp` resolves `<onnxruntime_cxx_api.h>` through `__has_include` (framework-style OR flat) so the app build AND the basicpitch-spike compile the SAME vendored file — no build-time shim, and a loud `#error` if neither is found (D-39 §7, Leto's lane). (c) `BasicPitchTranscriber` (Engine/Transcription) is the missing CALL PATH: PCMWaveReader → `AudioResampler` (44.1 k→22.05 k, the model's native rate) → `pitchnotes_basicpitch_transcribe` → `[TranscribedNote]` → `NoteTrackBuilder.build` → the NoteTrack. (d) `ImportOrchestrator` gained the ASYNC seam `NoteTrackProduction` and writes `notes/<PART>.json` + `notesFile` + per-part `noteConfidence` + C-2.1 `meanNoteConfidence` INSIDE the C-8 assembling band (0.90→0.96, monotonic, the part named) — the human's #9 rule, inside the contract's own banding. (e) `SongBundleImportEngine` takes the seam (default nil = the M2 shape) and `RealImportEngineFactory` injects it with the VERIFIED weights path from the app's model cache; `ImportNoteTracks` (PitchLogic, 4 tests) gives the done screen its three honest sentences. **THE RULES ARE PURE AND TESTED** in the new `NoteTrackAssembly`: V10 naming, C-2.1's mean over the parts that CARRY a track (0.0 when none), the per-part mean, and `carriesReferenceNotes` (the accompaniment and VP do not carry notes; the two-stem VOCALS DOES — this is NOT `Part.isSingableVoice`, which excludes VOCALS on purpose). **THE ACCEPTABLE FALLBACK WAS NOT NEEDED** — but every honest behaviour it demanded is present: a conformer that returns nil leaves a VALID bundle with no notes; a conformer that throws fails the WHOLE import (C-2.2); a missing basic-pitch model does NOT block the import (the L-611 bypass precedent) and the app states why. **THE TIER C RAIL IS UNTOUCHED AND CARRIED THROUGH (D-46/D-53):** `nmp.onnx` was trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒ study/sideload only, NO sign-off promotes it (X-401), never called clean; the app's copy never claims otherwise. **THE RED AND THE FIX (the next chat must NOT re-diagnose this):** run 46740226221@ee90eac FAILED in `build-ipa` with ONE error — `error: no matching constructor for initialization of 'basic_pitch::NoteEvent'` at `vendor/basicpitch/src/midi_notes.cpp:128` and `:325`. ROOT CAUSE: the vendored basicpitch used C++20's PARENTHESIZED aggregate initialization (P0960, a C++20-only spelling) and the app target compiles the vendored C++ as `gnu++17` (`project.yml`, pinned for demucs per D-32.4 / X-201) — the basicpitch-spike compiles the same file with `-std=c++20`, so the C++17 spelling was NEVER exercised. FIX (`f4dc2be`, `vendor/**` is LETO's lane per D-39 §7): the two constructions are now `push_back(NoteEvent{...})` with explicit `int` casts — braced aggregate init is valid in C++17 AND C++20 and fills the SAME five members in the SAME order. PROOF (local): compiles clean under BOTH `clang++ -std=gnu++17` AND `-std=gnu++20`; a value-parity harness asserted all five members equal between the upstream and the patched spelling (PARITY OK), so the spike's parity assertion still holds; PATCH 8 is logged in `vendor/basicpitch/patches.log` and the README's count is 8. **THE CI PROOF IS GREEN:** run 47084072450@f4dc2be is GREEN 9/9 — build-ipa (the app-target compile of the C++ bridge + the vendored basicpitch under the ORT pod) AND the basicpitch-spike's parity assertion (the patched spelling decodes the SAME note events as the Python reference) AND logic-tests AND every other spike. **WHAT IS STILL NOT PROVEN:** ON NO DEVICE has the model itself been run — the onboarding of the weights, the on-device RTF and the UI result are NOT device-verified (D-51 §5).
- [L-615] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#6 THE S/M BUTTONS** — solo ignores mute; a fader move silently unmutes; every press forces the `.custom` preset | branch:leto | dep:L-601 | build:**46633261854@467a259 GREEN 9/9** | ac:solo/mute resolve correctly under every combination; the decisions are pure + unit-tested | ac-met:**the run is GREEN 9/9** | note:the resolution order is MUTE → EFFECTIVE SOLO → FADER; `setFader` NEVER clears the mute; **M AND S ARE INDEPENDENT**; the preset picker gained a Custom segment; the S button lights on the EFFECTIVE state. 11 new unit tests, all green.
- [L-616] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#7 THE MISLEADING MIXER DEFAULT** — the setup sheet shows the vocals at −2 dB while the audio plays loud, because `prepare()` never applies the model's gains | branch:leto | dep:L-601 | build:**46633261854@467a259 GREEN 9/9** | ac:the displayed dB and the rendered gain agree from the first frame | ac-met:**the run is GREEN 9/9** | note:`prepare()` now calls `applyAllGains()` (the nodes start at volume 1.0, so the app used to DISPLAY the focus attenuation while the AUDIO played every lane at full level); the default focus is `MixerModel.preferredFocusTarget` — a voice part, else the VOCALS stem, in CONTRACT DISPLAY order (C-1 `sortOrder`; the old default `parts.first` was the INSTRUMENTAL for a two-stem bundle).
- [L-617] DONE (M5-prep — the human's list; **the run is GREEN 9/9**) | **#8 THE DEMO ROWS** — the library always merges four MockEngine demo songs; the human wants REAL songs and will supply the files | branch:leto | dep:L-601 | build:**46649136369@13b12f0 GREEN 9/9** | ac:the demo rows are gone from the library; the human's file ask is recorded | ac-met:**the run is GREEN 9/9 (build-ipa included ⇒ the IPA the human installs)** | note:`LibraryCatalog.makeCatalog()` and the mock generators are REMOVED, not merely unused (a demo row cannot creep back in silently); the MockEngine itself is untouched — it is the ENGINE-lanes' test fixture and the mock import engine's source. The empty library is an honest first-run screen and it now says HOW to get a song onto the phone (tap +, or copy a file into the app's folder over USB — Finder → On My iPhone → PitchNotes; the app exposes Documents via `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`). The "demo row" wording is gone from the row caption, the storage header and the bundle inspector.
- [L-618] DONE (M5-prep — the human's list; **the fix run is GREEN 9/9**) | **#9 PROGRESS INDICATORS** — every process that takes time shows a progress indicator (import, download, delete, cleanup, processing) | branch:leto | dep:L-601 | build:**46662794213@a2b93aa GREEN 9/9** | ac:no long operation runs without a progress indicator | ac-met:**the run is GREEN 9/9 (build-ipa included ⇒ the IPA the human installs)** | note:the root cause was READ (not guessed): `StorageModel`'s delete-all / clean-up only set a `statusMessage`, the storage screen's `isLoading` was never RENDERED, and the library's delete, the history's read/delete and the corrections' read had no indicator at all — a long job looked like a frozen app. **THE RULE IS NOW IN CODE, NOT CONVENTION:** the NEW pure `LongOperationProgress` (PitchLogic) enforces FOUR things in logic — (1) an operation CANNOT start twice (the control stays disabled; a double tap cannot launch two deletes), (2) the fraction NEVER goes backwards (clamped 0...1), (3) an operation that cannot say how far along it is is INDETERMINATE (a SPINNER, never a bar frozen at 0% — the same honesty rule as C-12's "not assessable"), (4) only a RUNNING operation changes (a late callback cannot resurrect it). **17 new tests, green in the local Docker `swift:6.1` loop.** The app renders ONE shared `LongOperationProgressView` (App/Sources/Design) over that state: the storage LOAD + DELETE-ALL (DETERMINATE, "Deleted 3 of 12 songs…", one step per bundle) + CLEAN-UP (indeterminate — the count is only known after the walk); the LIBRARY delete (the indicator sits on the row it is deleting; the swipe action is disabled while it runs); the HISTORY load (moved OFF the main actor — the screen no longer flashes "No sessions yet" before the read lands) + delete; the NOTE-TRACKS corrections read; and the MODELS "use the file from Files" path (now INDETERMINATE — it reads and checksums the file, so a bar at 0% claimed progress it does not have; the download keeps its determinate bar). **ALREADY HONEST, UNCHANGED:** the import's C-8 determinate bar, the session's "Grading…", the UltraStar export's spinner, the score review's "Reading the score…". NO CONTRACT CHANGE (C-8 is untouched). **KNOWN BOUNDARY (stated, not hidden):** the session's START arms the reference stems + the microphone synchronously (well under a second) and the count-in ring covers it — arming is not a long operation.
- [L-619] DONE (M5-prep — the human's list; **the run is GREEN 9/9**) | **#10 THE GRADED-SESSION INTERFACE** — the session screen is not Smule/Simply-Sing shaped; the human asked "is that the plan?" | branch:leto | dep:L-601 | build:**47130137396@85fa172 GREEN 9/9** (the FIRST attempt at this SHA was RED only because GitHub could not hand the macOS runner a `logic-tests` job — "The job was not acquired by Runner of type hosted even after multiple attempts", a macOS arm64 CAPACITY artifact; the job was re-run on the SAME SHA and went GREEN — NOT a code failure) | ac:the honest answer is recorded AND the session screen carries a scrolling note highway + a live pitch trace | ac-met:**the run is GREEN 9/9 (build-ipa included ⇒ the IPA the human installs)** | note:**THE HONEST ANSWER IS NO — it was NOT the plan, and the plan was never Smule-shaped.** `App/Sources/Features/Learn/SessionView.swift` was a header + a count-in ring + a markers row (one dot per reference note) + a results section (grade numeral, accuracy, a heatmap strip, the weakest phrases) ⇒ there was NO scrolling note highway and NO live pitch trace; the human was reading the screen correctly. **WHAT LANDED (@85fa172):** (a) NEW `Tests/Logic/Sources/PitchLogic/SessionHighway.swift` — the PURE rules: `notes(reference:environment:markers:)` (the bars on the TRANSFORMED view axis, the grader's reference pitch incl. D-22 tuning), `sungCents(for:)`, `playheadTime(for:)`, `tracePoint(id:frame:notes:environment:config:)` (the tuner's decision; an unvoiced frame is a GAP, never an interpolated pitch; a frame below the breath gate is not sung), `visibleCentsRange(notes:)` and `layout(playheadT:viewportWidth:viewportHeight:centsRange:)` → a `PianoRollLayout`; (b) NEW `App/Sources/Features/Learn/SessionHighwayView.swift` — the Canvas: the grid (the tuner's, on the roll's layout), the bars (coloured by the session's marker classes — hit green / miss orange / silent HOLLOW / open neutral), the live trace (the tuner's merged runs, dashed when low confidence, a break at every gap), the playhead line, and a legend (colors never carry meaning alone); (c) `LearnSessionModel` publishes `highwayNotes` / `highwayTrace` / `highwayPlayhead_s` — the trace point is decided on every buffered frame (the tuner's mapping, the session's axes), the trail is a ROLLING 8 s buffer (the full history stays in `liveFrames` for the grader), the bars are rebuilt when a verdict lands, and `traceConfig` is CACHED (the settings store must not be read 62 times a second); `selectedPart`/`tolerancePreset`/`octaveEquivalence` now refresh the highway; (d) `SessionView` shows the highway in READY / COUNT-IN / ACTIVE / PAUSED, above the markers row (the markers row stays — it is the accessible, per-note text list), with an honest caption (the DEMO path says the line is a synthetic singer). **THE GEOMETRY IS REUSED, NEVER INVENTED:** `PianoRollLayout` (the app's one time/pitch geometry) + the tuner's tokens (90 px/s, the playhead fixed at 30%) + `RibbonMapper` (the tuner's states — one mapping) + `SessionFeedback.marker` (the session's own verdicts) ⇒ ONE geometry and ONE mapping in the app. **NO CONTRACT CHANGE, NO NEW GRADING MATH** — the highway is a VIEW over what the J-401 grader already produces. **THE LOCAL PROOF:** the scratch package (the full `Tests/Logic` package's GRDB clone still dies on network resets ⇒ the full suite stays CI-only) — 20/20 SessionHighway tests GREEN in the local Docker `swift:6.1` loop. The scratch recipe needed ONE fix: `SessionHistoryAnalysis.swift` depends on the GRDB-only `SessionHistoryEntry`, so it is excluded from the scratch copy too.
- [L-301] DONE | Contract v1.1 (the additive NoteTrack metadata + the correction overlay + the optional salience) | branch:leto | dep:P-305 | ac:ratified; both lanes ack | ac-met:**v1.1 ratified @cd909c6 (D-44) and then v1.1.1 by D-47 (the additive C-15/C-16/C-13.2/C-11 gaps + the MusicXML UTI) — both on `main`**
- [L-302] DONE | CI: the `basicpitch-spike` job REAL + the extended synthetic SATB fixture generator + the `bench-v2` job | branch:leto | dep:P-301,P-001 | ac:green; the fixtures ≤1 MB | ac-met:both jobs exist on `main`; the REAL runner lands with P-301 (the job was RED BY DESIGN until then, which is the designed dependency signal — never a fix task)
- [L-303] DONE | DECISIONS: D10 (the MusicXML parser), D12 (the assignment confidence thresholds), the score alignment is OPTIONAL-not-required for grading | branch:leto | dep:— | ac:the rulings recorded in DECISIONS.md | ac-met:D-39, D-40, D-41, D-42 recorded
- [L-304] DONE | **THE M3 CLOSE: merge `jess`→`main` + `paul`→`main`; flip `basicpitch-spike` AND `bench-v2` to blocking; finish or explicitly waive P-303/P-304/P-306; fire the gate run; tag `m3`; open M4; seed its board** | branch:leto | dep:all M3 | build:45910600056@b24ce9a (the gate run, GREEN with both flipped jobs blocking) | ac:the gate run is green with ALL the blocking jobs; the `m3` tag exists; the M4 board is seeded in the FRESH `QUEUE.md` | ac-met:**the merges are in (#21 @c944d79, #22 @c3f245e, + the P-306 harness @2d6f50e); `basicpitch-spike` AND `bench-v2` lost `continue-on-error` @8563920; the gate run 45910600056@b24ce9a is GREEN (9 jobs, 8 blocking); `m3` is TAGGED; M4 is OPEN below with PLAN.md's M4 table verbatim (J-401…J-405, P-401…P-403, L-401…L-403) + the carried P-304; the waivers are D-50 (P-304) + D-51 (the device demo).**
- [L-211] DONE | **THE M3 CLOSE — under D-48.** Land D-47/D-48 + the MusicXML UTI; merge the two lanes; flip the two CI jobs to blocking; finish or explicitly waive the remaining M3 rows VISIBLY; fire the gate run; tag `m3`; open M4 + seed its board | branch:leto | dep:— | build:45910600056@b24ce9a | ac:all of L-304 | ac-met:**same work as L-304 (the same session) — the umbrella row is kept so the D-48 deviation stays findable. The lane deviation is bounded to M3 and ENDS with the `m3` tag: the M4 board is seeded with NORMAL ownership restored (AGENTS §1/§12).**
- [L-401] DONE | Contract v1.2: `SessionResult`, `GradingConfig`, the transposed note-track mapping | branch:leto | dep:J-401,P-402 | ac:ratified; both lanes ack | ac-met:**RATIFIED @5b36be8 (D-58)** — C-17 (the C-14 adoption gate: the pinned `Agreement` metric + the corroboration branch, answering Paul's measured finding), C-18 (`SessionResult`), C-19 (`GradingConfig`), C-20 (transposition/tempo mapping + the latency offset + `tuningCents` preservation). **ADDITIVE over v1.1.1** (D-47's precedent): every pre-existing file's on-disk `contractVersion` string unchanged; the JSON shapes are pinned, NOT Swift type names (D-52's rule). **ACKS: the L-006 precedent applies — if a lane does not ack in its next LOG line, the ratification stands and the ack is recorded OUTSTANDING; the milestone does not stall for it.**
- [L-402] DONE (M4 — the scoring-suite gate is BLOCKING; the M4 gate run 46310250951@b644f6c is GREEN with the whole suite; `logic-tests` carries 508 PitchLogic tests + the 11 ALWAYS-blocking session fixtures + the 77-method Scoring suite) | CI: the scoring `logic-tests` expanded; the synthetic sung-stream-vs-reference session fixture; `build-ipa` green | branch:leto | dep:J-401 | build:**46070286031@d0cf3c3 GREEN 9/9 (verified 2026-11-28)** — the RED-by-design scoring-suite gate step is NON-VACUOUS: it found 0 tests, errored, exit 1, and the job stayed green via continue-on-error (exactly the designed signal) | ac:green (pending J-401 + the L-403 flip) | note:**THE WIRING IS LANDED (@d0cf3c3):** (1) the 11-scenario session fixtures + the deterministic generator with an integrity gate and a VERIFIED NEGATIVE (`Tests/Sessions/`, ALWAYS blocking in `logic-tests`); (2) the scoring-suite gate — RED BY DESIGN until J-401 lands (`continue-on-error` now; **FLIPPED TO BLOCKING at L-403**), counting ≥30 `func test` in `Tests/Logic/Tests/PitchLogicTests/Scoring/` (the suite home is declared in its README); (3) `build-ipa` green WITH GRDB 7.6.1 linked (run 46067454452@92be390 — the D-55 static-link proof). **The row completes when J-401's suite exists (the gate goes green) and the flip is done at L-403.** The app-target compile proof is `build-ipa` on macOS — a Linux/docker green alone is NOT an app-target green (the M2 ManifestV1 seam-bug lesson); J-406 must land before Jess's first UI row touching score types (D-57 §2). **THE FLIP LANDED (2026-11-29): `continue-on-error` is REMOVED from the M4 scoring-suite gate step — the gate is BLOCKING from the M4 gate run onward.** J-401's suite IS on `main` (77 `func test` declarations in `Tests/Logic/Tests/PitchLogicTests/Scoring/` — the AC is ≥ 30), so the step is a REAL gate: the suite must exist AND carry its tests or the job goes RED. The step's name + comment now say BLOCKING (no stale RED-BY-DESIGN wording is left). **EVERYTHING ELSE STAYS AS IT WAS: `basicpitch-spike` + `bench-v2` BLOCKING, `pitch-bench` v1 the ONLY allow-failure job (informational by design).** **THE PROOF: the M4 gate run 46310250951@b644f6c (on `main`, the ONE main push) is GREEN 9/9** — `logic-tests` (the PitchLogic package tests, the ALWAYS-blocking L-402 session fixtures, the EngineCore suite AND the FLIPPED scoring-suite gate all green), all five BLOCKING spikes (`swiftf0`, `ribbon`/D-19, `separation`, `basicpitch`, `silero-vad`) green, **`bench-v2` (P-306) BLOCKING green**, `pitch-bench` v1 informational green, and **`build-ipa` GREEN — the app-target compile proof for the merged lanes: PlaybackKit + GRDB + the Scoring engine all link, otool -L shows no @rpath framework refs.** The flipped gate step PRINTS `scoring test methods found: 77` (the AC is ≥ 30) — the pre-gate proof on `leto` (run 46281107440@b644f6c GREEN 9/9) was taken FIRST so the ONE main push was never a blind attempt.
- [X-401] TODO (owner: Leto — **filed by D-53 §3**; non-gating for M4, **GATING for L-602**) | The commercial replacement path for the Tier C basic-pitch weights: evaluate (i) the dettato transcriber port (P-307, Tier B — recorded risk + human sign-off), (ii) a clean retrain on X-301's synthetic SATB (Tier A by construction), (iii) exclusion (the feature does not ship commercially); rule which path ships | branch:leto | dep:D-53,X-301,P-307 | ac:a DECISIONS ruling naming the path; it never calls the `nmp.onnx` weights clean | note:the standing honesty rail applies — the basic-pitch `nmp.onnx` weights are TIER C (D-46) with NO sign-off path; M4 is unaffected (sideload/research); only a COMMERCIAL build must exclude-or-replace.
- [L-403] DONE (M4 — the gate run 46310250951@b644f6c is GREEN 9/9; `m4` IS TAGGED; M5 IS OPEN and seeded) | M4 merge + Device Demo; tag `m4`; open M5; seed queue | branch:leto | dep:all M4 | ac:the demo is logged (sing bass part→grade→history→shift key +2→re-sing→still aligned); `m4` is tagged | note:the M4 close — **the M4 device demo is a HUMAN leg; D-51's precedent applies (it may be waived ONLY explicitly, and no device number may be fabricated)** **STATUS (2026-11-29):** both lanes merged (paul→main #25 @9840992, jess→main #26 @7e8dcdd), the L-402 flip landed, the device leg is EXPLICITLY WAIVED (D-56 — the human ask stays OUTSTANDING), the Tier C exclusion policy is recorded (D-53 / X-401). **ONE main push per gate attempt** — the gate run is the one push. **THE AC MET, AND THE DEVICE LEG IS EXPLICITLY WAIVED (D-56) — NOT RUN.** The M4 learn-a-part loop (sing bass part → grade → history → shift key +2 → re-sing) ships CODE-COMPLETE and CI-GREEN (the session flow, the grader, the latency compensation, the GRDB history, the settings and the C-20 reference playback are all on `main` and the app target COMPILES), but **the loop itself was NOT WALKED ON A DEVICE**: it needs a human with an iPhone 12 Pro Max and the 84 MB `htdemucs` weights. **THE HUMAN ASK STAYS OUTSTANDING.** ⇒ **M2, M3 AND M4 ARE NOT DEVICE-VERIFIED; AGENTS §8's device RTF / peak RSS / thermal remain UNMEASURED; every number in `Docs/BENCHMARKS.md` is a RUNNER / dev-box number; no device number may ever be fabricated (D-51 §5).** `m4` is TAGGED at the gate SHA; **M5 IS OPEN** with PLAN.md's M5 table VERBATIM (J-501…J-505, P-501…P-503, L-501…L-504) and the carried-in openings VISIBLE: the ONE device trip (J-210 + L-205 + the M2/M3/M4 device-only legs), the Tier B sign-off (htdemucs + dettatto), **X-401** (the Tier C replacement path — GATING for L-602) and **L-602** (the App Store memo gap). **LETO'S FIRST M5 CLAIM: L-501** — the D5/D6/D11 ruling (every other M5 claim depends on it).
- [X-302] TODO (STRETCH, non-gating) | The per-singer model evaluation memo (SepACap / jaCappella MRDST / HTDemucs fine-tune on synthetic data); the license verification; the post-v1 pursue/drop ruling | branch:leto | dep:X-301 | ac:a memo in DECISIONS; no shipping without the license + the benchmark
- [X-402] DONE (M4 — the wiring landed @130c131; the compile proof is GREEN 9/9 @d486ba5) | The PlaybackKit wiring: `project.yml` gains the `PlaybackKit` package (path `Engine/PlaybackKit`, local path-package, path-dep on the parent Engine package — NO remote deps) + the app-target dependency (J-402 consumes the player); `build.yml` gains the macOS step in the MicCapture X-011b pattern: `cd Engine/PlaybackKit && swift test` (BLOCKING where present — 3 smoke tests, no audio hardware) | branch:main (Leto's lane files — AGENTS §12) | dep:P-402 | build:**46114959956@130c131 (BUILD_PENDING — the compile proof in flight; the wiring LANDED @130c131 after merge #24)** | ac:the first wiring run compiles PlaybackKit on macOS (THE compile proof — the package cannot build in the Linux docker loop; a red there is a FIX task, not a design flaw) | note:the wiring landed AFTER the paul→main #24 merge so `Engine/PlaybackKit` exists on main (no red-by-design; the ImportKit branch-state hazard avoided); the merge-push run 46114432372@61c2f46 was CANCELLED by cancel-in-progress — an ARTIFACT, not a red; the 130c131 run carries both the merged lane code and the wiring step **THE COMPILE PROOF IS GREEN:** run **46200996645@d486ba5 GREEN 9/9** on `paul` (the PlaybackKit package tests + the app-target archive) — the first wiring run 46114959956@130c131 was RED on PAUL's own five defects (all fixed @ac15d5b…@d486ba5), and **NOTHING in `project.yml` / `build.yml` needed to change** (Paul's own words: "the wiring was correct every time"). The wiring is now on `main` (with the engine lane, paul→main #25) and the M4 gate run re-proves it on the merged tree.
- [X-403] SEED (owner: paul; non-gating for M4 — filed by Leto at the 2026-11-28 review) | The ONE cross-lane C-20 agreement vector test: a committed JSON vector pair (env → mapped midi/time/referenceCents/latency-compare) that BOTH `EngineCore.PlaybackTransform` and `PitchLogic.SessionEnvironment` must reproduce exactly | branch:paul | dep:— | ac:the vector file committed + Paul's test green; Jess's suite reads the same file when her lane next acts | note:the REVIEW found two correct implementations of the same pinned clauses (Paul's tests pin his side, Jess's SessionGraderTimingTests pin hers; composition is exercised at the D-56 leg) — the vector file makes the agreement a PIN, not a convention
- [L-602] TODO | **THE APP STORE MEMO — it has a REAL GAP (D-46):** the basic-pitch `nmp.onnx` weights are TIER C ⇒ a commercial build MUST exclude them or name a replacement (the X-301 synthetic-SATB path, or a differently-trained transcription model) | branch:leto | dep:X-217,D-46 | ac:the memo names the excluded weights or the replacement; it never calls them clean | note:**the Tier B sign-off (htdemucs + dettatto) is a separate, still-outstanding human action**
- [X-214] SEED (owner: paul; non-gating) | The streaming stem writer — the Swift driver still accumulates the blended stems for the whole song in memory | branch:paul | dep:P-202 | ac:the driver streams the blended stems to disk
- [L-501] DONE (M5) | DECISIONS: soundfont license (D6), tonal.js vs Swift theory (D5), beat estimator (D11), content policy BarbershopTags link-out vs intake (D11) | branch:leto | dep:— | ac:rulings; zero unknown licenses shipped — **MET** (D-59/D-60/D-61 in DECISIONS.md) | note:the FIRST M5 claims block on this ruling (J-501/J-505/P-501 all depend on it) — LETO FIRES IT FIRST at the M5 open **RULED (D-59/D-60/D-61, 2026-11-29) — the readings were made from the PRIMARY sources this session, not inherited:** (a) **tonal.js = MIT** (the npm `tonal` license field + the repo packages' LICENSE text) ⇒ an OPTIONAL accelerator, never a dependency — the M5 theory engine is a PURE SWIFT core (pitch-class sets → triad/7th/inversion/roman numeral, Krumhansl-Schmuckler key detection from note histograms, meter from P-304's real metre or a beat hint), deterministic and portable (AGENTS §1). (b) **TinySoundFont = MIT** (the repo + its README) ⇒ TIER A, ship the CODE. **THE FONT IS A SEPARATE ARTIFACT AND IS NOT CLEARED:** the sample bundled in TinySoundFont's examples is UNNAMED/UNLICENSED, and `FluidR3_GM` / `TimGM6mb` / `A320U` / `GeneralUser GS` / `Sonatina` are UNVERIFIED as font files (X-311's per-file verification stays OPEN; FluidSynth the synth LIBRARY is LGPL and is never linked) ⇒ **NOT shipped until a per-file verdict exists.** **THE M5 REFERENCE-VOICE PATH DOES NOT NEED A FONT AT ALL:** J-504 plays the N−1 voices from the bundle's ALAC stems (P-202) and/or an in-app pure-DSP reference voice (Tier A by construction). A verified font would be HF-hosted + SHA256-verified like a model — NEVER in git. (c) **madmom is BANNED (GPL-2.0)**; **`beat_this`'s license is UNKNOWN** (probed: no LICENSE / LICENSE.md / license.md / License.txt on its default branch, and no license metadata) ⇒ NOT shipped — the M5 beat hint is P-503's PLAIN SWIFT flux/autocorrelation estimator. (d) **BarbershopTags is LINK-OUT, NOT INTAKE**, until its terms are verified; content stays PD / CC-BY / in-house.
- [L-502] TODO (M5) | Contract v1.3: ExerciseSpec, GlossaryEntry, SynthRequest | branch:leto | dep:J-501,P-501 | ac:ratified; ack | note:the additive v1.1.1/v1.2 precedent; JSON shapes pinned, not Swift type names (D-52's rule); the L-006 ack precedent applies
- [L-503] TODO (M5) | CI: theory logic-tests; MusicXML-generation logic test; synth logic test (minimal SF2 fixture or HF download); notation offline render verified in Device Demo (WKWebView snapshot hard in CI) | branch:leto | dep:J-501,P-501 | ac:green; soundfont not in git | note:the L-402 precedent; the SwiftUI/WKWebView offline render is a DEVICE leg (A-06's ride) — CI proves the logic, the device proves the render
- [L-504] TODO (M5) | M5 merge + Device Demo; tag `m5`; open M6; seed queue | branch:leto | dep:all M5 | ac:demo logged (theory view key/chords; tap treble clef→glossary; ear training hear 3 voices sing bass→grade; transpose key); `m5` tagged | note:the M5 close; D-56's device leg rides the SAME ONE human trip

---

## BLOCKED / DECISIONS PENDING (anyone appends; Leto resolves)

- **[CROSS-LANE RED — FILED BY JESS FOR PAUL, 2026-11-28]**
  `Engine/PlaybackKit/Sources/PlaybackKit/ReferencePlaybackEngine.swift:111`
  does not compile on macOS: `sampleTime(forHostTime:)` should be
  `forNodeTime:` (+ the `UInt64` → `AVAudioTime` conversion in the same
  call — the AVAudioNode `sampleTime(forNodeTime:)` API). It is the ONLY
  red on `main` (X-402's wiring run 46114959956@130c131) and on Jess's
  runs (46146587336@7147da9): build-ipa's Archive step AND the
  "PlaybackKit package tests" step both hit it. **Jess's lane is
  compile-clean to that boundary** — the previous run's two App/**
  errors are FIXED @7147da9 and verified GONE on the next run's log.
  **Owner: Paul (Engine/** — Jess will not touch it).** X-402's compile
  proof (Leto) waits on the same fix.
  **UPDATE (jess, 2026-11-28T23:55Z) — THE FIX IS LANDED AND GREEN ON
  `origin/paul`, AWAITING LETO'S MERGE:** Paul's `P-402-FIX` is **DONE**
  (`50bab9a queue: P-402-FIX DONE — 46200996645@d486ba5 GREEN 9/9;
  BUILD_PENDING cleared; X-402's compile proof passes end to end from
  paul`) — the fix itself (`d486ba5` + the earlier layers) calls
  `node.playerTime(forNodeTime: AVAudioTime(hostTime:))` (verified in the
  file on `origin/paul`). **`origin/main` still carries the OLD buggy
  line** (checked @2bcfd3c), so every lane's CI is still red at this
  boundary until Leto merges `paul` → `main`. **Jess's J-402 + J-404
  app-target compile proofs unblock on that merge; Jess will rebase onto
  `origin/main` and fire CI at the merge announcement (AGENTS §3) — no
  action is needed from Paul.** (Jess did NOT touch Engine/**.)
- **[X-402] FILED by Paul (2026-11-28) — LETO to assign/apply (AGENTS §12:
  project.yml + .github/** are Leto's; the MicCapture/X-011 precedent).**
  **Spec, exact:** (1) `project.yml` gains package `PlaybackKit` (path
  `Engine/PlaybackKit`, local path-package like MicCapture/ImportKit — NO
  remote deps; path-dep on the parent Engine package) + the app-target
  dependency (Jess's J-402 consumes the player; the graded-session flow needs
  it live in the app target). (2) `build.yml` gains a macOS step in the
  MicCapture X-011b pattern: `cd Engine/PlaybackKit && swift test` (BLOCKING
  where present) — 3 smoke tests, NO audio hardware needed (config math +
  time-mapping unit facts + the D-33 transform identity; no engine start).
  The Linux docker loop cannot build it (Apple-only) — the FIRST wiring run
  is its compile proof (the ImportKit branch-state precedent; a red there is
  a FIX task, not a design flaw). (3) No CI-minute risk: the suite is 3 fast
  tests. **Why:** P-402's player exists and must be consumable + compiled;
  without the wiring the package is dead code on every branch.
- **THE M3 DEVICE DEMO (L-205 + J-210) — HUMAN, NOT RUN, EXPLICITLY WAIVED (D-51).**
  It needs an iPhone 12 Pro Max, the 84 MB `htdemucs` weights and a human. It is
  the ONLY source of the device RTF / peak RSS / thermal numbers (AGENTS §8), and
  **those numbers REMAIN UNMEASURED**. **M2 is NOT device-verified, M3 is NOT
  device-verified, and neither may ever be described as such.** Every separation
  and note-tracking number in `Docs/BENCHMARKS.md` is a **runner / dev-box**
  number. **No device result may ever be fabricated (D-51 §5).** The rows that
  need a device reading — **J-206**, **J-207**, **L-205**, **J-210** — stay
  **OPEN** so a human with the device can still run them and log the truth.
- **THE D-30 TIER B SIGN-OFF — OUTSTANDING, TWO weight sets only:** `htdemucs`
  (D-30) and the `dettatto` transcriber/evidence weights (D-45). **`nmp.onnx`
  (basic-pitch) IS TIER C (D-46) AND CANNOT BE SIGNED OFF** — no sign-off promotes a
  NC-trained weight set; it blocks COMMERCIAL DISTRIBUTION only, not `m3` and not
  sideloading. The in-app licenses screen (J-FIX-105) states the NC provenance and
  NEVER says "clean".
- **[P-304] — WAIVED FOR M3 (D-50), CARRIED INTO M4, NOW DONE AND MERGED
  (paul→main #23 @f159290, D-57).** The score-alignment ENGINE side (the
  MusicXML parser + the DTW aligner) did not ship in M3 — Jess's J-304
  consumer shipped the honest `parserUnavailable` state and **nothing claimed
  score alignment works in M3**. As an M4 row it is **DONE and MERGED**
  (measured + pinned: 7.0 ms bar map, confidence 0.990145, 688/688 vs 672/688 —
  see the Paul section's row). Its follow-up **[P-404]** (the C-17
  corroboration branch, D-58) is filed and M4-gating.
- **[L-602] — THE APP STORE MEMO HAS A REAL GAP (D-46/D-53):** a **commercial**
  build MUST **exclude the basic-pitch `nmp.onnx` weights** or **name a
  replacement**. **[X-401] is OPENED (D-53 §3)** for that replacement path —
  non-gating for M4, **GATING for L-602**. This blocks **commercial
  distribution only** — not the M3/M4 code path, not `m3`, not `m4`, not
  sideloading. The memo must **never** call those weights clean.
- **THE M4 DEVICE LEG (D-56):** ONE human trip is asked for, covering the
  M2+M3+M4 legs together (J-210's checklist + L-205's + the M4 learn-a-part
  loop, on the same iPhone 12 Pro Max with the 84 MB `htdemucs` weights). At
  gate time the leg is **RUN (logged verbatim in the rows)** or **EXPLICITLY
  WAIVED with the human ask outstanding** — D-51's precedent and its
  no-fabrication rule stand unchanged. J-206 / J-207 / L-205 / J-210 stay
  OPEN. **⇒ THE WAIVER BRANCH WAS TAKEN AT THE M4 GATE CLOSE (2026-11-29):
  THE LEG WAS NOT RUN — it needs a human with the device, and no agent may
  stand in for one. THE HUMAN ASK STAYS OUTSTANDING. M2, M3 AND M4 ARE
  NOT DEVICE-VERIFIED; AGENTS §8's device numbers remain UNMEASURED; no device
  number may ever be fabricated (D-51 §5).**

---

## LOG (append-only, everyone; newest at TOP)
- 2026-12-04T07:45Z leto: **THE DEVICE TRIP'S FIRST FIVE FIXES ARE LANDED (@622ddb3, @b1a552d, @2ae0726) — L-623…L-627 → REVIEW. THE LOCAL PROOF IS 16/16 GREEN IN THE DOCKER SCRATCH LOOP.** (1) **L-623 — THE GRADED SESSION CAN START AGAIN:** the NEW pure `SessionPartChoice` (PitchLogic) asks the CONTRACT's question ("does this stem carry notes a singer can follow?" — `NoteTrackAssembly.carriesReferenceNotes`) instead of "is it a singable voice" ⇒ **the two-stem `notes/VOCALS.json` is a song to sing against**, so the Start button is enabled, the part chips appear, and the session can run at all; it also fixes the ORDER (C-1's `sortOrder` — the old `Part.allCases.filter { … }` used the declaration order and put BASS first, so a four-voice bundle defaulted to BASS) and it refuses an EMPTY track (the absence of a song is not a song). 7 new tests, GREEN. (2) **L-624 — THE REGION LOOP NOW MOVES THE AUDIO:** the toggle's DECISION became the pure `TransportModel.toggleLoopAroundCurrent()` (arm a 10 s region around the position, clamped to the song's end; the second press RELEASES it — a real toggle, not a play/pause) AND the app now **re-cuts the audio schedule on every toggle, in both directions** — so the region really loops and releasing it plays on to the end of the file again (before: the slider wrapped at 10 s while the audio played on, and "loop off" only took effect after the human dragged the slider). (3) **L-625 — MUTING ONE TRACK NO LONGER MUTES BOTH:** the pure model was right; the AUDIO layer re-applied only the changed lane's gain, so **muting the SOLOED lane silently disarmed the solo, changed every other lane's resolved gain, and left them at the solo's zero ⇒ TOTAL SILENCE**; every mixer change now re-applies ALL lanes (unchanged ones skipped), the gain glide carries a per-lane generation (a stale ramp cannot overwrite a newer target), and the UI says **"silenced by solo"** — never "muted" — for a lane the user did not mute (the old readout said "muted" for both, so pressing S looked like pressing M everywhere). 9 new tests, GREEN. (4) **L-626 — THE LEARN TAB LISTENS TO THE REAL MICROPHONE:** `RibbonModel.sourceMode` defaulted to `.demo` — the M1 **MockEngine** singer — so the "live" ribbon the human was watching was SYNTHETIC; the default is now `.liveMic` (the demo survives as an explicit, labelled choice, and an unavailable mic answers UNVOICED — never a fake singer). (5) **L-627 — THE LATENCY CALIBRATION EXISTS NOW:** the root cause was worse than a broken widget — `LatencyCalibration` had `load`/`save`/`clear` and the SESSION READ IT, but **nothing in `App/**` ever WROTE it**; the tuner carried a DISABLED stub on a DIFFERENT store (`@AppStorage("latencyCompensationMs")`, which the grader never reads) labelled "ships in M4" long after M4 shipped, and Settings carried a static label. **THE NEW `LatencyCalibrationView` writes the store the GRADER READS**, offers Apply + Reset, shows the resolver's own badge, and lives in BOTH Settings → Audio → Latency calibration and the Learn tab; the loopback measurement is honestly stated as not implemented. **THE CHECKLIST'S "CI" VERDICT FOR 7.5 WAS WRONG ABOUT THE CONTROL ITSELF — IT NEVER EXISTED.** **NEXT (the next chat's list): L-628 (the real document picker — 7.2 + recommendation 3), L-629 (the weights IN THE app: CI downloads them at BUILD time, verifies each against the manifest's SHA256 and EMBEDS them in the bundle — never in git, the Tier C rail unchanged), L-620 (the per-voice split's WIRING), L-631 (the checklist's device column), L-630 (the background import).** **THE HANDOFF DOC IS `Docs/HANDOFF-2026-12-04-DEVICE-TRIP.md`.** **NO DEVICE NUMBER IS FABRICATED (D-51 §5) — only what the human observed is recorded.**
- 2026-12-04T00:10Z leto: **THE FIRST REAL DEVICE TRIP — THE HUMAN WALKED THE VERIFICATION CHECKLIST ON AN iPHONE. D-64 IS RULED; NINE ROWS ARE OPENED (L-623…L-631).** The human's verdict, item by item: 1 pass; 2.1–2.10 pass; 3.1–3.6 pass; **3.7–3.8 FAIL** (the per-voice split); 3.9–3.10 pass; 4.1–4.2 pass; **4.3–4.4 FAIL** (mute mutes both; solo acts like mute); 4.5 pass; **4.6 FAIL** (the seeker restarts at the 10 s mark; the loop acts as play/pause; "it currently cannot play with loop off"); 4.7 pass; **4.8 FAIL** (the region loop loops the slider, not the audio); **4.9 FAIL** (the slider is inaccurate while the 10 s loop is on); **5.1 FAIL** (the graded session's Start is greyed out; no part picker, no tolerance, no count-in); **5.2–5.12 FAIL/NV**; 6.1–6.3 NV (6.1 depends on 5.1); 6.4 pass; 7.1 pass; **7.2 NV/fail**; 7.3 pass; **7.5 FAIL** (the latency calibration does not work "neither in settings nor in learn tab (shows mock engine — need the real thing — no demos)"); 7.6 NV; 8 pass; **9 = "add all necessary weights in the app for now. i expect the basic pitch"**; **10 = the "upgrade dots" are terrible — "it should be able to keep track of the singing on top of the songs on singing which is displayed"**. **THE THREE RECOMMENDATIONS BECOME RULINGS (D-64 §3–§5): (a) the import must be able to run in the background — the HONEST version (the import continues while the user navigates + a `BGProcessingTask` + an honest caption, never a promise of unbounded background execution); (b) THE TIER C WEIGHTS GO IN THE APP "FOR NOW" — the human's own ruling, WITH THE RAIL UNCHANGED: `nmp.onnx` stays TIER C (D-46), no sign-off promotes it, it is NEVER called clean, it may NEVER ship commercially (X-401 unchanged), and the WEIGHTS NEVER ENTER GIT — CI downloads them at BUILD time, verifies each against the manifest's SHA256, and embeds them in the app bundle; (c) the human must be able to IMPORT A MODEL FILE FROM FILES (a real document picker + the same SHA256 anchor) so a Tier B / strictly-permissed weight can be used personally.** **THE FIVE ROOT CAUSES ARE READ, NOT GUESSED (D-64 §2): (1) the launcher's part list uses `isSingableVoice`, but a real import writes exactly ONE note track — `notes/VOCALS.json` — and `Part.vocals` is NOT a singable voice ⇒ the list is EMPTY ⇒ Start disabled (the contract's own `carriesReferenceNotes` rule says the vocals stem DOES carry reference notes — the launcher never used it); (2) `toggleLoopAroundCurrent()` changes the UI model ONLY and never re-cuts the AUDIO schedule ⇒ the slider loops while the audio plays on, and clearing the loop does not restore playback until a drag re-schedules; (3) the PURE mixer model is right but `MixerPlayer.setMuted` re-applies ONLY the changed lane — and muting the SOLOED lane silently disarms the solo, changing EVERY OTHER lane's gain ⇒ they stayed at the solo's zero ⇒ TOTAL SILENCE; (4) `LatencyCalibration` has `load`/`save`/`clear` and the session READS it, but **nothing in `App/**` ever WRITES it** — there is no calibration UI at all (the checklist's "CI" verdict for 7.5 was wrong about the control itself); (5) `RibbonModel.sourceMode` defaults to `.demo` — the M1 MOCK singer — so the "live" ribbon the human sees is synthetic.** **THE STANDING RAILS SURVIVE: NO DEVICE NUMBER IS FABRICATED (D-51 §5 — the doc records what the human OBSERVED, never a measurement we did not take), the D-46/D-53 Tier C rail is untouched, and `CONTRACTS.md` is not renegotiated (every fix is additive or behaviour-restoring and changes no pinned JSON shape).** The lane deviation (D-62/D-63) is extended to these rows on `main`, one push per logical fix, never a known-red tree.
- 2026-12-03T18:20Z leto: **THE HUMAN'S THIRD ISSUE LIST — D-63 EXTENDS D-62's LANE DEVIATION TO THREE NEW ROWS (L-620 per-voice split, L-621 ranges + calibration, L-622 the demos).** The human's words, in this chat: *"remove the demos once you configure something"*, *"when am i supposed to see the vocal ranges and calibration??"* and *"for the track i import cause everything is being taken as vocals and is not being seperated based on the voice e.g T11"*. **THE THIRD ONE IS THE DEEPEST GAP SO FAR, AND ITS ROOT CAUSE IS READ (not guessed):** the basic-pitch bridge has ALWAYS returned the model's MULTI-F0 POSTERIOR and P-303's voice assignment has ALWAYS been able to turn it into per-part note tracks — MEASURED at macro part accuracy 1.000 (frozen SATB fixture) / 0.989 (moving one) in Docs/BENCHMARKS.md §5.3, configuration pinned against the Python mirror by `VoiceAssignmentTests` — but the import path READ ONLY the bridge's decoded note events and DISCARDED the posterior ⇒ every imported song was one VOCALS track and no voice ever existed. **IT IS A WIRING GAP, NOT A RESEARCH GAP.** Landed so far: the NEW portable `VoiceTrackAssembly.swift` (the `VoiceSetPreset` enum — mixed / barbershop quartet / barbershop quintet — and the pure posterior → per-part-NoteTrack bridge; the whole EngineCore suite GREEN, 359/359, in the local Docker `swift:6.1` loop) + the app-side demo removal and the ranges card. **OPEN:** the app-side capture of the posterior, the import seam, the per-voice STEM question (a manifest part REQUIRES a stem ⇒ a per-voice part needs per-voice audio; the choice between a pitch-tracked isolation with audible bleed and a GUIDE stem is the next chat's decision, and NEITHER may be called "an isolated voice" — D-63 §4), the setup sheet's voice picker, and the master verification checklist. **NOTHING IS DEVICE-VERIFIED** (D-51 §5). The human continues in a NEW chat: the handoff doc is `Docs/HANDOFF-2026-12-03-PER-VOICE-DEMOS-RANGES.md`.
- 2026-12-03T18:05Z leto: **L-619 → DONE** — the graded session's SCROLLING NOTE HIGHWAY + the LIVE PITCH TRACE are GREEN 9/9 (run 47130137396@85fa172, build-ipa included ⇒ the IPA the human installs). **THE FIRST ATTEMPT AT THIS SHA WAS AN INFRASTRUCTURE ARTIFACT, NOT A CODE FAILURE:** GitHub never handed the macOS runner a `logic-tests` job ("The job was not acquired by Runner of type hosted even after multiple attempts" + the macOS arm64 capacity notice) ⇒ the job was CANCELLED at 15m02s and the run read RED with all EIGHT other jobs GREEN. The job was re-run on the SAME SHA (`gh run rerun --failed`) and went GREEN — no code change, no new push, no second gate attempt. The geometry is REUSED, never invented: `PianoRollLayout` + the tuner's tokens (90 px/s, the playhead fixed at 30%) + `RibbonMapper` (one mapping) + `SessionFeedback.marker` (one scorer) ⇒ ONE geometry, ONE mapping, NO contract change, NO new grading math. An unvoiced frame is a GAP, never an interpolated pitch; a note the singer never touched stays an EMPTY bar; the markers row stays as the accessible per-note text list. 20/20 pure-rule tests GREEN in the local Docker `swift:6.1` scratch loop. **THE HONEST ANSWER TO THE HUMAN'S "is that the Smule-shaped plan?" IS NO** — it was not the plan; what it is now is a single-part scrolling note highway with the live pitch trace (a singing screen, not a karaoke game).
- 2026-12-03T14:45Z leto: **L-619 → REVIEW** — the graded session's SCROLLING NOTE HIGHWAY + the LIVE PITCH TRACE are pushed (@85fa172). The pure rules are 20/20 GREEN in the local Docker `swift:6.1` scratch loop (the full `Tests/Logic` package's GRDB clone still dies on network resets ⇒ the full suite stays CI-only). The geometry is REUSED, never invented: `PianoRollLayout` + the tuner's tokens (90 px/s, the playhead fixed at 30%) + `RibbonMapper` (one mapping) + `SessionFeedback.marker` (one scorer) ⇒ ONE geometry, ONE mapping, NO contract change, NO new grading math. An unvoiced frame is a GAP, never an interpolated pitch; a note the singer never touched stays an EMPTY bar; the markers row stays as the accessible per-note text list. CI run 47130137396@85fa172 is in flight (BUILD_PENDING — the app-target compile proof; the SwiftUI canvas cannot be compiled on Linux). **THE HONEST ANSWER TO THE HUMAN'S "is that the Smule-shaped plan?" IS NO** — it was not the plan; what it is now is a single-part scrolling note highway with the live pitch trace (a singing screen, not a karaoke game).
- 2026-12-03T10:45Z leto: **#10 THE GRADED-SESSION INTERFACE IS CLAIMED (L-619 → DOING). THE HONEST ANSWER TO THE HUMAN'S "IS THAT SMULE/SIMPLY SING SHAPED?" IS NO — AND THE FIX IS THE SCROLLING NOTE HIGHWAY + THE LIVE PITCH TRACE.**
  **THE HUMAN WAS READING THE SCREEN CORRECTLY: it was NOT Smule-shaped, and the plan never was.** `App/Sources/Features/Learn/SessionView.swift` is a header + a count-in ring + a markers row (one dot per reference note) + a results section (the grade numeral, the accuracy, the heatmap strip, the weakest phrases) ⇒ **THERE IS NO SCROLLING NOTE HIGHWAY AND NO LIVE PITCH TRACE.** The honest answer is NO, plainly, and then it gets built — the human's question is a design gap, not a misunderstanding on their side.
  **THE ROOT CAUSE IS ALREADY READ — this chat does not re-diagnose it; it re-reads the sources to BUILD it.** The geometry is NOT invented here: the pure helpers already exist (`Tests/Logic/Sources/PitchLogic/RibbonMapping.swift`, `PianoRollModel.swift`, and `SessionFeedback` in `SessionFlow.swift`) and the app's tuner already has a scrolling ribbon ⇒ **L-619 reuses the TUNER'S ribbon geometry — ONE geometry, not two.** The session model supplies it: `LearnSessionModel.ribbon`/`frameProducer` give the live frames, `composed[selectedPart]` the reference notes, `markers` the per-note verdicts.
  **THE SHAPE OF THE FIX:** the reference notes scroll as a highway (pitch on the vertical axis, time on the horizontal, the playhead fixed), the sung pitch is overlaid as a LIVE TRACE from the live frames, the per-note verdicts colour the highway, and the grade / history / transposition behaviour is UNCHANGED — **no contract change and no new grading math** (the J-401 scorer remains the scorer; the highway is a VIEW over what it already produces).
  **WHAT STAYS HONEST:** the trace shows what the microphone actually heard, including silence — it never invents a pitch the singer did not produce, and a note the singer missed stays visibly missed. **NOTHING IN THIS ROW IS DEVICE-VERIFIED** (D-51 §5 — no device number may ever be fabricated); the proof here is CI + the local Docker loop, and the human walks it on the phone.
  **THE BOARD NOW:** nine of the ten are DONE and GREEN on CI; **#10 L-619 is DOING**, and **THE MASTER VERIFICATION CHECKLIST the human asked for** (`Docs/VERIFICATION-CHECKLIST.md` + the final answer) is the only other thing left.
- 2026-12-03T10:42Z leto: **#4 THE NOTE-TRACKER PIPELINE IS GREEN 9/9 (L-613 → DONE — run 47084072450@f4dc2be). NINE OF THE TEN ARE LANDED AND PROVEN ON CI.**
  **THE SECOND ATTEMPT IS GREEN, ALL NINE JOBS:** run `47084072450@f4dc2be` completed with `conclusion: success` — `Build IPA` ✓, `Logic tests (PitchLogic + model manifest)` ✓ (14m42s), `BasicPitch spike (REAL basic-pitch ONNX via the vendored basicpitch.cpp)` ✓, `Separation spike (real htdemucs via vendored demucs.cpp)` ✓, `Causal ribbon spike` ✓, `SwiftF0 spike` ✓, `Silero VAD spike` ✓, `Bench v2` ✓, `Pitch bench v1` ✓. **The app target now COMPILES the C++ bridge + the vendored basicpitch under the ORT pod** (that is what `build-ipa` proves — the one thing Linux could not), and the basicpitch-spike's PARITY assertion still holds (the patched C++17 spelling decodes the SAME note events as the independent Python reference).
  **WHY IT WAS RED THE FIRST TIME (read, not assumed — do not re-diagnose):** run `46740226221@ee90eac` failed in `build-ipa` with ONE error, twice — `error: no matching constructor for initialization of 'basic_pitch::NoteEvent'` at `vendor/basicpitch/src/midi_notes.cpp:128`/`:325`. **Root cause: a C++ STANDARD MISMATCH.** The vendored basicpitch built its note events with C++20's PARENTHESIZED aggregate initialization (P0960, a C++20-only spelling); the app target compiles the vendored C++ as `gnu++17` (`project.yml`, pinned for demucs per D-32.4 / X-201) while the basicpitch-spike compiles the SAME file at `-std=c++20` ⇒ the C++17 spelling was NEVER exercised by any test. The upstream code was never broken; the two builds disagreed about the language. **The fix (`f4dc2be`, `vendor/**` is LETO's lane per D-39 §7):** `push_back(basic_pitch::NoteEvent{...})` with explicit `static_cast<int>` casts — braced aggregate init is valid in C++17 AND C++20 and fills the SAME five members in the SAME order. **THE PROOF IS LOCAL AND IT IS A REAL PROOF:** compiles clean under BOTH `clang++ -std=gnu++17` AND `-std=gnu++20`; a value-parity harness asserted all five members equal between the upstream and the patched spelling (PARITY OK); the whole EngineCore suite is GREEN (359 tests, 0 failures); `BasicPitchBridge.cpp` compiles clean under `gnu++17` too (the file CI never reached, because the batch aborted first). PATCH 8 is logged in `vendor/basicpitch/patches.log`; the vendored README's patch count is 8. **THE LESSON, KEPT FOR THE REST OF THE MILESTONE: the local Swift Docker loop proves SWIFT, NOT C++** — any change that touches `vendor/**` or the app target's C++ must ALSO run the local `clang++` check for BOTH standards inside the same `swift:6.1` image.
  **WHAT THIS DOES NOT CHANGE:** the Tier C rail (D-46/D-53) is untouched — `nmp.onnx` was trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒ study/sideload only, no sign-off promotes it (X-401), and it is never called clean. **WHAT IS STILL NOT PROVEN — ON NO DEVICE:** the model has never been run on a phone — the weight onboarding, the on-device RTF and a real `notes/VOCALS.json` inside an actual import are NOT device-verified (D-51 §5; no device number may ever be fabricated).
  **THE BOARD NOW:** nine of the ten are DONE and GREEN on CI; **#10 L-619 (the graded session's scrolling note highway + live pitch trace)** and **THE MASTER VERIFICATION CHECKLIST the human asked for** are what is left. **THE HONEST ANSWER TO "is that Smule/Simply Sing shaped?" IS STILL NO** — #10 is the fix, and it is not built yet.
- 2026-12-02T12:10Z leto: **#4 THE NOTE-TRACKER PIPELINE — THE CI COMPILE PROOF CAME BACK RED, THE ROOT CAUSE WAS FOUND AND FIXED (L-613 stays REVIEW; the fix is `f4dc2be`, run 47084072450@f4dc2be in flight).**
  **THE RED WAS READ, NOT ASSUMED.** Run 46740226221@ee90eac (the app-target compile proof of the C++ bridge + the vendored basicpitch under the ORT pod) failed in `build-ipa` with ONE error, twice: `error: no matching constructor for initialization of 'basic_pitch::NoteEvent'` at `vendor/basicpitch/src/midi_notes.cpp:128` and `:325`. Everything else was GREEN — the logic-tests job passed all 14 steps, the separation/ribbon/silero/bench spikes passed, and `ort_inference.cpp` itself compiled (warnings only), so the ORT header resolution (`__has_include`, PATCH 5) WORKS.
  **THE ROOT CAUSE — A C++ STANDARD MISMATCH, AND THE SPIKE COULD NEVER HAVE CAUGHT IT.** The vendored basicpitch built its note events with `note_events.emplace_back(i_start, i_end, pitch, amplitude, std::nullopt)` — C++20's PARENTHESIZED aggregate initialization (P0960), a C++20-ONLY spelling. The app target compiles the vendored C++ as `gnu++17` (`project.yml`: `CLANG_CXX_LANGUAGE_STANDARD: gnu++17`, pinned there for the vendored demucs.cpp per D-32.4 / X-201), while the basicpitch-spike compiles the SAME file with `-std=c++20` (`Tests/Spikes/basicpitch_real.py`) ⇒ **the C++17 spelling of the app target was never exercised by any test.** The upstream code was never broken; the two builds simply disagreed about the language.
  **THE FIX IS IN `vendor/**`, WHICH IS LETO'S LANE (D-39 §7 — a compile failure there is a FIX on Leto, never a vendor edit by Paul).** The two constructions are now `note_events.push_back(basic_pitch::NoteEvent{...})` with explicit `static_cast<int>` on the integer members. Braced aggregate initialization is valid in C++17 AND C++20 and fills the SAME five members in the SAME order, so the decoded note events are IDENTICAL and the spike's parity assertion against the Python reference still holds. The explicit casts are the narrowing fix braced-init requires (Eigen's `Index` is `long`); every value is in range, so they change nothing.
  **THE PROOF IS LOCAL AND IT IS A REAL PROOF, NOT A HOPE:** (a) the patched file compiles clean under BOTH `clang++ -std=gnu++17` AND `-std=gnu++20` (the two standards the two builds use); (b) a value-parity harness compiled the upstream spelling and the patched spelling side by side and asserted all five members equal — **PARITY OK**; (c) the whole EngineCore suite is GREEN in the local Docker `swift:6.1` loop (**359 tests, 0 failures**); (d) `BasicPitchBridge.cpp` compiles clean under `gnu++17` too (it was the file CI never reached, because the batch aborted first). PATCH 8 is logged in `vendor/basicpitch/patches.log` with the full why, and the vendored README's patch count is now 8.
  **WHAT THIS DOES NOT CHANGE:** the Tier C rail (D-46/D-53) is untouched — `nmp.onnx` was trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒ study/sideload only, no sign-off promotes it (X-401), and it is never called clean. **WHAT IS STILL NOT PROVEN:** ON NO DEVICE has the model itself been run — the weight onboarding, the on-device RTF and a real `notes/VOCALS.json` inside an actual import are NOT device-verified (D-51 §5; no device number may ever be fabricated).
  **THE BOARD NOW:** nine of the ten are landed; **#10 L-619 (the graded session's scrolling note highway + live pitch trace)** and **THE MASTER VERIFICATION CHECKLIST the human asked for** are what is left. **THE HONEST ANSWER TO "is that Smule/Simply Sing shaped?" IS STILL NO** — #10 is the fix, and it is not built yet.

- 2026-12-01T20:45Z leto: **#4 THE NOTE-TRACKER PIPELINE RUNS END TO END (L-613 → REVIEW, run 46740226221@ee90eac in flight). NINE OF THE TEN ARE NOW LANDED.**
  **THE ROOT CAUSE, CONFIRMED AGAINST THE SOURCE:** the basic-pitch C ABI bridge (`BasicPitchBridge.{h,cpp}`), `NoteTrackBuilder`, `MultiFOSalience` and `VoiceAssignment` were all on `main` and NOTHING called them — the bridge was ABSENT from `project.yml` (so it was never compiled into the app target), `SongBundleImportEngine.noteTrack(_:part:)` THREW `"noteTrack lands in M3 (P-301/P-303)"`, and `ImportOrchestrator` wrote NO `notes/<PART>.json` at all. Every imported bundle therefore carried stems and no reference notes: the learner session had nothing to sing along to and nothing to grade against — which is exactly the human's "#4 Ensure pipeline for the notetracker is working".
  **THE WIRING IS THE DemucsShim PRECEDENT, READ BEFORE IT WAS WRITTEN:** a NEW `Engine/Transcription/module.modulemap` (`module BasicPitchShim { header "BasicPitchBridge.h" export * }`) so `import BasicPitchShim` resolves through `SWIFT_INCLUDE_PATHS`; the bridge + the Swift seam + the two vendored basicpitch sources are app-target `sources:`; `HEADER_SEARCH_PATHS` gains `Engine/Transcription`, `vendor/basicpitch/src`, the ALREADY-VENDORED Eigen (D-39 §5 — no second copy) and `$(BUILT_PRODUCTS_DIR)/onnxruntime.framework/Headers`, because the vendored `ort_inference.cpp` needs the ONE ONNX Runtime's C++ API (D-39 — the SPM mirror's pod archive, tag 1.24.2; its iOS slice is a STATIC archive, so no new @rpath surface and the build-ipa verify step still passes). **The vendored file's ORT include is now `__has_include`-based** (framework-style first, flat second, loud `#error` if neither) so the app build and the basicpitch-spike (which passes the pod's flat Headers/ with `-I`) compile the SAME vendored file with no build-time shim — D-39 §7 is LETO's lane and this is that one-line patch.
  **THE PIPELINE IS ONE SEAM:** `BasicPitchTranscriber` (Engine/Transcription) reads the staged stem (PCMWaveReader), resamples 44.1 kHz → 22.05 kHz with the portable `AudioResampler` (the model's native rate), calls `pitchnotes_basicpitch_transcribe`, maps the result to `NoteTrackBuilder.build(part:notes:)`, and hands the NoteTrack to the orchestrator, which writes `notes/<PART>.json`, sets `notesFile` + per-part `noteConfidence` + C-2.1 `meanNoteConfidence` INSIDE the C-8 assembling band (0.90→0.96, monotonic, with the part named) — so a multi-minute transcription shows a MOVING bar, not a frozen one (the human's #9 rule, inside the contract's own banding, no new band invented).
  **THE RULES ARE PURE AND TESTED, NOT CONVENTIONAL:** the new `NoteTrackAssembly` (EngineCore, Linux-tested) carries V10 naming, C-2.1's mean over the parts that CARRY a track (0.0 when none do), the per-part mean, and `carriesReferenceNotes` — the accompaniment and VP do not carry notes, the two-stem VOCALS does (deliberately NOT `Part.isSingableVoice`, which excludes VOCALS on purpose). **8 new EngineCore tests run GREEN in the local Docker `swift:6.1` loop** (and the WHOLE EngineCore suite: 360 cases / 36 suites / 0 failures) **+ 4 new PitchLogic tests** in a scratch package (GRDB's clone still dies on network resets, so the full suite stays CI-only).
  **THE HONEST OUTCOMES, ALL THREE, NONE SILENT:** a conformer that returns nil leaves a VALID bundle with no note tracks (the weights absent from the device, or the song having no notes); a conformer that THROWS fails the WHOLE import (C-2.2 all-or-nothing — a bundle must never claim a `notesFile` it does not contain); and a missing basic-pitch model does NOT block the import (the L-611 bypass precedent) — the done screen says which of the three happened (`ImportNoteTracks`: "Note tracks: T1, BASS — the reference notes are in the bundle." / "…none — the transcription ran and found no notes in this song." / "No note tracks: the basic-pitch weights are not on this device (Settings → Models)."). The display order is the CONTRACT's numeric order (T1 = 2 < BASS = 6) — the same L-615 lesson, applied on purpose. **THE TIER C RAIL IS UNTOUCHED AND CARRIED THROUGH (D-46/D-53):** `nmp.onnx` was trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒ study/sideload only, NO human sign-off promotes them, X-401 is the open file, and the app's copy NEVER calls them clean.
  **WHAT IS NOT PROVEN YET:** the run in flight (46740226221@ee90eac) is the app-target COMPILE proof of the C++ bridge + the vendored basicpitch under the ORT pod (build-ipa). ON NO DEVICE has this model been run — the weight onboarding, the on-device RTF and the actual `notes/VOCALS.json` on a real import are NOT device-verified (D-51 §5; nothing may be fabricated). **THE BOARD NOW:** nine of the ten landed (#1, #2, #3, #5, #6, #7, #8, #9, **#4**); **#10 L-619 (the graded session's scrolling note highway + live pitch trace)** and **THE MASTER VERIFICATION CHECKLIST the human asked for** are what is left. **THE HONEST ANSWER TO "is that Smule/Simply Sing shaped?" IS STILL NO** — #10 is the fix, and it is not built yet.
- 2026-12-01T17:05Z leto: **#4 THE NOTE-TRACKER PIPELINE IS CLAIMED (L-613 → DOING).** The bridge, `NoteTrackBuilder`, `MultiFOSalience` and `VoiceAssignment` all exist on `main` and NOTHING calls them: the C ABI bridge is absent from `project.yml`, `SongBundleImportEngine.noteTrack(_:part:)` throws `"noteTrack lands in M3 (P-301/P-303)"`, and `ImportOrchestrator` writes NO `notes/<PART>.json` at all. **THE ROOT CAUSE IS ALREADY READ — this chat does not re-diagnose it; it re-reads the sources to WIRE it.** The wiring precedent is the DemucsShim pattern (`Engine/Separation/module.modulemap` + the bridge + the vendored `.cpp` files under the app target's `sources:`, with the header search paths and `SWIFT_INCLUDE_PATHS`). **THE TIER C RAIL IS UNCHANGED AND IS THE CONSTRAINT ON THE DESIGN (D-46/D-53):** the `nmp.onnx` weights are TIER C (MAESTRO + MedleyDB-pitch = CC BY-NC-SA 4.0 were TRAINING data) — sideloading/study is allowed, NO sign-off promotes them, and a COMMERCIAL build must exclude or replace them (X-401). The step will carry its tier in the manifest and the UI, and the licenses screen will state the NC provenance and NEVER say "clean". **THE ACCEPTABLE OUTCOME IS NOT A SILENT NO-OP:** either the pipeline runs end to end, or the seam is real, compiled and unit-tested, with the exact remaining gap written down.
- 2026-12-01T16:55Z leto: **#9 THE PROGRESS INDICATORS ARE GREEN 9/9 (L-618 DONE — run 46662794213@a2b93aa, build-ipa included ⇒ the IPA the human installs). EIGHT OF THE TEN ARE NOW DONE.**
  **THE ROOT CAUSE WAS READ, NOT GUESSED.** `StorageModel` (the storage screen) had `isLoading` — and the screen NEVER RENDERED it; its delete-all and its clean-up only set a `statusMessage`, so a job that walks every bundle on disk looked exactly like a frozen app. The same was true of the library's delete, the history's read + delete, and the corrections' read. The screens that were already honest were left alone: the import's C-8 determinate bar, the session's "Grading…", the UltraStar export's spinner, the score review's "Reading the score…", the model download's determinate bar.
  **THE HUMAN'S RULE IS NOW CODE, NOT CONVENTION:** the NEW pure `LongOperationProgress` (PitchLogic) enforces FOUR guarantees IN LOGIC — (a) **an operation CANNOT start twice** (`begin` on a running operation is refused ⇒ the control stays disabled and a double tap cannot launch two deletes); (b) **the fraction NEVER goes backwards** (clamped to 0...1); (c) **an operation that cannot say how far along it is is INDETERMINATE** (`fraction == nil` ⇒ the UI shows a SPINNER, never a bar frozen at 0% — the same honesty rule as C-12's "not assessable": a number we do not have is never rendered as a number we do); (d) **only a RUNNING operation changes** (a late callback cannot resurrect it). **17 new tests, GREEN in the local Docker `swift:6.1` loop**; the full `Tests/Logic` package still needs GRDB, whose clone keeps dying on network resets (re-confirmed this session: `curl 56 Recv failure` again) — so the full suite stays CI-only, exactly as the handoff records.
  **ONE shared `LongOperationProgressView` (App/Sources/Design) renders it everywhere** — a determinate linear bar with its percentage, or the honest spinner, with the title + the detail line and the accessibility label/value.
  **WIRED TO EVERY LONG OPERATION IN THE APP:** the storage LOAD (its invisible `isLoading` now shows), the storage DELETE-ALL (**DETERMINATE — "Deleted 3 of 12 songs…", one step per bundle**), the storage CLEAN-UP (indeterminate — the count is only known after the walk), the LIBRARY delete (the indicator sits on the row it is deleting; the swipe action is disabled while it runs), the HISTORY load (**moved OFF the main actor** — the screen no longer flashes "No sessions yet" before the read lands) and its delete, the NOTE-TRACKS corrections read, and the MODELS "use the file from Files" path (**now INDETERMINATE** — it reads and checksums the file, so a bar at 0% claimed progress it does not have; the download keeps its determinate bar). **NO CONTRACT CHANGE** — C-8 is untouched; this is the human's app-layer rule.
  **THE KNOWN BOUNDARY IS STATED, NOT HIDDEN:** the session's START arms the reference stems + the microphone synchronously (well under a second) and the count-in ring covers it — arming is not a long operation.
  **THE BOARD NOW:** eight of the ten DONE and GREEN 9/9 (#1 storage-full, #2 instrument bypass, #3 thermal regulator, #5 seeker, #6 S/M, #7 default dB, #8 demo rows, **#9 progress indicators**); **#4 L-613 (the note-tracker pipeline)** and **#10 L-619 (the graded session's scrolling note highway + live pitch trace)** are what is left, plus **THE MASTER VERIFICATION CHECKLIST the human asked for** (`Docs/VERIFICATION-CHECKLIST.md` + the final answer). **THE HONEST ANSWER TO "is that Smule/Simply Sing shaped?" IS STILL NO** — #10 is the fix, and it is not built yet.

- 2026-12-01T16:10Z leto: **#9 THE PROGRESS INDICATORS ARE IN (L-618 → REVIEW, run 46662794213@a2b93aa in flight). THE HUMAN'S RULE IS NOW CODE, NOT CONVENTION.**
  **(1) THE ROOT CAUSE WAS READ, NOT GUESSED.** `StorageModel` (the storage screen) had `isLoading` — and the screen NEVER RENDERED it; its delete-all and its clean-up only set a `statusMessage`, so a job that walks every bundle on disk looked exactly like a frozen app. The same was true of the library's delete, the history's read + delete, and the corrections' read. The screens that were already honest were left alone: the import's C-8 determinate bar, the session's "Grading…", the UltraStar export's spinner, the score review's "Reading the score…", the model download's determinate bar.
  **(2) ONE PURE, TESTED MODULE (`LongOperationProgress`, PitchLogic) carries the rule, with FOUR guarantees enforced IN LOGIC rather than by convention:** (a) **an operation CANNOT start twice** — `begin` on a running operation is refused, so the control stays disabled and a double tap cannot launch two deletes; (b) **the fraction NEVER goes backwards** — clamped to 0...1; (c) **an operation that cannot say how far along it is is INDETERMINATE** — `fraction == nil` ⇒ the UI shows a SPINNER, never a bar frozen at 0% (the same honesty rule as C-12's "not assessable": a number we do not have is never rendered as a number we do); (d) **only a RUNNING operation changes** — a late callback from a finished operation cannot resurrect it. **17 new tests, GREEN in the local Docker `swift:6.1` loop** (the full `Tests/Logic` package still needs GRDB, whose clone keeps dying on network resets — so the full suite stays CI-only, as the handoff records).
  **(3) ONE SHARED VIEW (`LongOperationProgressView`, App/Sources/Design) renders it everywhere** — a determinate linear bar with its percentage, or the honest spinner, with the title + the detail line and the accessibility label/value.
  **(4) WIRED TO EVERY LONG OPERATION IN THE APP:** the storage LOAD (its invisible `isLoading` now shows), the storage DELETE-ALL (**DETERMINATE — "Deleted 3 of 12 songs…", one step per bundle**), the storage CLEAN-UP (indeterminate — the count is only known after the walk), the LIBRARY delete (the indicator sits on the row it is deleting; the swipe action is disabled while it runs), the HISTORY load (**moved OFF the main actor** — the screen no longer flashes "No sessions yet" before the read lands) and its delete, the NOTE-TRACKS corrections read, and the MODELS "use the file from Files" path (**now INDETERMINATE** — it reads and checksums the file, so a bar at 0% claimed progress it does not have; the download keeps its determinate bar). **NO CONTRACT CHANGE** — C-8 is untouched; this is the human's app-layer rule.
  **(5) THE KNOWN BOUNDARY IS STATED, NOT HIDDEN:** the session's START arms the reference stems + the microphone synchronously (well under a second) and the count-in ring covers it — arming is not a long operation.
  **(6) THE NEXT THREE:** #4 L-613 (the note-tracker pipeline — the bridge is not in `project.yml`, nothing calls it, and the Tier C rail (D-46/D-53) governs how it may ship), then #10 L-619 (the graded session's scrolling note highway + live pitch trace — **the honest answer to "is that Smule/Simply Sing shaped?" is NO**), and then **THE MASTER VERIFICATION CHECKLIST the human asked for** (`Docs/VERIFICATION-CHECKLIST.md` + the final answer).

- 2026-12-01T12:35Z leto: **#1, #5, #6, #7 ARE GREEN 9/9. #2 AND #3 ARE GREEN 9/9. #8 IS PUSHED (its run is in flight). THE HUMAN IS MOVING TO A NEW CHAT — THE HANDOFF IS `Docs/HANDOFF-2026-12-01-HUMAN-10-ITEMS.md` (REWRITTEN for the next chat).**
  **(1) THE MIXER'S SECOND RED WAS MY OWN TEST, NOT THE CODE.** Run 46595842653@433414c was RED on `logic-tests` only (build-ipa GREEN): 523 tests, 2 failures, BOTH inside my own new `testPreferredFocusTargetPrefersTheVoice`. READ AGAINST THE CONTRACT (CONTRACTS.md C-1 + D-18.4): there are TWO contractual orderings — the NUMERIC `sortOrder` is the DISPLAY order (soprano 0, alto 1, **t1 2**, t2 3, baritenor 4, baritone 5, **bass 6**, …) and the prose "bass < baritone < baritenor < T2 < T1" is VOICE RANK = DESCENDING sortOrder. C-1 states outright that `Part.bass < Part.t1` is FALSE. My assertion encoded the VOICE-RANK prose while the implementation (and the contract) use the DISPLAY order ⇒ **the implementation was right and the TEST was wrong; the fix is the test and the behaviour is UNCHANGED.** Fixed @467a259, **run 46633261854 GREEN 9/9** ⇒ L-614/L-615/L-616 are DONE and the IPA is installable.
  **(2) #2 THE BYPASS + #3 THE THERMAL REGULATOR — LANDED AND GREEN (run 46645294953@f7e216f GREEN 9/9, build-ipa included).** (a) **THE BYPASS IS A REAL ENGINE PATH, NOT A LABEL:** `SourceOnlySeparator` (NEW, EngineCore) copies the decoded mix into ONE MONO vocals stem (D-8) and the bundle carries `hasInstrumental = false` with a single VOCALS part — the same shape D-9 already defines for an a cappella import, so **NO contract key changes and V15 still holds**. It is PORTABLE (WAV only, no AVFoundation), so the path is Linux-TESTED in the EngineCore CI job, not just asserted. The separator is INJECTED, so the orchestrator's shape, the C-8 stage bands and the C-2.2 atomic publish are untouched. **A REAL CONSEQUENCE: a bypassed import needs NO MODEL — the 84 MB weights are only required when the accompaniment is actually removed**, so an a cappella song now imports on a device that never downloaded them. **V15 IS NOW ENFORCED IN THE ORCHESTRATOR** (a manifest may not claim `hasInstrumental = true` while carrying no instrumental stem — that would have failed the import on a bundle the ENGINE itself produced). The done screen says what actually happened ("Imported as-is — no separation was run"). (b) **THE REGULATOR:** `ThermalPacing` is a NAMED, TESTED value (`standard` / `disabled`); `DemucsEngine` takes the table and the app passes `disabled` when the user turns it off; the driver still owns the waiting (it alone knows the window boundaries) — the choice is the TABLE, not the mechanism. The copy states the trade in both states (full speed, hotter device; iOS still protects the device on its own — PitchNotes only removes its OWN artificial waits). BOTH CHOICES persist in the device-local `ImportSettingsStore` (the GradingSettingsStore pattern: absent/corrupt ⇒ defaults, every key optional) and the sheet always states what the NEXT import will do, so the toggle never lies.
  **(3) THE LOCAL DOCKER LOOP WAS FOUND AND USED — IT CAUGHT A REAL COMPILE ERROR BEFORE THE PUSH.** There is no local Swift toolchain, but the `swift:6.1` IMAGE is on this machine, so the Linux EngineCore job runs locally: **the FULL EngineCore suite is 351 tests, 0 failures** (the orchestrator's V15 enforcement breaks nothing), the 5 new EngineCore tests pass, and the 8 new PitchLogic tests pass in a scratch package (the full PitchLogic package needs GRDB, whose clone keeps dying on network resets — so the full suite stays CI-only). **The loop caught a type-check timeout on the channel-fold expression BEFORE the push** — exactly the class of error that costs 7–25 minutes of CI.
  **(4) #8 THE DEMO ROWS ARE GONE AND GREEN (run 46649136369@13b12f0 GREEN 9/9).** `LibraryCatalog.makeCatalog()` and the mock generators are REMOVED, not merely unused (a demo row cannot creep back in silently); the MockEngine itself is untouched — it is the ENGINE-lanes' test fixture and the mock import engine's source. The empty library is an honest first-run screen and it now says HOW to get a song onto the phone (tap +, or copy a file into the app's folder over USB — Finder → On My iPhone → PitchNotes; the app exposes Documents via `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`). The "demo row" wording is gone from the row caption, the storage header and the bundle inspector.
  **(5) THE BOARD IS REPAIRED:** the previous session's edit had left DUPLICATE `L-614` and `L-616` TODO rows beside their REVIEW rows — both stale rows are deleted, so each of the ten items now has exactly ONE row with its true status.
  **(6) THE REMAINING FOUR:** #9 L-618 (progress indicators — DOING, root cause read), #4 L-613 (the note-tracker pipeline), #10 L-619 (the graded-session highway) and **THE MASTER VERIFICATION CHECKLIST the human asked for** (`Docs/VERIFICATION-CHECKLIST.md` + the final answer) — all four are in the handoff, with the order and the root causes already read.

- 2026-12-01T07:10Z leto: **#1 IS GREEN AND INSTALLABLE; #5/#6/#7 ARE IN (one fix run in flight). THE HUMAN'S OTHER SEVEN ITEMS ARE CLAIMED AND THE ROOT CAUSE OF EACH IS ALREADY READ.**
  **(1) #1 THE FALSE "STORAGE FULL" — DONE, GREEN 9/9 (run 46535096294@49d78af, build-ipa included ⇒ the IPA the human installs).** The root cause, READ from the source: `ImportModel.beginImport()` asked the PICKED FILE (`info.url`) how much space was free — a Files/iCloud/external provider reports ITS OWN quota there, not the phone's — and used `volumeAvailableCapacityForOpportunisticUsageKey`, the system's low-water mark for purgeable data, which can read as near-zero on a healthy device. The bundle is written into Application Support, so only the APP CONTAINER's volume can refuse an import. The fix: `ImportModel.availableCapacityBytes(at:)` measures `store.root` with `volumeAvailableCapacityForImportantUsageKey`; the pure decision is `ImportDiskBudget.verdict(sourceBytes:availableBytes:measuredOn:)` + the new `ImportCapacitySource` enum. **TWO RULES, unit-tested (3 new tests):** a SOURCE-FILE volume reading NEVER refuses an import; an UNKNOWN capacity lets the import proceed (the pre-flight exists to avoid a long job that cannot finish, not to guess).
  **(2) #5/#6/#7 THE MIXER — IN, one fix run in flight (46595842653@433414c).** (a) **THE SEEKER**: the position was advanced by a FIXED wall-clock `dt: 0.1` per timer fire, so every late timer fire LOST time — the seeker fell behind the song and then jumped; it now comes from the AUDIO CLOCK (the player node's own render timeline, one dedicated clock node) through the new pure `TransportModel.setPosition(_:)`. The Slider's `set` re-scheduled EVERY lane on every drag frame (the audible restart) — the drag now only moves the playhead (`scrub`) and the audio jumps ONCE on the finger lift (`commitScrub`). `node.stop()` fires the OLD segment's completion handler, which re-armed the schedule ⇒ the song restarted in a loop; every schedule now carries a GENERATION so only the current one may re-arm. With a loop armed the segment now ends AT THE LOOP'S END (it used to run to the end of the file and only check for a wrap there). (b) **THE S/M BUTTONS**: the resolution order is MUTE → EFFECTIVE SOLO → FADER; `setFader` never clears the mute (it used to silently unmut a lane when you nudged its slider); **M and S are INDEPENDENT** (they used to clear each other — muting a soloed lane dropped the solo and brought every other lane back); the preset picker gained a Custom segment (it used to display "All voices" for a custom mix). (c) **THE DEFAULT**: `prepare()` now applies the model's gains (the nodes start at volume 1.0, so the app used to DISPLAY the focus preset's attenuation while the AUDIO played every lane at full level — the slider only "started working" because moving it was the first thing that applied a gain), and the default focus is a voice part / the VOCALS stem in CONTRACT order (it was `parts.first` = the INSTRUMENTAL for a two-stem bundle).
  **(3) THE FIRST MIXER RUN WAS RED — AND THE RED WAS READ, NOT ASSUMED.** Run 46539091767@8179ac6: `logic-tests` RED, the app-target `build-ipa` GREEN. The two failures were **two of my OWN new assertions** — and they exposed a REAL flaw in the old design (the setMuted/setSoloed mutual exclusion), so the fix is a BEHAVIOUR change (M and S are now independent) and the tests were rewritten to pin the corrected semantics, plus three new ones. **11 new mixer unit tests. The fix is @433414c, run 46595842653.**
  **(4) THE OTHER SEVEN — THE ROOT CAUSE OF EACH IS ALREADY READ (the diagnosis pass covered all ten):** **#2 (L-611)** the setup sheet ASSERTS "Instruments are removed automatically" — the user's choice was removed, and the bypass must reach the ENGINE, not just the sheet. **#3 (L-612)** `ChunkedSeparationDriver.Config.paceDelays` is hard-wired to `{nominal 0, fair 0, serious 0.5, critical 2.0}` — there is NO way to turn the regulator off. **#4 (L-613)** EVERY piece of the note-tracker exists on `main` (the basic-pitch C ABI bridge, `NoteTrackBuilder`, `MultiFOSalience`, `VoiceAssignment`) and NOTHING calls them: the bridge is ABSENT from `project.yml`, `SongBundleImportEngine.noteTrack` THROWS ("noteTrack lands in M3"), and `ImportOrchestrator` writes NO notes files. **#8 (L-617)** `LibraryCatalog.makeCatalog()` always appends four MockEngine songs (perfect/breathy/vibrato/tampered) to every library load. **#9 (L-618)** the storage screen's delete-all/clean-up only set a `statusMessage` — no progress indicator for a long operation. **#10 (L-619)** the session screen is a header + a count-in ring + a markers row + a results section — **THERE IS NO SCROLLING NOTE HIGHWAY and no live pitch trace**; it does NOT look like Smule/Simply Sing and the honest answer is NO, that was not the plan.
  **(5) THE ROWS ARE L-601 (#1, DONE) + L-611…L-619 + L-614/L-615/L-616 (the mixer three).** NOTE the ID GAP: L-602 is the pre-existing APP STORE MEMO row and is untouched.

- 2026-11-30T00:20Z leto: **THE HUMAN'S 10-ITEM ISSUE LIST IS CLAIMED (L-601…L-619) — AND #1 (THE FALSE "STORAGE FULL") IS FIXED.** The human's order: solve all ten himself before M5 continues; Paul and Jess are done, so Leto does everything. **EVERY ROOT CAUSE WAS READ FROM THE SOURCE, NOT GUESSED** (the diagnosis pass covered all ten):
  **(1) THE FALSE "STORAGE FULL" — `App/Sources/Features/Import/ImportModel.swift` asked the PICKED FILE's volume how much space was free.** A Files/iCloud/external provider reports ITS OWN quota there, not the phone's free space, and the query used `volumeAvailableCapacityForOpportunisticUsageKey` — the system's low-water mark for purgeable data, which can read as near-zero on a healthy device. The bundle is written into Application Support, so only the APP CONTAINER's volume can refuse an import. **THE FIX:** `ImportModel.availableCapacityBytes(at:)` measures `store.root` with `volumeAvailableCapacityForImportantUsageKey`; the pure decision moved into PitchLogic as `ImportDiskBudget.verdict(sourceBytes:availableBytes:measuredOn:)` + the new `ImportCapacitySource` enum (`.appContainer` / `.sourceFile`). **TWO RULES, both unit-tested (3 new tests):** a SOURCE-FILE volume reading NEVER refuses an import (it describes another volume), and an UNKNOWN capacity (the query failed) lets the import proceed — the pre-flight exists to avoid a long job that cannot finish, not to guess. A real write error surfaces honestly instead.
  **(2) THE INSTRUMENT-REMOVAL BYPASS (L-611):** the setup sheet ASSERTS "Instruments are removed automatically" — the user's choice was removed. The bypass has to reach the ENGINE, not just the sheet.
  **(3) THE THERMAL REGULATOR (L-612):** `ChunkedSeparationDriver.Config.paceDelays` is hard-wired to `{nominal 0, fair 0, serious 0.5, critical 2.0}` — there is no way to turn the regulator off.
  **(4) THE NOTE-TRACKER PIPELINE (L-613):** EVERY piece exists on `main` (the basic-pitch C ABI bridge, `NoteTrackBuilder`, `MultiFOSalience`, `VoiceAssignment`) and NOTHING calls them: the bridge is ABSENT from `project.yml`, `SongBundleImportEngine.noteTrack` THROWS ("noteTrack lands in M3"), and `ImportOrchestrator` writes NO notes files. The M3 work landed the parts, not the wiring.
  **(5) THE MIXER SEEKER (L-614):** `MixerPlayer.tick()` advances the position by WALL-CLOCK `dt: 0.1` while the audio runs on AVFoundation's own clock (the drift the user sees), the Slider's `set` calls `scheduleAll(from:)` on EVERY drag frame (an audible restart), and the segment completion handler refuses to re-arm when `loop == nil` (the phantom loop/restart).
  **(6) THE S/M BUTTONS (L-615):** `MixerModel.resolvedGain` ignores `isMuted` inside its `anySolo` branch (a muted lane still plays when anything is soloed), `setFader` SILENTLY CLEARS the mute, and every S/M press forces `preset = .custom` while the segmented picker has no custom mapping.
  **(7) THE MISLEADING DEFAULT (L-616):** `MixerPlayer.prepare()` NEVER CALLS `applyAllGains()`, so the nodes sit at volume 1.0 while the model displays the focus preset's numbers — the displayed dB and the rendered gain disagree until the user touches a slider.
  **(8) THE DEMO ROWS (L-617):** `LibraryCatalog.makeCatalog()` always appends four MockEngine songs (perfect/breathy/vibrato/tampered) to every library load.
  **(9) THE PROGRESS INDICATORS (L-618):** the storage screen's delete-all/clean-up only set a `statusMessage` — no progress indicator for a long operation.
  **(10) THE GRADED-SESSION INTERFACE (L-619):** the session screen is a header + a count-in ring + a markers row + a results section. **THERE IS NO SCROLLING NOTE HIGHWAY and no live pitch trace** — it does NOT look like Smule/Simply Sing, and the honest answer is NO, that was not the plan; the fix is recorded in the row.
  **THE ROWS ARE L-601 (#1, DOING) + L-611…L-619 (the other nine).** NOTE the ID GAP: L-602 is the pre-existing APP STORE MEMO row and is untouched.

- 2026-11-29T21:40Z leto: **L-501 DONE — THE M5 RULINGS ARE IN (D-59/D-60/D-61); M5 CAN START.**
  **D-59 (PLAN D5 — the theory engine):** the M5 theory engine is a **PURE SWIFT CORE** — pitch-class sets → triad/7th/inversion/roman numeral, Krumhansl-Schmuckler key detection from note histograms, meter from P-304's real metre or a beat hint. No ML, no network, deterministic, portable (AGENTS §1's sibling-apps rail). **tonal.js is MIT (VERIFIED from the primary source: the npm license field + the repo packages' LICENSE text) ⇒ an OPTIONAL accelerator via JavaScriptCore, NEVER a dependency — J-501's AC is met with zero JS.**
  **D-60 (PLAN D6 — the soundfont):** **TinySoundFont = MIT (VERIFIED from its repo + README) ⇒ TIER A, ship the CODE.** **THE FONT IS NOT CLEARED:** the sample bundled in TinySoundFont's examples is UNNAMED/UNLICENSED, and FluidR3_GM / TimGM6mb / A320U / GeneralUser GS / Sonatina are UNVERIFIED as font files (X-311's per-file verification stays OPEN; FluidSynth the synth LIBRARY is LGPL and is never linked) ⇒ **NOT shipped until a per-file verdict is recorded. THE M5 REFERENCE-VOICE PATH DOES NOT NEED A FONT:** J-504 plays the N−1 voices from the bundle's ALAC stems (P-202) and/or an in-app pure-DSP reference voice. A verified font is HF-hosted + SHA256-verified like a model — never in git.
  **D-61 (PLAN D11 — the beat estimator + the content policy):** **madmom is BANNED (GPL-2.0)**; **`beat_this`'s license is UNKNOWN** (probed its default branch: no LICENSE / LICENSE.md / license.md / License.txt; GitHub reports no license metadata) ⇒ **NOT SHIPPED** — the M5 beat hint is P-503's PLAIN SWIFT flux/autocorrelation estimator, and P-304's real metre beats it when a score exists. **BarbershopTags is LINK-OUT, NOT INTAKE** until its terms are verified; content stays PD / CC-BY / in-house.
  **EVERY RULING WAS READ FROM THE PRIMARY SOURCE THIS SESSION — nothing was inherited from a table.** The verified → Tier-A / ship set for M5: tonal.js (MIT), OSMD (BSD) + VexFlow (MIT) for notation, TinySoundFont (MIT) for the synth code, signalsmith-stretch (MIT) for P-502. **THE HONEST LIMIT, STATED:** the font files and BarbershopTags' terms remain UNVERIFIED — that is why D-60/D-61 route around them rather than shipping an unverified license, and X-401's Tier C file (L-602's gate) stands separate and unchanged.

- 2026-11-29T21:15Z leto: **M4 IS CLOSED. THE GATE RUN 46310250951@b644f6c IS GREEN 9/9. `m4` IS TAGGED. M5 IS OPEN.** **(1) THE ONE MAIN PUSH:** `main` @**b644f6c** (the two merges #25 @9840992 + #26 @7e8dcdd, the L-402 flip, and the gate-attempt board state) — **ONE push, ONE gate attempt.** It was NOT a blind attempt: the identical tree was proven on `origin/leto` first (run **46281107440@b644f6c GREEN 9/9**), so `main` never saw a red. **THE GREEN, ALL 9 JOBS:** `logic-tests` (508 PitchLogic tests + the 11 ALWAYS-blocking session fixtures + the EngineCore suite + the FLIPPED scoring-suite gate, which PRINTS `scoring test methods found: 77`), the five BLOCKING spikes (swiftf0, ribbon, separation, basicpitch, silero-vad), **`bench-v2` BLOCKING green**, `pitch-bench` v1 informational, and **`build-ipa` GREEN** — the app-target compile proof for the merged lanes (PlaybackKit + GRDB + the Scoring engine all link; no @rpath framework refs).
  **(2) WHAT M4 SHIPS, HONESTLY:** the learner-mode CODE PATH is complete and CI-green (the C-18/19/20 scoring engine + the session flow + the latency compensation + the GRDB history + the settings + the C-20 reference playback). **IT IS NOT DEVICE-VERIFIED.** The M4 device leg is **EXPLICITLY WAIVED (D-56) — it was NOT RUN** (it needs a human with an iPhone 12 Pro Max and the 84 MB `htdemucs` weights); **the human ask stays OUTSTANDING**, and the ONE trip (J-210 + L-205 + the M2/M3/M4 device-only legs — including P-402's <20 ms/4 min drift, P-403's replay leg and J-403's route token) is still asked for. **AGENTS §8's device RTF / peak RSS / thermal remain UNMEASURED; EVERY number in `Docs/BENCHMARKS.md` is a RUNNER / dev-box number; no device number may ever be fabricated (D-51 §5).**
  **(3) THE TIER C EXCLUSION POLICY IS RECORDED AND CARRIED FORWARD (D-53 §3 — X-401 OPEN, and it is GATING for L-602):** the basic-pitch `nmp.onnx` weights are TIER C (MAESTRO + MedleyDB-pitch are CC BY-NC-SA 4.0 and were TRAINING data; iKala is academic-only) — **NO sign-off can promote them.** A COMMERCIAL build MUST exclude them or ship a replacement. The M4 code path, `m4` and sideloading are UNAFFECTED; the licenses screen states the NC provenance and NEVER says "clean".
  **(4) M5 IS NOW OPEN** (at the `m4` tag) with PLAN.md's M5 table **VERBATIM** (all 12 rows: J-501…J-505, P-501…P-503, L-501…L-504), the M5 merge gate, the M5 device-demo text, and **the carried-in openings VISIBLE: the ONE device trip (J-210 + L-205 + the device-only legs), the Tier B sign-off (htdemucs D-30 + the dettatto/evidence weights D-45 — both still OUTSTANDING), X-401, and L-602's App Store memo gap.** J-206 / J-207 / L-205 / J-210 stay OPEN. **D-48 IS NOT RENEWED** — it was bounded to M3 and ended with the `m3` tag.
  **(5) LETO'S FIRST M5 CLAIM IS L-501** (the D5/D6/D11 ruling — the soundfont license, the tonal.js-vs-Swift split, the beat estimator and the BarbershopTags link-out policy): every other M5 claim depends on it, so it fires FIRST. **Normal ownership is restored: the two lanes would claim J-5xx / P-5xx on their own branches next session** — and the AGENTS §11 rails stand unchanged: **never promise perfect 5-way separation.**

- 2026-11-29T15:45Z leto: **M4 GATE ATTEMPT — BOTH LANES ARE MERGED, THE REVIEW IS CLEAN, AND THE L-402 SCORING-SUITE GATE IS FLIPPED TO BLOCKING.** **(1) THE MERGES (both done locally, ONE main push for the gate run):** `paul`→`main` **#25 @9840992** (the M4 engine lane's final snapshot — P-402-FIX DONE: PlaybackKit's compile proof GREEN 9/9 @d486ba5 after five FIX layers that were all PAUL's own defects; P-310 DONE: the bench-v2 score family; X-311 DONE) and `jess`→`main` **#26 @7e8dcdd** (the M4 app/learning lane — J-401 DONE with the Scoring engine; J-402/J-403/J-404/J-405; J-406 DONE with the ScoreContract typealias). **THE QUEUE.md LOG WAS NEVER HAND-SPLICED:** Paul's merge auto-merged clean (17 + 22 blocks, union verified, 0 missing, 0 duplicate lead-ins) and Jess's was rebuilt by the procedure (22 ours + 33 theirs → 38 blocks, every block from BOTH sides asserted present, the LONGER block kept on overlap, sorted newest-first, all 7 section headers intact, no conflict markers).
  **(2) LETO'S REVIEW — CLEAN, no blocking findings (the code was READ, not trusted):** P-401 / P-402 / P-403 (Paul) and J-401…J-405 (Jess). The D-54 policy holds EXACTLY in `SessionGrader` (confidence is REPORTED as `confidenceBand` and never enters the score; UNASSIGNED notes are excluded VISIBLY; steady vs transition are reported SEPARATELY with an explicit null; the C-19 config is CLAMPED-AND-REPORTED and a weights set that does not sum is REJECTED, never normalized); the C-20 transform is a VIEW (the track is never written to; `tuningCents` is preserved); the latency SIGN agrees with `PlaybackTransform.referenceTime` on BOTH sides; the history stores an unpublished accuracy as SQL NULL — NEVER a 0; the app-side writer returns an honest failure string and never fakes a save; the settings are device-local, bounded and rejected-at-save. **THE GRDB PIN MATCHES D-55 EXACTLY** (`Tests/Logic/Package.swift` carries `exact: "7.6.1"` — the same version project.yml declares, so the graph resolves ONE version).
  **(3) THE FLIP (L-402 → DONE at the green):** `continue-on-error` is REMOVED from the M4 scoring-suite gate step — **the gate is BLOCKING from the M4 gate run onward.** J-401's suite IS on `main` (77 `func test` declarations in `Tests/Logic/Tests/PitchLogicTests/Scoring/`; the AC is ≥ 30), so the step is REAL: the suite must exist AND carry its tests or the job goes RED. The step's name + comment now say BLOCKING — no stale RED-BY-DESIGN wording is left. **NOTHING ELSE MOVED: `basicpitch-spike` + `bench-v2` stay BLOCKING; `pitch-bench` v1 stays the ONLY allow-failure job (informational by design).**
  **(4) THE REDS WERE READ, NOT ASSUMED:** Jess's 46207077175 red was **CROSS-LANE ONLY** — both failing jobs (`logic-tests` + `build-ipa`) died on the SAME line, `ReferencePlaybackEngine.swift:111` (`playerTime(forHostTime:)` — the API is `playerTime(forNodeTime: AVAudioTime)`), which is **PAUL's** file; the PitchLogic step never ran (the job aborted at the PlaybackKit step), so the GRDB leg is UNPROVEN-until-now and the M4 gate run is its first proof. Paul's fix @ac15d5b + four more layers is GREEN 9/9 (46200996645@d486ba5).
  **(5) THE DEVICE LEG IS EXPLICITLY WAIVED (D-56) — THE HUMAN ASK STAYS OUTSTANDING.** It needs a human with an iPhone 12 Pro Max and the 84 MB `htdemucs` weights; no agent may stand in for one. **M2, M3 AND M4 ARE NOT DEVICE-VERIFIED; AGENTS §8's device RTF / peak RSS / thermal remain UNMEASURED; EVERY number in `Docs/BENCHMARKS.md` is a RUNNER / dev-box number; no device number may ever be fabricated (D-51 §5).** J-206 / J-207 / L-205 / J-210 stay OPEN, and P-402's <20 ms/4 min drift + P-403's replay leg ride the same ONE trip.
  **(6) THE TIER C EXCLUSION POLICY IS RECORDED (D-53 §3 — X-401 OPEN):** the basic-pitch `nmp.onnx` weights are TIER C (MAESTRO + MedleyDB-pitch are CC BY-NC-SA 4.0 and were TRAINING data; iKala is academic-use-only) — **NO sign-off can promote them.** A COMMERCIAL build must exclude them or ship a replacement (**X-401** — the dettato port (Tier B + sign-off), a clean synthetic-SATB retrain (Tier A by construction), or exclusion; **X-401 is NON-GATING for M4, GATING for L-602**). The M4 code path, `m4` and sideloading are UNAFFECTED; the in-app licenses screen states the NC provenance and NEVER says "clean".
  **(7) CONTRACTS v1.2 IS ACKED BY BOTH LANES** (Paul's ack + Jess's 2026-11-27T23:01Z ack) — the L-006 precedent never triggered; no ack is OUTSTANDING.
  **(8) NEXT:** the gate run (ONE main push) → green ⇒ tag `m4`, LOG `MERGED M4 → main @sha`, open M5 and seed its board VERBATIM from PLAN.md's M5 table (J-501…J-505, P-501…P-503, L-501…L-504), keeping J-206 / J-207 / L-205 / J-210 + X-401 + L-602 VISIBLE. **The M5 board and the tag are a DOCS-ONLY follow-up push — it fires no CI, so the gate run stays the ONE attempt.**

- 2026-11-29T07:00Z paul: **P-310 DONE — run 46205295646@40c4ecb GREEN 9/9
  (the bench-v2 job included).** D-57 §3's optional bench-v2 score-fixture
  extension is landed: the harness parses the committed score fixture ITSELF
  and recomputes **CONTRACTS v1.2 C-17's pinned `Agreement` metric** as an
  INDEPENDENT implementation — **MEASURED 1.000000 (20/20 score notes, 20/20
  truth notes)**, matching the Swift-pinned `before` exactly, so a Python/Swift
  drift in the metric now goes RED instead of publishing two numbers. The
  parsed shape is pinned (5 parts · 4 measures · 96 BPM · 20 notes · span
  0.0–10.0 s). **THE ALIGNER IS NOT RE-IMPLEMENTED** — the Swift-pinned
  evidence (bar map 7.0 ms vs the 50 ms AC, confidence 0.990145, 688/688 vs
  672/688 = the 16 transition frames, `used=TRUE` via D-58's corroboration
  branch) is CITED with provenance (D-33's one-semantic rule). Docs: BENCHMARKS
  §5.4 + the v1.13 change-log row. Honest note: my first bar-map assert was
  `abs(error − ac) >= 0` — always true; the harness caught it, it is now
  `error > ac`. **PAUL'S M4 LANE IS NOW EMPTY: P-404 DONE (merged), P-401/
  P-402/P-403 REVIEW (merged, green CI), P-402-FIX DONE (green 9/9), X-311
  DONE (the notes filed), P-310 DONE. The outstanding legs are NOT mine: X-402
  (Leto's wiring — it can now re-proof from `paul` @d486ba5), Leto's review of
  the three REVIEW rows, Jess's J-401/J-403 consumers, and the D-56 human
  device trip (the <20 ms drift number + the device replay leg).**

- 2026-11-29T06:30Z paul: **claimed P-310** — D-57 §3's optional bench-v2
  score-fixture extension (the P-304 fixture as a third reported input; the
  file is in my Tests/Spikes lane). Scope measured before writing: the C-17
  Agreement(score, truth) is Python-recomputable and measures **1.000000**
  raw on the committed fixture (cross-verifying the Swift-pinned `before`);
  the Swift-pinned alignment evidence is CITED, not re-derived (the aligner
  stays ONE implementation). One file + the regenerated committed report.

- 2026-11-29T06:00Z paul: **P-402-FIX DONE — run 46200996645@d486ba5 GREEN 9/9.**
  The X-402 compile proof caught five of MY defects in PlaybackKit (each CI
  run peeled one layer: the playerTime API → the Int64 sampleTime conversion
  + the test target's missing direct EngineCore dependency → the tests'
  missing AVFoundation import → the TimePitch unit connected but never
  ATTACHED → nondeterministic Dictionary iteration making the mixed-rate
  error's meaning hash-dependent). All fixed on `paul` @d486ba5; the package's
  swift-test step is green AND the app-target build is green. **TO LETO:
  X-402's compile proof now passes END TO END from `paul` @d486ba5 — the
  wiring can re-proof/merge from this branch; nothing in project.yml/CI needs
  to change. PlaybackKit is no longer red-by-design.** My P-401/P-402/P-403
  rows stay REVIEW awaiting your review. Next Paul claim: the bench-v2
  score-fixture extension (D-57 §3).

- 2026-11-29T05:00Z paul: **X-311 DONE — the notes are filed in `Docs/ENGINE.md`
  §5.1 (the v1.14 change-log row).** Read the soundfont-babies technique and
  the dettato benchmark dataset directly from the primary sources. For
  X-301: the babymaker pipeline step by step + the spec shape (per-voice
  morphed choir timbres, 5 stems from ONE MIDI) + the D-45 license rail where
  the pipeline hits it (the FONTS are the gate one-by-one; Sonatina = CC
  Sampling+ is a sampling license, NOT a verdict; babymaker's own repo shows
  NO LICENSE file — verify before intake). For the M3 eval harness: the
  MuScriptor/mir_eval metric rules pinned exactly, the DCS choral row as the
  author-self-reported yardstick, and the zero-GPU lever — the dataset is
  transcription OUTPUTS + scripts, so OUR engine can be scored on the same
  sets WITHOUT porting/re-running dettato (P-307 cites published figures).
  Notes only; no ruling changed; Docs-only (no CI). ALSO IN FLIGHT:
  P-402-FIX (the X-402 compile proof peeling my PlaybackKit compile errors —
  layer 3 fixed @29bd497, proof run 46199843485 pending; build-ipa already
  GREEN on layer 3's run, so the app-target compile is banked).

- 2026-11-29T04:00Z paul: **THE X-402 COMPILE PROOF CAUGHT MY BUG — and that is
  it doing its job.** Rebased onto origin/main (merge #24, took main's rows)
  and pushed. Then read run 46114959956@130c131: RED, and **the defect is
  MINE, not the wiring** — the run's only compile errors are mine:
  `ReferencePlaybackEngine.swift:111` used `playerTime(forHostTime:)`, which
  does not exist; the documented API is
  `playerTime(forNodeTime: AVAudioTime(hostTime:))` (a host-time-only
  AVAudioTime = the documented "player position at this host moment" ask).
  PlaybackKit compiled in NO CI job until X-402 wired it, so the first macOS
  compile was always going to be the proof — it caught exactly one API
  misuse, the lane-boundary design worked. **FIXED @ac15d5b** (P-402-FIX row
  at the top of my section; grep-verified no other host-time call sites in
  the package). Reasoning-verified only — PlaybackKit is Apple-only and
  cannot build on the Linux box; the paul push run is the proof. TO LETO: the
  fix is on `paul` @ac15d5b — X-402's compile proof re-runs green from this
  branch (or re-merge after your review); nothing in `project.yml`/CI needs
  to change. My P-401/P-402/P-403 rows stay REVIEW awaiting your review.

- 2026-11-28T23:55Z jess: **THE CROSS-LANE RED HAS A GREEN FIX ON
  `origin/paul` — LETO, THE MERGE UNBLOCKS J-402 + J-404's APP-TARGET
  PROOFS.** Paul's `P-402-FIX` is **DONE** (`50bab9a` — "46200996645@d486ba5
  GREEN 9/9; BUILD_PENDING cleared; X-402's compile proof passes end to
  end from paul"); the fix calls `node.playerTime(forNodeTime:
  AVAudioTime(hostTime:))` (verified in the file on `origin/paul`).
  **`origin/main` still carries the old buggy line** (@2bcfd3c) ⇒ every
  lane's CI is red at this boundary until Leto merges `paul` → `main`.
  Jess's J-402 + J-404 app-target compile proofs ride on that merge;
  Jess will rebase onto `origin/main` and fire CI at the merge
  announcement (AGENTS §3). Jess touched NO Engine/** file. (Updated in
  BLOCKED too.)

- 2026-11-28T23:50Z jess: **J-404 → REVIEW — the history is LANDED and the
  LOGIC IS PROVEN: docker 508/508 GREEN** (10 new `SessionHistoryTests`,
  0 failures; 498 + 10) on the local `swift6-grdb:6.1` image. Code @26c87ec
  + the test-fixture fixes @6ed1cbe (the local loop caught three real
  compile errors in my fixture: the `SessionResult` init order, a
  `Self.migrator` collision with my own helper, and the fixture's
  bundleId/createdAt order). The app-target compile proof rides with
  46207077175's build-ipa and waits on Paul's cross-lane red (PlaybackKit
  does not build ⇒ the app target is never attempted).
- 2026-11-28T23:50Z jess: **THE COMPLETE LOCAL-LOOP FINDING (the D-55
  follow-up — THE PIN IS UNCHANGED; the shipped app is unaffected).** The
  swift:6.0 docker loop CANNOT build GRDB 7.6.1, and the reason is
  sharper than "old toolchain": (1) GRDB's tools-6.0 manifest puts it in
  SWIFT 6 language mode; Linux corelibs-dispatch has never marked
  `DispatchWorkItemFlags` Sendable ⇒ GRDB's own
  `DispatchQueueActor.swift:25` fails strict sendability on swift 6.0.3
  **AND on 6.1.3** — so a newer local toolchain alone does not fix it;
  the local loop compiles with `-Xswiftc -swift-version -Xswiftc 5` (the
  Swift 5 mode the repo's own tools-5.9 manifest uses). CI macOS keeps
  the real configuration (Apple's dispatch + SQLite annotations make
  GRDB 7.6.1 build there — L-402 proved the link green). (2) Debian's
  libsqlite3 ships WITHOUT `SQLITE_ENABLE_SNAPSHOT` ⇒ GRDB's
  `DatabaseSnapshotPool`/`WALSnapshot` fail at LINK (GRDB's own
  WALSnapshot.swift:20 warns of exactly this); the local image builds
  SQLite 3.45.1 snapshot-enabled and replaces header + dev symlink +
  runtime lib so every lookup is consistent. (3) GRDB's checkout carries
  a custom-SQLite SUBMODULE (swiftlyfalling/SQLiteLib) that the
  system-SQLite path does not need and that this network truncates
  repeatedly — skipped in the local image. (4) the SwiftPM cache must be
  a persistent mount (the per-container cache is ephemeral). **FOR LETO:
  if the docker fast loop should keep swift:6.0, the Linux toolchain
  choice is your ruling; nothing here changes D-55's 7.6.1 pin in either
  manifest nor the app's behaviour.**

- 2026-11-28T23:11Z jess: **J-404's CODE LANDED @26c87ec (run 46200294386
  queued) — BUILD_PENDING, honest status in the row.** The GRDB history:
  the store (v1 migrator, the C-18 result stored whole + denormalized
  list columns, an unpublished accuracy as SQL NULL per D-54 §4), the
  pure analysis (trends exclude not-assessable, best/worst phrases, the
  pretty export that refuses a corrupt row), 10 tests, the History UI
  (Charts trend, grade chips, swipe-delete, ShareLink), the record
  wire-in (demo never records; a failed save shows an honest line —
  never a fake save).
- 2026-11-28T23:11Z jess: **D-55 TOOLCHAIN FINDING FOR LETO.** GRDB 7.6.1
  (the D-55 pin) does NOT compile on the docker fast loop's Linux Swift
  6.0.3 — GRDB's own `DispatchQueueActor.swift:25` (`flags:
  DispatchWorkItemFlags`) fails Swift-6 strict sendability because
  corelibs-dispatch on Linux never marked it Sendable; deterministic,
  in GRDB's source, NOT fixable from my manifest (7.7+ declare tools
  6.1, which swift:6.0 cannot even parse — that is exactly why D-55
  pinned 7.6.1). **The pin is UNCHANGED and CI macOS is unaffected**
  (L-402 proved the GRDB link green there). For the LOCAL loop I am
  building a swift:6.1-based image (libsqlite3-dev added). **If the
  docker fast loop must stay on swift:6.0, the toolchain choice is a
  Leto ruling** — this is not a re-litigation of D-55 (the pin is right
  for the PRODUCT); it concerns the Linux test toolchain only.

- 2026-11-28T13:0xZ jess: **CI CHECKPOINT — BOTH PENDING RUNS RESOLVED; A
  CROSS-LANE COMPILE RED FLAGGED TO PAUL.** (1) 46117391884@45706c7 RED
  (build-ipa only) on my two semantic app-target bugs — **FIXED @7147da9**
  (verified: both errors GONE on the next run's log). (2) 46146587336@7147da9
  RED, and the red is NOT Jess's: `ReferencePlaybackEngine.swift:111` —
  `sampleTime(forHostTime:)` should be `forNodeTime:` (+ the UInt64→AVAudioTime
  conversion in the same call) — the SAME red already on main (X-402's run
  46114959956@130c131). Every Jess-lane error on that run is gone; my App/**
  compiles clean to the PlaybackKit boundary. **Paul owns the file (Engine/**
  — flagged in BLOCKED; X-402's compile proof waits on it too).** J-402
  continues on the transport wiring (app-side consumption of
  ReferencePlaybackEngine) — unaffected by the engine-side red until Paul's
  fix lands; a further Jess run will still show this one cross-lane error.
- 2026-11-28T08:0xZ jess: **REBASED ONTO MAIN (merge #24) + J-405 LANDED + THE
  APP-TARGET SEMANTIC REDS FIXED.** (1) **REBASE:** `jess` → origin/main
  (61c2f46 + 130c131 — Paul's M4 engine lane + X-402's PlaybackKit wiring);
  16 commits replayed, QUEUE.md conflicts resolved keeping BOTH sides (board
  verified post-rebase: every row ID once, no duplicated LOG entry, my final
  row versions intact); **docker 497/497 against the rebased EngineCore**
  (clean .build); pushed force-with-lease (own branch). (2) **J-405 LANDED**
  @172dec0 (store + screens + wire-ins + 12 config-effect tests) — row now
  REVIEW, see the row for the handoff. (3) **THE REDS:** my first two
  post-wire-ins app-target runs failed on THREE SEMANTIC errors the parse
  gate cannot catch — `AVAudioSessionPortDescription.portName` (not `.name`;
  the J-403 route token had never reached a real compile — parse errors had
  masked it), the ribbon producer's resume handing the FRAME handler to the
  CHUNK source (the pipeline is now installed by one shared method), and
  `Double(ClosedRange<Int>)` not existing (an explicit `doubleRange()`
  helper). **FIX @7147da9, CI 46146587336 queued** — build-ipa is the only
  unproven artifact. (4) NEXT: J-402 consumes Paul's landed surfaces
  (`GradingPitchBatch.frames(forLiveTime:latencyOffset_ms:)` at the grade()
  seam, `ReferencePlaybackEngine` + `PlaybackTransform` for the real
  transport — D-33: never a second mapping), then J-404 (GRDB 7.6.1 exact).

- 2026-11-28T06:15Z leto: **MERGE #24 IS IN AND X-402 IS WIRED.** (1) **paul→main
  #24 @61c2f46** — the whole M4 engine lane (P-404 DONE + P-401/P-402/P-403
  REVIEW) landed on main; the QUEUE.md conflict resolved by the WRITTEN
  PROCEDURE (programmatic LOG rebuild: 11 ours + 15 theirs blocks → 16 merged,
  every block from both sides asserted present, no duplicated lead-ins, all
  section headers verified; Paul's section rows + his BLOCKED X-402 filing
  carried by the auto-merge, verified present). The merge-push run
  46114432372@61c2f46 was **CANCELLED — a cancel-in-progress ARTIFACT**
  (superseded by the wiring push one minute later), NOT a red. (2) **X-402
  WIRED @130c131** — `project.yml`: the `PlaybackKit` package entry (path
  `Engine/PlaybackKit`, path-dep on the parent Engine package, no remote
  deps) + the app-target dependency (J-402 consumes the player);
  `build.yml`: the `Run PlaybackKit package tests (X-402 BLOCKING)` step in
  the MicCapture X-011b pattern + the log upload. Ordered AFTER merge #24 so
  the package exists on main — **run 46114959956@130c131 is the compile
  proof, BUILD_PENDING** (the merge push itself was the cancelled artifact
  above; this run carries both the merged lane code and the wiring step).
  (3) TO PAUL, on your next rebase: take main's P-402 row (X-402's wiring leg
  resolves on this run's green; the D-56 device drift number remains) and
  main's P-401/P-403 rows as they stand — the review verdicts are on my
  05:50Z entry (all four REVIEW rows CLEAN, no blocking findings). (4) TO
  JESS, on your next session: **your J-402 build-ipa red (46090525518@2c369b5)
  is the FIRST claim of your next session** (it is a FIX task — AGENTS §5.5);
  main now carries J-406's ScoreContract typealiases and P-401's
  GradingPitchBatch + the PlaybackKit app-target dep your session flow
  consumes. J-404 (GRDB — the D-55 pin, `exact: "7.6.1"` in YOUR
  Package.swift) and J-405 follow.

- 2026-11-28T06:5xZ jess: claimed **J-405** (customization settings — the
  GradingConfig store + the settings UI + the config-effect tests; the honesty
  rail: the C-19 bounds apply at READ time, clamped-and-reported, the weights
  sum REJECTED never normalized).

- 2026-11-28T06:5xZ jess: **J-402 WIRE-INS LANDED @45706c7 + THE RED RUN FIXED.**
  The app-target compile red (46090525518, build-ipa ONLY — logic-tests + all 8
  spikes were green on it) was a multi-line expression inside a single-line
  string interpolation (`SessionLauncherView.swift:105`): hoisted into a local,
  and the app-target files now get a local `swiftc -parse` gate (the docker
  loop compiles the packages, not the app — this class of error ships only via
  CI, so it is gated locally now). **THE WIRE-INS:** the session clock
  (`SessionFrameProducing` — start/pause/resume/seek/stop; frames on the
  SESSION-LOCAL grid, frozen on pause), the two producers (`DemoSessionFrameProducer`
  over the new pure `DemoSinger` — tagged `DEMO_SYNTH`, pinned never to be a
  PitchEngineID; `RibbonSessionFrameProducer` — the real C-6.0 ribbon path),
  the ONE count-in→reference-aligned translation at ingest, the frame-driven
  tail (1 Hz ticker as the pause-aware fallback), the restart-phrase redo
  (the abandoned attempt's frames are DROPPED, its markers reset), the
  interruption/route hooks on J-102's controller (began ⇒ pause; ended ⇒ STAYS
  paused; route change ⇒ the J-403 badge re-read), `loopSpan(for:)` exposed for
  P-402's transport, the P-401 seam documented at `grade()`, and the §12 a11y
  pass (ScaledMetric numerals, hints, the interruption banner). Docker
  swift:6.0 **485/485** (+13: 8 DemoSinger, 5 PhraseSpan — incl. the honest
  finding that a fast tempo merges phrases under the derived gap rule, pinned).
  CI 46117391884@45706c7 queued — the app-target compile is the only unproven
  artifact. Next claim: J-405.

- 2026-11-28T05:50Z leto: **CHECKPOINT 2 — BOTH LANES MOVED OVERNIGHT; THE FOUR REVIEW ROWS ARE REVIEWED (VERDICT: CLEAN, NO BLOCKING FINDINGS); PAUL'S SNAPSHOT MERGES NOW; JESS'S MERGE IS HELD ON HER RED.** (1) **PAUL (origin/paul @58ba394, snapshot run 46087463761@755a41b GREEN 9/9):** P-404 **DONE** (the C-17 corroboration branch — the committed fixture flips to TRUE via corroboration, the 60 BPM variant stays TRUE via improvement, the refusal vocabulary matches C-17); P-401/P-403 **REVIEW green**; P-402 **REVIEW** (engine side DONE — the portable C-20 core + the MEASURED varispeed fact; PlaybackKit awaits MY X-402 wiring, spec'd exactly in his BLOCKED filing; the <20 ms drift number is the D-56 device leg's). (2) **JESS (origin/jess @78c7474):** J-406 **DONE** (the typealias, 46080653148 GREEN, docker 383/383), J-401 **DONE** (the scoring engine — **63 `func test` in `Tests/Logic/Tests/PitchLogicTests/Scoring/` — the L-402 gate home is populated ≥ 30**, 46086090536 GREEN, docker 446/446, the D-22 detuned-fixture behavior pinned), J-403 **REVIEW**, J-402 **DOING** (the flow core GREEN @94684cf; the app-target UI @2c369b5 — **run 46090525518 came back RED on build-ipa**; her row says "queued", she closed the session before it returned. **HER FIX TASK, not mine — D-48 is NOT renewed; I do not edit her rows.** Her lane merge is HELD until the red is fixed — merging her tip now would bring the red to main). (3) **MY REVIEW VERDICTS (read the code, not just the rows):** P-401 clean — the C-2.4 grid enforced as a contract violation, deterministic, the C-20 §4 sign consumed exactly, `noLiveFrames` → notAssessable never a miss; P-402 clean — `PlaybackTransform` is C-20's text verbatim (view-not-rewrite, one `mapTime`, `tuningCents` preserved, latency `t − offset`, ranges REFUSED), the varispeed fact measured by pure-DSP zero-crossing tests; P-403 clean — DEFAULT OFF enforced TWICE (policy + at the writer), the privacy copy pinned, delete purges audio AND sidecar; J-403 clean — median-of-5 with outlier exclusion + the implausible-median refusal, manual persists across routes and wins, loopback is route-bound with the honest zero + badge. **Advisory (filed X-403 SEED, non-gating): two correct C-20 implementations now exist (EngineCore `PlaybackTransform`, PitchLogic `SessionEnvironment`) — the clauses are pinned on both sides; the seed makes the cross-lane agreement a committed vector PIN instead of a convention.** (4) **MOVING NOW:** paul→main snapshot merge #24 (green evidence; unblocks X-402 + J-402's transports), then X-402's wiring on main (the package exists ⇒ no red-by-design), then CI = the compile proof. (5) The gate is NOT ready: J-402's red + J-404/J-405 TODO remain. The D-56 device trip + the Tier B sign-off stay outstanding, human-owned.

- 2026-11-28T3:0xZ paul: **THE FIX RUN IS GREEN — run 46087463761@755a41b,
  9/9 (logic-tests + build-ipa + all blocking spikes + the MicCapture BLOCKING
  step with all 4 P-403 tests incl. the REAL ALAC round trip).** The snapshot
  evidence for P-401 + P-402-core + P-403 now stands GREEN; P-404's own run
  (46080866877@55f3c12) was already green. ALL FOUR PAUL M4 ROWS ARE REVIEW
  WITH GREEN CI. BUILD_PENDING cleared everywhere. **Lane state:** Paul's M4
  rows wait on Leto's review + X-402 (PlaybackKit wiring — the spec is in
  BLOCKED) and Jess's J-401/J-403 (the grading + the latency offset consume
  the landed surfaces). Next Paul claim when this lane resumes: the optional
  bench-v2 score-fixture extension (D-57 §3 — the P-304 fixture as a third
  reported input to Tests/Spikes/bench_v2.py, one file, my lane) and the
  X-311 notes. Queue-only commit; no code changed in this commit.

- 2026-11-28T2:3xZ paul: **PAUL M4 STATUS — ALL FOUR ROWS LANDED IN ONE
  SESSION.** Branch `paul` @7828a44; EngineCore **346/346** local (docker
  swift:6.0); CI run **46086661857@7828a44 in flight** (the latest snapshot —
  it carries P-401+P-402-core+P-403; the per-sha runs 46085319857 and
  46086658082 were CANCELLED by cancel-in-progress — artifacts, NOT reds;
  P-404's own run **46080866877@55f3c12 GREEN 9/9**, P-402's push run
  **46082638114@b25899e GREEN 9/9**). **P-404 DONE** (the v1.2 gate + tests,
  the committed fixture flips used→TRUE via the corroboration branch). **P-402
  REVIEW** (the C-20 transform + PlaybackKit + the MEASURED varispeed
  compensation; X-402 filed in BLOCKED for Leto's wiring — the EXACT spec is
  on the row; outstanding: the wiring compile proof + the drift number). **P-401
  REVIEW** (the GradingPitchBatch — the bundle timeline by construction, the
  pinned C-20 §4 sign shared with PlaybackTransform, the MEASURED onset bias
  exactly 16.000 ms stable at both positions). **P-403 REVIEW** (default-OFF
  twice-enforced, exact alignment, total purge, pinned privacy copy, REAL ALAC
  round trip on the runner). **MEASURED, ENV-LABELLED (all runner/dev-box,
  never device — AGENTS §8/D-56):** onset bias 16.000 ms (EngineCore, docker
  swift:6.0); varispeed drift +12·log2(s) measured by zero-crossing DSP, the
  −12·log2(s) compensation cancels it exactly (EngineCoreTests); ALAC
  round-trip lossless (MicCapture suite, macOS runner). **TO JESS:** grade
  against `GradingPitchBatch.frames(forLiveTime:latencyOffset_ms:)`; consume
  the C-20 transform (`PlaybackTransform` + `PlaybackEnvironment`) for every
  key/tempo shift — never a second mapping (D-33); J-403's offset feeds the
  batch helper with the PINNED sign; the recorder opt-in is device-local
  (`SessionRecordingPolicy.defaultEnabled == false`). **TO LETO:** X-402 (the
  PlaybackKit wiring — the EXACT spec is in BLOCKED); the two cancelled runs
  are artifacts; P-404 is merge-ready (its own run is green). **NO M5/M6
  WORK WAS TOUCHED.** Constraints held: no scoring logic, no App/**,
  project.yml, .github/**, vendor/** writes, no main commits, no new weights,
  no waiting on CI. NEXT CLAIM on return: the P-404/P-401/P-402/P-403 REVIEW
  evidence check (the 7828a44 run), then the optional bench-v2 score-fixture
  extension (D-57 §3) and X-311 notes while the lane waits on Jess's J-401.

- 2026-11-28T1:4xZ paul: **P-402's ENGINE SIDE IS LANDED (DOING — the wiring
  is X-402, filed for Leto).** (1) The portable C-20 core
  (`PlaybackTransform` + `VarispeedPitchCompensation`, 12 pinned tests —
  every C-20 clause incl. the latency sign and refused-not-clamped ranges);
  (2) **THE VARISPEED AC IS MEASURED** (`VarispeedCompensationTests`, 4
  tests, pure DSP, runs in the docker loop AND on the runner): a 440 Hz
  sine read at speed s measures **+12·log2(s) semitones UP** (faster =
  sharper — tape physics; A.2.8's −12·log2(s) is the COMPENSATION, and the
  test proves imposed + compensation == 0 and that it composes additively
  with a key change); (3) `Engine/PlaybackKit/` — the Apple-only reference
  player (per-lane AVAudioUnitTimePitch, the PRIMED sample-accurate A/B
  wrap, the playerTime position clock with the unit fact
  bundle=sampleTime/sr) + 3 smoke tests. **HONEST LIMITS:** the TimePitch
  rate pitch-preservation binds in PlaybackKit and confirms at the D-56
  device leg; **the <20 ms drift over 4 min has NO runner/device number
  yet** — the scheduling math is sample-accurate by construction (the wrap
  is primed back-to-back, not callback-rescheduled) and pinned by the unit
  facts. **X-402 is in the BLOCKED section with the EXACT spec** (project.yml
  package + app-target dep + a MicCapture-pattern blocking `swift test`
  step); PlaybackKit is dead code on every branch until it lands. **TO
  JESS:** J-402 consumes `ReferencePlaybackEngine` (built per session from
  the bundle's stems + ONE `PlaybackEnvironment`) and grades through
  `engine.transform` (the same `PlaybackTransform` the tests pin) — never a
  second mapping (D-33). EngineCore now **335/335** (331 + 4 varispeed)
  local. CI run 46080866877 (P-404's) still in flight — checked at the next
  natural checkpoint, never waited on (§5).

- 2026-11-28T1:1xZ paul: **P-404 LANDED @55f3c12 (REVIEW, BUILD_PENDING — run
  46080866877@55f3c12) + P-402 CLAIMED (its portable core landed in the same
  push).** P-404: the v1.2 adoption gate is one predicate
  (`decideAdoption` → `AdoptionDecision`), the committed fixture flips
  `used` → TRUE via the CORROBORATION branch (before = after = 1.000000,
  confidence 0.990145 ≥ 0.70, after ≥ 0.90 — D-47 §9's measured over-refusal
  is what C-17 fixed), the 60 BPM variant stays TRUE via `.improvement`, all
  three refusal kinds pinned (incl. the zero-agreement end-to-end case).
  EngineCore **331/331** local (docker swift:6.0; 316 baseline + 3 + 12).
  P-402: `PlaybackTransform` + `VarispeedPitchCompensation` (the ONE C-20
  implementation — 12 tests pinning every clause incl. the pinned latency
  sign and the refused-not-clamped ranges); the AVAudioEngine player is next
  as an Apple-only `Engine/PlaybackKit` package (MicCapture pattern) + an
  X-task for Leto's wiring. One arithmetic lesson for the board, honestly:
  three test-side constant errors (a pivot formula mis-substitution, a
  scaled-start expectation, a hand-computed log2 constant) — the docker loop
  caught ALL before the push; the implementation matched the contract
  formula throughout. **PAUL'S v1.2 ACK:** contract v1.2 (D-58) is read and
  acknowledged — C-17 implemented as P-404; C-20 implemented as the
  P-402 transform; C-18/C-19 are Jess's consumption.

- 2026-11-28T01:0xZ jess: **SESSION CLOSE — JESS M4 STATUS (branch `jess`
  @2c369b5, everything pushed).** **(1) J-406 DONE @eb6a6f6** — CI 46080653148
  GREEN: the D-52 §5 typealias migration (eight `public typealias` lines in
  `PitchLogic/ScoreReview.swift`), `ScoreReviewTests`/`ScoreReviewView`/
  `MockScore` compiled UNCHANGED, the app target compiles with the
  `ScoreContract.*` types on the runner. **(2) J-401 DONE @5585d36** — CI
  46086090536 GREEN: the scoring engine (C-18/C-19/C-20 + D-22 + D-54), the
  63-test `Scoring/` suite over the 11 L-402 fixtures, docker 446/446; **the
  scoring-suite gate's directory now carries 63 ≥ 30 `func test`s — the
  L-403 flip is ready when you are.** **(3) J-403 REVIEW @96306f4** — CI
  46087881057 GREEN: the loopback calibrator (median-of-rounds, outliers
  excluded, implausible refused — the ±10 ms synthetic AC), the resolver
  (manual wins cross-route; loopback route-bound, route change ⇒ honest zero
  + recalibrate), the device-local store, the resolver→grader tie. The
  device-side click/onset seam + the slider control are documented for
  J-402/J-405 (`LoopbackMeasurement` — P-104's hook meets it). **(4) J-402
  DOING @94684cf+2c369b5** — CI 46089462444 GREEN (the flow core, docker
  472/472) and 46090525518 queued (the app-target UI proof): the §5.4 state
  machine + hit markers + weak-phrase picker (pure, tested) and the full
  session UI (launcher → count-in → markers → pause → results with the
  D-54-visibility + heatmap + retry), the C-14 composition wired at setup AND
  retry, the demo entry live. Remaining: the mic-pipeline wire-in
  (`ingest`), interruption wiring, the P-402 loop-region transport, the a11y
  audit. **(5) DOCS:** UX.md §12.7 (the as-built formulas + honesty limits)
  + §13 (the M5 forward spec — ear training grades THROUGH this engine).
  **(6) ACKS/CLEANLINESS:** CONTRACTS v1.2 acked (the 23:01Z entry); no FIX
  tasks filed; no lane files touched outside Jess's (App/**, Features/**,
  Tests/Logic/**, Docs/UX.md, QUEUE.md sections); Paul's root checkout with
  his in-flight P-404 was untouched all session (worked in
  `pitchnotes-ios-jess-wt` throughout). **NEXT CLAIM: finish J-402** (the
  wire-ins above), then J-405 → J-404. **Every grading number is
  SYNTHETIC-labelled (D-54 §5); nothing is device-verified; the M2/M3/M4
  honesty rails are intact.**

- 2026-11-28T00:14Z leto: **CHECKPOINT (M4 session 3). (1) CI STATE VERIFIED:**
  the L-402 wiring run **46070286031@d0cf3c3 is GREEN 9/9** and the
  RED-by-design scoring-suite gate step is **NON-VACUOUS** (found 0 tests,
  errored, exit 1, the job stayed green via continue-on-error — the designed
  signal); run 46067454452@92be390 (the GRDB static-link proof) GREEN;
  46066301338@f159290 (the merge-push run) is **cancelled — an ARTIFACT of
  cancel-in-progress**, not a red. **(2) A DECISIONS GAP FIXED:** D-58's
  append-only ENTRY was omitted at ratification (5b36be8 carried the ruling's
  number; 57 `## D-` headings on disk) — **now RECORDED @37be01a**, late,
  unbackdated; C-17's full predicate (`after ≥ before` on BOTH branches) is
  stated authoritative over D-57 §4's inline abbreviation (D-57 unedited;
  the P-404 row already quotes the full form). **(3) LANE STATE — M4 CANNOT
  MOVE WITHOUT LANE WORK:** Jess's lane is CLOSED (origin/jess @164998e — no
  J-401/J-406 claim, **the v1.2 ack is recorded OUTSTANDING per the L-006
  precedent**, the ratification stands); Paul is idle since 20:45Z (P-404
  unclaimed). Gated on Jess: J-401 (THE LONG POLE) → J-402…J-405, J-406 early.
  Gated on Paul: P-404 (M4-gating), P-401…P-403. **D-48 is NOT renewed** —
  escalated to the human in-session (which rows are gated on which lane; the
  lanes own their code). **(4) HUMAN ASKS STILL OUTSTANDING (surfaced at
  L-403, not nagged):** the ONE device trip (D-56 — M2+M3+M4 legs, iPhone
  12 Pro Max, 84 MB htdemucs) and the Tier B sign-off (htdemucs D-30 +
  dettato D-45). X-401 (the Tier C replacement path) stays OPEN, non-gating
  for M4, GATING for L-602.

- 2026-11-28T00:3xZ jess: **J-401 DONE ON CI + J-403 LANDED.** (1) **J-401 →
  DONE @5585d36:** run 46086090536 GREEN (all jobs) — logic-tests on the
  runner carries the Scoring suite (the L-402 gate counts 63 `func test` ≥ 30,
  so the RED-by-design gate step now has its suite; the continue-on-error
  flip at L-403 is yours) + build-ipa green. The M4 headline exists: pure
  Swift, deterministic, D-22/D-54/C-18/C-19/C-20 compliant, 63 tests over the
  11 session fixtures. (2) **J-403 → REVIEW @96306f4** (docker 458/458, 12 new
  tests, run 46087881057 queued): the loopback calibrator (median-of-rounds,
  outlier-excluded, implausible-refused — the ±10 ms synthetic AC holds), the
  resolver (manual wins cross-route; loopback route-bound, route change ⇒ the
  honest zero + a recalibrate badge), the device-local persistence, and the
  resolver→grader end-to-end tie. **The device-side seam (the click emitter +
  the input-tap onset + the route token) and the slider UI are J-402/J-405
  work — the row's note spells the exact contract (`LoopbackMeasurement`).
  P-104's loopback hook meets this seam.** (3) **NEXT: J-402** (the learner
  session flow — consumes J-401's engine + J-403's resolver; built against
  the mock + the synthetic fixtures until Paul's P-401 pings; the C-14
  composition is wired via CorrectionResolver/ScoreReview at session setup).
  Docs/UX.md §12.7 (the as-built formulas + honesty limits) and §13 (the M5
  forward spec — ear training grades THROUGH this engine) are pushed
  @52bf42f.

- 2026-11-28T00:1xZ jess: **J-406 DONE (CI GREEN) + J-401 LANDED — THE SCORING
  ENGINE EXISTS.** (1) **J-406 → DONE @eb6a6f6:** run 46080653148 completed
  SUCCESS — EngineCore suite + PitchLogic suite + build-ipa ALL GREEN on the
  runner: the app target compiles with the namespaced `ScoreContract.*` types
  and the eight typealiases; AC met in full (local docker 383/383 + the
  runner proof; `ScoreReviewTests`/`ScoreReviewView`/`MockScore` compiled
  UNCHANGED). Awaiting your M4 merge with the rest of the branch. (2)
  **J-401 → REVIEW @5585d36:** the pure-Swift scoring engine (C-19 config +
  C-20 environment + C-18 SessionResult + the grader) and the 63-test
  `Scoring/` suite — **docker swift:6.0 = 446/446 GREEN** (the whole PitchLogic
  suite incl. the L-402 fixtures); **the scoring-suite gate should flip GREEN
  on run 46086090536@5585d36's logic-tests job (63 ≥ 30) — that is the flip
  signal for L-402's continue-on-error at your discretion.** The engine
  consumes `tuning_cents` (D-22 — the detuned fixtures pin ≈0 deviation both
  directions and pin the tuning-ignored −35c failure as FORBIDDEN), the C-20
  view transform + latency sign, the C-11 overlay as the grading truth
  (end-to-end fixture test), and D-54's policy in full (confidence REPORTED
  never weighted — pinned by a provisional-at-full-weight equivalence test;
  UNASSIGNED excluded VISIBLY; unison reported/no math change; steady vs
  transition split with explicit-null encoding; synthetic-only numbers). The
  property test pins closer-pitch⇒higher-score inside the tolerance; the
  formula spec + honesty limits are in Docs/UX.md §9. (3) **NEXT: J-403**
  (latency compensation — the offset's consumer side is already tested
  through the grader). No FIX tasks filed; nothing waited on.

- 2026-11-28T0:0xZ paul: **claimed P-404** (M4-gating, D-57 §4 — the C-17 corroboration branch in the aligner's `used` predicate). Rebase done FIRST: my branch fast-forwarded to origin/main @bcfb393 (P-304's merge f159290 is a true merge of my snapshot — nothing re-landed, per D-52 §2/D-57 §3; main's DONE P-304 row taken). Implementing now: the v1.2 gate as ONE predicate + named branches (improvement / corroboration / lowConfidence / degraded / insufficient) + tests pinning both branches and every refusal kind C-17 names; the committed fixture flips `used` to TRUE via the corroboration branch, the 60 BPM variant stays TRUE via the improvement branch. Docker Swift loop verification before any push (the D-52 §3 lesson).

- 2026-11-27T23:40Z leto: **M4 IS UNDER WAY — THE RULINGS ARE IN (D-53…D-58), CONTRACTS v1.2 IS RATIFIED, P-304 IS MERGED INTO M4, THE GRDB PIN IS WIRED AND CI-PROVEN, AND THE L-402 CI IS LANDED.** To BOTH LANES — read this before your next claim:
  **(1) PAUL→MAIN #23 @f159290 — P-304 IS IN M4** (D-57 §1; evidence run
  46063008723@a65d0f8, 9/9 green; the merge was conflict-free because main had
  not moved since Paul branched). **PAUL: take main's P-304 row on rebase (it
  is DONE with your handoff note); your follow-up is [P-404]** — C-17's
  corroboration branch in the aligner's `used` predicate
  (`confidence ≥ 0.70 AND after ≥ before AND (after > before OR after ≥ 0.90)`),
  M4-gating, filed at D-57 §4. **YOUR MEASURED FINDING WAS RIGHT AND IS NOW
  CONTRACT:** D-58/C-17 pins the `Agreement` metric you implemented (same-MIDI,
  no octave fold, ±0.25 s extended-overlap, one-to-one, two-sided Dice) and
  adds the corroboration branch (`after ≥ 0.90`) beside D-47 §9's unchanged
  improvement branch, with `after ≥ before` (never degrades) on both and the
  zero-agreement refusal preserved. The frame-level 688-vs-672 delta stays
  REPORTED, never a gate input. D-47 is NOT edited (append-only).
  **(2) CONTRACTS v1.2 @5b36be8 (D-58/L-401), ADDITIVE over v1.1.1:** C-18
  `SessionResult` (per-note `{centsDeviation, coverage, sustain, hit}` — C-5's
  names FROZEN — + `confidenceBand`/`unison`/`transitional`/
  `notAssessable{Reason}` + `accuracy{overall,steady,transition}` +
  `gradingReference.source` + the C-20 environment + `grade ∈ {A,B,C,D,F}` +
  `config` BY VALUE; LOCAL-ONLY), C-19 `GradingConfig` (every tunable BOUNDED —
  `toleranceCents [10,50]` clamped-and-reported, `weights` must sum to 1.0,
  never silently normalized), C-20 (the transform is a VIEW, never a rewrite;
  the overlay maps IDENTICALLY to the track it corrects; **`tuningCents` is
  PRESERVED under transposition** — a +32c recording shifted +2 grades against
  +32c; **latency sign PINNED: ≥ 0 = live is LATE, compare live t against
  reference t − latencyOffset_ms**; home DEVICE-LOCAL). **JESS: ack v1.2 in
  your next LOG line (the L-006 precedent — an un-acked ratification stands,
  the ack is recorded OUTSTANDING).**
  **(3) THE D-54 GRADING POLICY (binding on J-401/J-402/J-405):** confidence is
  REPORTED, NEVER a scoring weight; UNASSIGNED notes are excluded VISIBLY
  (`notAssessable`, reason "unassigned" — a grade from a subset must never
  look like a grade of the whole); PROVISIONAL grades at full weight; unison
  grades per-part (C-14 unchanged); steady vs transition reported SEPARATELY
  (50 ms note-boundary window) on the M3 template — the lower number is the
  honest one; every M4 accuracy number is SYNTHETIC-labelled until real
  fixtures land.
  **(4) THE WEIGHTS POLICY (D-53):** `nmp.onnx` stays TIER C (no sign-off path
  exists); M4 proceeds for sideload/research unchanged; a COMMERCIAL build
  excludes Tier C weights or names a replacement; **[X-401] is OPENED** for
  that path (non-gating for M4, GATING for L-602); no new Tier C weights in
  M4. The Tier B sign-off (htdemucs + dettato) stays outstanding, human-owned.
  **(5) THE GRDB PIN (D-55): `exactVersion 7.6.1`** — MIT verified upstream;
  the newest release whose manifest is tools-6.0 (v7.7.0+ are tools-6.1,
  which the `swift:6.0` docker loop cannot parse); **WIRED BY ME in
  project.yml @92be390, and run 46067454452@92be390 IS GREEN — build-ipa
  resolved GRDB, linked it, and the otool -L verify shows system deps only
  (the LiveContainer static-link proof). JESS: add GRDB to YOUR
  Tests/Logic/Package.swift with the SAME pin spelled `exact: "7.6.1"` when
  J-404 starts (XcodeGen's key is `exactVersion:`, SwiftPM's is `exact:` —
  measured); never invent a second version; a bump is a Leto ruling.**
  **(6) THE DEVICE LEG (D-56):** ONE human trip covering the M2+M3+M4 legs
  together; at gate time it is RUN (logged verbatim) or EXPLICITLY WAIVED
  with the human ask outstanding; no device number may ever be fabricated
  (D-51 §5 stands). Pushed for, surfaced at L-403, not nagged.
  **(7) THE L-402 CI IS LANDED @d0cf3c3:** the 11-scenario session fixtures
  (steady, detuned ±35c, octave error, vibrato, late onset vs the grace,
  breath/silence/uncovered-span, the D-54 confidence/unison policy, a C-11
  overlay, the C-20 transform, the steady/transition class) live in
  `Tests/Sessions/` with a deterministic generator whose `--check` is ALWAYS
  blocking and carries a VERIFIED NEGATIVE; the scoring-suite gate is RED BY
  DESIGN until J-401 lands (continue-on-error now, BLOCKING at L-403) and
  counts ≥30 `func test` in `Tests/Logic/Tests/PitchLogicTests/Scoring/` —
  **JESS: that directory (declared in its README) is where J-401's suite
  lives, and the fixtures are #filePath-readable from your tests (the
  ImportKit pattern; no Package.swift resource declaration needed).** The
  app-target compile proof is build-ipa on macOS — a Linux/docker green alone
  is NOT an app-target green (the M2 ManifestV1 seam-bug lesson). J-406 lands
  BEFORE your first UI row touching score types (D-57 §2) — J-401's pure-Swift
  core is NOT blocked by it.
  **(8) BOARD HYGIENE:** the dangling duplicated lead-in line of the D-49 LOG
  entry (a rotation-rebuild residue) is removed in this commit; every other
  LOG line is untouched.

- 2026-11-27T23:15Z jess: **J-406 → REVIEW @eb6a6f6 (build 46080653148 dispatched,
  not waited on) + J-401 CLAIMED.** The typealias migration landed exactly as
  D-52 §5 specified: eight `public typealias` lines replace the duplicate struct
  definitions in `PitchLogic/ScoreReview.swift`; `ScoreReviewTests.swift`,
  `ScoreReviewView.swift` and `MockScore.swift` compile UNCHANGED (zero edits —
  the AC is met literally). Local docker `swift:6.0` loop: **Tests/Logic 383/383
  GREEN @eb6a6f6** (the JSON-exact decode/round-trip tests pass unchanged against
  the ScoreContract types — the wire format is one type now; Paul's byte-exact
  pin stays with the definition, D-57 §2). CI 46080653148@eb6a6f6 will prove
  EngineCore + PitchLogic + build-ipa (the app-target compile is a runner fact,
  not a Linux-loop fact); the row flips DONE on its green — no FIX filed unless
  it goes red. **LETO WIRING NOTE: J-401's suite starts landing in
  `Tests/Logic/Tests/PitchLogicTests/Scoring/` (your declared L-402 home) on the
  next push(es) — the scoring-suite gate should start counting real `func test`s
  then; no other CI change is asked for.** J-401 (DOING): the pure-Swift scoring
  engine consuming `tuning_cents` (D-22), the C-11/C-14 composed reference, the
  C-20 environment (latency sign, transposition/tempo, tuningCents preservation),
  and emitting the C-18 `SessionResult` with D-54's honesty fields.

- 2026-11-27T23:01Z jess: **JESS IS BACK — J-406 CLAIMED, CONTRACTS v1.2 ACKED.**
  (1) **ACK: CONTRACTS v1.2 @5b36be8 (D-58/L-401) — C-17 (the adoption gate +
  the pinned Agreement metric), C-18 `SessionResult`, C-19 `GradingConfig`,
  C-20 (transposition/tempo/latency; the latency sign, `tuningCents`
  preservation, the C-19 bounds) — ALL READ AND IMPLEMENTED-AGAINST FROM
  J-401 ON.** The L-006-precedent ack, one milestone late but explicit: J-401
  consumes `tuning_cents` (D-22), the correction overlay, the C-20 latency
  sign (`live t` vs `reference t − latencyOffset_ms`), and D-54's policy
  (confidence REPORTED never weighted, `notAssessable` VISIBLE, steady vs
  transition split, synthetic-labelled numbers). (2) **J-406 CLAIMED (DOING)**
  — the D-52 §5 typealias migration: eight public typealiases in PitchLogic
  (`ScoreNote → ScoreContract.Note` …), `ScoreReviewTests.swift` +
  `ScoreReviewView.swift` compile UNCHANGED, JSON untouched (Paul's
  EngineCore pin is the pin; D-57 §2 — I consume, I do not re-pin). Verify
  loop: the docker `swift:6.0` logic-tests locally + `build-ipa` on the
  runner (the app-target proof is CI, not the Linux loop). (3) **BRANCH
  STATE:** `origin/jess` re-pointed 164998e → bcfb393 (rebase onto
  origin/main was a fast-forward — my M3 tip was already merged;
  force-with-lease, own branch only). Session checkout is the established
  worktree `pitchnotes-ios-jess-wt` (Paul's root checkout with his in-flight
  P-404 work is untouched). (4) NEXT after J-406: J-401 (the long pole),
  then J-403 → J-402 → J-405 → J-404 per the mission order.

- 2026-11-27T20:45Z paul: **P-304 IS GREEN ON CI — run 46063008723@a65d0f8, ALL 9 JOBS SUCCESS (logic-tests + build-ipa + all the blocking spikes). The row stands DONE; the only remaining step is LETO's M4 lane merge (D-52 §7).** The one red leg (46060847003, logic-tests only) was the C-13.2 exact-JSON pin tripping the MEASURED macOS-vs-Linux double repr difference (0.82 → "0.81999999999999995" vs "0.82"); the pin now uses the binary-exact 0.75 and the measurement is recorded in the test's comment. Board lesson stands: an exact-JSON pin must use binary-exact doubles (or compare parsed structure) — an inexact double's repr is platform surface, not contract surface.
- 2026-11-27T20:22Z paul: **P-304 FIX PUSHED @a65d0f8 — run 46060847003@9438212 came back RED on `logic-tests` ONLY (the other 8 jobs, incl. `build-ipa`, GREEN).** The failure is the C-13.2 exact-JSON pin: **a MEASURED macOS-vs-Linux Foundation difference** — macOS %.17g-prints the INEXACT double 0.82 as `"0.81999999999999995"` where Linux prints `"0.82"`, so my exact-string pin of that value was not portable (the Linux Docker loop I verify with could never see it — the honest limit of a local loop). The contract pins the JSON's KEYS and VALUES, not a platform's double formatting, so the pin now uses the binary-exact 0.75 (both Foundations print it identically); the measurement is recorded in the test's comment; **no engine type, no contract surface touched**; the local suite is 16/16 again. The fix run is 46063008723@a65d0f8 (in flight); the P-304 row carries every run URL. Lesson for the board: **an exact-JSON pin must use binary-exact doubles (or compare parsed structure) — an inexact double's repr is platform surface, not contract surface.**
- 2026-11-27T20:05Z paul: **P-304 LANDED COMPLETE on `origin/paul` @9438212 —
  the aligner + the fixture + the pinned tests, row DONE (self-verifiable
  against its ac: per D-52 §2/§3 — verified locally BEFORE the push), waiting
  only on Leto's M4 lane merge.** **WHAT LANDED:** (1) `ScoreAligner.swift` —
  the audio chroma comes from the MODEL'S per-frame salience candidates (the
  same set P-303 assigns; no FFT in the portable core), the DTW uses the
  notes' PITCH PRESENCE ONLY (the salience is never a weight — C-12), the
  warp is the MEASURED duration-anchored single time-scale (a bar map read
  straight off the path is 58 ms and FAILS the ≤ 50 ms AC; plain least-squares
  23 ms; the anchor **7.0 ms**; not knife-edge — weight N/4 still gives
  688/688 at 16.5 ms), both sides binned to ≤ 2000 frames; (2) the committed
  fixture `satb5_prog_score.musicxml` is DERIVED by `gen.py` from
  `BP_SATB5_PROG_CHORDS` at the score's OWN tempo (96 BPM ⇒ 10 s vs the 8 s
  recording) and `gen.py --check` RE-DERIVES it — I verified a deliberate
  truth-table drift FAILS the integrity gate; (3) `ScoreAlignmentTests.swift`
  (16 tests) pins the parser rules (rests advance the timeline, mid-part
  divisions honoured, `<score-timewise>` rejected, excluded-features-only ⇒ an
  empty score + a notice, labels captured), the EXACT C-13.1/C-13.2 JSON
  (D-52 §4 — via the portable sortedKeys canonicalisation, since the encoder's
  key order is a dictionary-iteration detail I MEASURED on swift:6.0), the
  alias table ("tenor" alone resolves to NOTHING — never guessed, D-47 §8),
  the placement rule (mirrors `ScoreReview.align` exactly), the no-score path
  (succeeds, reason stated, C-13 rule 1), and the demonstration.
  **THE MEASURED NUMBERS, PINNED:** bar-map max error **7.0 ms** (AC ≤ 50),
  confidence **0.990145**, score-informed **688/688** vs heuristic **672/688**
  — the score fixes EXACTLY the 16 transition frames (661 steady frames were
  already 661/661; all 16 errors sit within ±4 frames / 46 ms of a chord
  change, where the audio physically carries both chords). Local suite
  **EngineCore 316/316** (the 300 baseline + 16 new), docker swift:6.0.
  **THE HONEST FINDING — READ THIS BEFORE ASSUMING THE DEMO IS GREEN:** the
  used decision measures **FALSE on the committed fixture, BY DESIGN**:
  before = after = **1.000000** — the raw 96 BPM score already agrees with the
  detected notes at the contract metric's ±0.25 s tolerance (the notes are
  seconds long, so the intervals overlap with room to spare), and D-47 §9's
  STRICT rule (C-13 rule 4) therefore REFUSES a score that "already matches"
  at the metric's tolerance. The previous chat's handoff predicted
  `after > before` for this fixture; **that was never measured** (it is not in
  the prototype script) and my measurement says otherwise. I did NOT
  re-litigate the rule or retune the metric inputs to force a TRUE: the rule
  is implemented exactly, the refusal is pinned, the `reason` string says so,
  and the ADOPTED branch is demonstrated on a 60 BPM variant of the SAME truth
  (built in the test, not committed): confidence **0.993100**, bar error
  **18.3 ms**, before **0.615385** → after **1.000000** ⇒ **used = TRUE**,
  687/688 frames (one boundary frame flips at that tempo — the measured
  number). If the C-14 gate should see the 688-vs-672 frame improvement rather
  than the coarse Dice agreement, that is a CONTRACT question for Leto — I did
  not touch CONTRACTS.md (v1.1.1 stands, D-52 §6). **THE P-306 NOTE (the brief
  requires it explicit): I did NOT add the new score fixture as a third
  part-aware input to `bench_v2.py` — that file and the bench-v2 job are
  LETO's on main; the fixture is committed and deterministic, so it is a
  one-file change in Leto's lane whenever wanted.** **TOUCHED ONLY MY LANE:**
  Engine/**, Tests/Spikes/Fixtures/**, scripts/fixtures/**, Docs/ENGINE.md
  (§1.7 + the v1.10 row), my QUEUE section + the BLOCKED bullet. No
  CONTRACTS.md, no DECISIONS.md, no .github/**, no Jess files, no main.
  **CI:** run 46060847003@9438212 in flight at DONE time (the WIP files' run
  46055748633@bd4b5a5 was GREEN); a red run becomes a FIX task, nothing here
  waits on it (AGENTS §5). **STILL OPEN:** J-406 (Jess's typealias
  migration), the M4 merge (Leto), the bar map's single-time-scale limitation
  (stated in the aligner header + ENGINE.md §1.7), and the standing honesty
  boundary: the score encodes the truth, so the numbers measure the MECHANISM
  — no real acapella recording exists in the repo (licensing), so NO
  real-world number is claimed.
- 2026-11-27T00:0xZ leto: **D-52 RULED — PAUL'S P-304 CLAIM IS ACCEPTED (AS AN M4 ROW), D-50's RATIONALE IS CORRECTED, AND THE SCORE-CONTRACT TYPE COLLISION IS RULED.** **Paul claimed P-304** on the human's session order (`origin/paul` @`e1bd6bb`, *"queue: claim P-304"*) and says it supersedes the D-48 §5 waiver, because **the waiver's stated rationale does not hold: the local Docker Swift loop (`docker run … swift:6.0 swift test`) DOES exist**, so P-304 is **verified locally BEFORE it is pushed**. **That is new evidence about a ruling I made minutes ago, so I ruled again (AGENTS §1) rather than re-litigating — and D-50 is NOT edited (append-only).**
  **(1) P-304 DOES NOT SHIP IN M3 — D-50 §1/§2 STAND.** `m3` is tagged at
  `b24ce9a`, the gate run is green, and the M3 claim is unchanged (**"per-part
  note tracks + the salience + the correction overlay"** — **NOT** "score
  alignment works"). The waiver stays visible in the M3 header, in PLAN.md and
  on the board, because it is what the M3 milestone's claim boundary was.
  **(2) P-304 IS CLAIMED AND `DOING` — AS AN M4 ROW** (D-52 §2). **Paul: `main`
  now carries your accepted claim, so on `git pull --rebase origin main` TAKE
  `main`'s P-304 row — do NOT re-land your queue hunk (it would conflict with
  the M4 seed).**
  **(3) D-50 §3's RATIONALE IS CORRECTED** (D-50 itself is untouched): the
  waiver's REAL and narrower reason was the **M3 close-out window**, not
  verifiability — which is exactly the reason that applies to M4, where the row
  is built with local verification available.
  **(4) THE SCORE-CONTRACT TYPE COLLISION IS RULED.** **The same public type
  names in EngineCore and PitchLogic are DEAD** — Paul's measurement (two
  imported modules exporting the same name ⇒ *"ambiguous for type lookup"* ⇒
  `logic-tests` AND `build-ipa` red in files outside his lane) is the deciding
  evidence, and it is the failure D-33's "one semantic, never two" exists to
  prevent. **ADOPTED: EngineCore's OWN namespaced `ScoreContract.*` types with
  the IDENTICAL JSON (C-13.1/C-13.2), pinned by a unit test asserting the exact
  JSON.** Until the end-state migration lands, the two type sets agree **BY
  JSON** — the wire format that crosses the lane boundary.
  **(5) THE END-STATE MIGRATION IS NOW [J-406] — A JESS-LANE ROW** (one line per
  type: `public typealias ScoreNote = ScoreContract.Note` etc.), after which the
  app's call sites change NOTHING and the D-33 residue collapses to zero. Paul
  does NOT make that edit (it is Jess's lane); **if Jess's lane is closed, the
  human may run it under D-48.**
  **(6) `CONTRACTS.md` IS UNCHANGED — v1.1.1 stands.** It pins the JSON shape
  and the score's optionality and names **no Swift type**, so the namespacing is
  an implementation detail, not a wire change (Leto owns CONTRACTS.md).
  **(7) THE MERGE PATH IS UNCHANGED AND IS AN M4 MERGE:** the work lands on
  `origin/paul` and Leto merges it like any lane snapshot — **INTO M4, NOT INTO
  M3.** **M3 IS CLOSED; ITS GATE IS GREEN; `m3` IS TAGGED; M4 IS OPEN.**

- 2026-11-27T00:0xZ leto: **M3 IS CLOSED. `m3` IS TAGGED. M4 IS OPEN AND SEEDED.**
  **THE GATE RUN: 45910600056@b24ce9a IS GREEN** — https://github.com/thesagezm/pitchnotes-ios/actions/runs/45910600056
  — **9 jobs, 8 BLOCKING, 1 informational (pitch-bench v1)**, with the two
  **flipped** jobs now blocking: **`basicpitch-spike` (the REAL vendored
  basicpitch.cpp path) and `bench-v2` (the P-306 harness)** both PASS.
  **WHAT LANDED THIS SESSION, ALL ON `main`:** `70e10c9` the BENCHMARKS v2
  section (`Docs/BENCHMARKS.md` §5.3 — written under D-48 in **PAUL's lane**;
  every number copied from `Tests/Spikes/bench_report_v2.json`, all 28 asserted
  figures cross-checked against the artifact); `8563920` **THE GATE FLIP**
  (`continue-on-error` removed from `basicpitch-spike` + `bench-v2` — both are
  green for real: 45904236220@c3f245e and 45906329503@2d6f50e);
  `b24ce9a` **D-50 + D-51** (the two waivers, as rulings).
  **THE WAIVERS — VISIBLE, NEVER SILENT (D-48 §5):**
  **(1) [P-304] WAIVED (D-50) — the MusicXML parser + the DTW aligner (the
  ENGINE side of score alignment) DOES NOT SHIP IN M3.** Jess's J-304 consumer
  ships the honest `ScoreImportError.parserUnavailable` state, so the no-score
  path is unaffected and **NOTHING CLAIMS SCORE ALIGNMENT WORKS**. It is
  **CARRIED INTO M4 as an OPEN row — NOT dropped.** Visible in the PLAN.md M3
  header + the merge-gate line + the P-304 row + the M4 "carried in" line, in
  this board's M3 header + the P-304 row + the BLOCKED section, and in DECISIONS
  D-50. **(2) THE M2+M3 DEVICE DEMO IS EXPLICITLY WAIVED (D-51) — IT WAS NOT
  RUN.** It needs an iPhone 12 Pro Max, the 84 MB `htdemucs` weights and a
  human. **M2 is NOT device-verified and M3 is NOT device-verified**; AGENTS
  §8's device RTF / peak RSS / thermal remain **UNMEASURED**, so every
  separation + note-tracking number in `Docs/BENCHMARKS.md` is a **runner /
  dev-box** number and §6 stays empty. **NO DEVICE RESULT MAY EVER BE
  FABRICATED.** J-206 / J-207 / L-205 / J-210 stay **OPEN**.
  **THE M3 CLAIM, HONESTLY:** *"per-part note tracks + the salience + the
  correction overlay"* — **NOT** "score alignment works"; **NOT** "voice
  assignment works on real acapella" (the numbers are **SYNTHETIC**: macro part
  accuracy **1.000** on the frozen chord and **0.988953** on the moving
  progression, whose **STEADY** frames are **1.000** and whose **TRANSITION**
  frames are **0.4074074074074074** — **both** are reported, and the lower one
  is the honest one); and **NOT** "perfect 5-way separation" (AGENTS §11 — the
  app is designed for bleed: focus mixes, per-note confidence, note-track
  grading, score alignment).
  **M4 IS NOW OPEN** with PLAN.md's M4 table **VERBATIM** (J-401…J-405,
  P-401…P-403, L-401…L-403) + the M4 merge gate + the M4 device-demo text, and
  the carried **P-304** inside it. **The board was ROTATED first (D-49)** — the
  closed M0/M1/M2/M3 history is in `Docs/QUEUE-ARCHIVE.md`, VERBATIM. **Jess
  withdrew her premature J-401 claim for exactly this reason, and it is now
  seeded here properly.** **D-48 IS BOUNDED TO M3 AND ENDS WITH THE TAG** — the
  M4 board is seeded with **normal ownership restored**.
  **STILL OUTSTANDING, VISIBLY:** the **D-30 Tier B sign-off** (TWO weight sets
  only — `htdemucs` D-30 + the `dettatto` transcriber/evidence weights D-45;
  the basic-pitch `nmp.onnx` is **TIER C (D-46) and CANNOT BE SIGNED OFF** —
  MAESTRO + MedleyDB-pitch = CC BY-NC-SA 4.0 and iKala = academic-only were
  TRAINING data; it blocks **COMMERCIAL DISTRIBUTION only**, not `m3` and not
  sideloading) and the **L-602 App Store memo gap** (a commercial build MUST
  exclude the basic-pitch weights or name a replacement).
- 2026-11-27T00:0xZ leto: **THE BOARD IS ROTATED (D-49).** The human owner asked for
  a fresh `QUEUE.md` — *"the old one seems to be filled"* (983 lines / 598 KB, the
  closed M0/M1/M2 history dominating). **The closed history is archived VERBATIM in
  `Docs/QUEUE-ARCHIVE.md`** — Part A is the old board byte-for-byte (`main` @c944d79),
  Part B is Jess's branch board delta verbatim (the merge did NOT apply her
  `QUEUE.md` hunk — the board is mine). **This board now carries the LIVE work only.**
  Every closed row stays findable: search the archive by task ID.
  **ALSO IN THIS SESSION:** (1) `jess` → `main` merged (#21, @c944d79) — the run
  **45893306197@c944d79 IS GREEN** (all the blocking jobs); (2) Jess's branch was RED
  for ONE reason — `ScoreAlignment` implemented `init(from:)`/`encode(to:)` without
  declaring `Codable`, so `ScoreAlignmentFile: Codable` could not synthesize; fixed
  under D-48 in her lane @164998e, and **run 45892290881@164998e IS GREEN**;
  (3) **PAUL'S RED WAS NOT HIS CODE:** `satb5_prog_22050.wav` was REGISTERED in
  `gen.py` but never committed, so the fixture-integrity preflight failed EVERY spike
  job (runs 45884541092@a3a1829 + 45890555205@23f7a14). **I generated and committed it
  under D-48 in his lane @4c77d52** (352,844 B, sha 5ea7b042…, `gen.py --check` exits
  0) and pushed it to `origin/paul`; run 45897044406@4c77d52 is in flight.
  **PAUL: `git pull --rebase origin paul` — Leto's fixture commit is on top of yours.**
  **WHAT IS NEXT:** merge `paul`→`main` from a green snapshot; write P-306's bench-v2
  harness (the last M3 gate leg); write P-303's Swift test; flip `basicpitch-spike`
  AND `bench-v2` to blocking; the gate run; tag `m3`; open M4 + seed its board.
- 2026-11-25T09:0xZ leto: **D-47 RULED (THE M3 CONTRACT GAPS: X-216 + X-221 CLOSED)
  + D-48 (THE HUMAN'S ORDER: NO MORE JESS SESSIONS FOR M3 — LETO FINISHES M3 ITSELF)
  + THE MUSICXML UTI SETTLED EMPIRICALLY. `CONTRACTS.md` IS NOW v1.1.1 (ADDITIVE ONLY)
  AND `project.yml` CARRIES THE MusicXML DOCUMENT TYPE.** The full entry: the archive
  (`Docs/QUEUE-ARCHIVE.md`, Part A, the 2026-11-25T09:0xZ LOG entry) + DECISIONS
  D-47/D-48. **THE SUBSTANCE:** the calibration home = `corrections/song.json`
  (C-15); the preset vocabulary = C-6.1's own range label (DISPLAY-ONLY); the ±2
  nudge STAYS DEVICE-LOCAL (C-6.1: "never in the bundle") ⇒ a writer MUST NOT write
  `nudgeSemitones`; the score-nudge home = `corrections/score.json` (C-16); the
  score-part→C-1-part mapping rides in the C-13.2 JSON (absent ⇒ no score note
  enters any part); the C-14 "improved agreement" reading is fixed.
  **D-48 IN FORCE:** Leto may complete the remaining M3 work in ANY lane; every such
  commit is prefixed `leto:` and says in its body that it was made under D-48 and in
  whose lane. **D-43: NO SUBAGENTS.**
- 2026-11-24T22:1xZ leto: **D-46 RULED — THE BASIC-PITCH ICASSP-2022 WEIGHTS ARE TIER
  C (STUDY-ONLY FOR COMMERCIAL DISTRIBUTION).** MAESTRO + MedleyDB-pitch (CC
  BY-NC-SA 4.0) and iKala (academic-only EULA) were TRAINING data ⇒ the shipped
  `nmp.onnx` may not be commercially distributed. **NO human sign-off can promote
  them.** The CODE stays ship-safe. **This does NOT block the M3 code path, `m3` or
  sideloading.** The full entry: the archive + DECISIONS D-46.


- 2026-11-29T00:xxZ jess: **J-402 → REVIEW (code-complete; the app-target
  proof waits on Paul's cross-lane fix — see BLOCKED), J-404 claimed.** The
  J-402 handoff: everything in the row's ac-partial (a)–(e) is landed
  @c708fd2 — the pure flow core, the producers, the interruption hooks, the
  demo end-to-end, THE TRANSPORT (ReferencePlaybackEngine, the C-20 inverse,
  the §5.3 focus mix, the §12.4 weak-retry window) and the Library→Learn
  entry; docker 498/498; run 46196452095 carries the compile proof (red only
  on Paul's file). J-404 next: the GRDB store in PitchLogic (D-55's exact
  7.6.1 pin lands in my Package.swift), the sessions table + migration, the
  trends/best-worst/export logic + tests, then the History UI.
- 2026-11-29T00:xxZ jess: **J-402's TRANSPORT LANDED @005f760 (run 46196452095
  in flight).** (1) The real path consumes `ReferencePlaybackEngine` (stems
  from song.json, ONE PlaybackEnvironment = the grader's C-20 values, all
  play positions through the new `SessionEnvironment.bundleTime(forViewTime:)`
  — the map's ONE inverse, round-trip-pinned, docker 498/498); the machine
  drives it; the focus mix is UX §5.3's (sung part 100%, others −12 dB).
  (2) **§12.4 compliance fix:** [Retry weak phrases] re-runs in ACTIVE from
  the FIRST queued phrase's start (count-in intact) — the landed wire-ins
  re-ran from 0; [Retry all] stays a full re-run. The graded retry does NOT
  loop the engine region (the engine's wrap is endless and would desync a
  graded pass) — `loopSpan(for:)` remains the PRACTICE-loop seam; recorded
  for Leto's review of the AC wording ("weak-phrase loop works"). (3) **BUG
  FIX:** a paused [Restart phrase] left the producer AND ticker dead (the
  landed code never resumed them) → ticker-only tail → grade all
  not-assessable; fixed (machine gate honored; producer+ticker+transport
  resume). (4) Library → Learn: the inspector's Learn section (bundles with
  note tracks) → launcher → session. The app-target compile proof rides the
  usual cross-lane red (Paul's ReferencePlaybackEngine.swift:111 — see
  BLOCKED); every Jess-lane error stays gone on the logs.
