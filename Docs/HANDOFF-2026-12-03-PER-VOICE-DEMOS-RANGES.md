# HANDOFF — the human's THIRD list: the per-voice split, the ranges, the demos (Leto, 2026-12-03)

**You are Leto.** Continue the human's third issue list in this chat. The
human moved to a NEW chat mid-work. Start by reading this file, then
`QUEUE.md`'s Leto section + the LOG top, then `git log`.

---

## 0. THE STANDING RULES (UNCHANGED)

- **NO SUBAGENTS. NO DELEGATION.** Every read, every line of code is YOUR work.
- **Work ONLY in `/home/sagestation/code/pitchnotes-ios-main-wt`** (branch
  `main`). NEVER in Paul's worktree or Jess's. Do not touch the stale `leto`
  worktree.
- **D-63 EXTENDS D-62's lane deviation** to the human's third list: L-620
  (the per-voice split), L-621 (the ranges + calibration), L-622 (the demos)
  — plus the master verification checklist. Paul-lane (`Engine/**`) and
  Jess-lane (`App/**`, `Tests/Logic/**`) files may be edited **for these
  items only**. Everything else in D-62 survives: the branch rule, one push
  per logical fix, never push a known-red tree, CONTRACTS.md is not
  renegotiated (an additive change needs its own ruling), the D-46/D-53 Tier C
  rail and the D-51 §5 no-fabrication rail are UNAFFECTED.
- **THE LOCAL DOCKER LOOP:**
  `docker run --rm -m 4g -v "$PWD":/w -w /w/Engine swift:6.1 swift test --scratch-path /tmp/enginebuild -j 1`
  (`-m 4g` and `-j 1` are REQUIRED on this 7.6 GB host.) The full
  `Tests/Logic` package's GRDB clone keeps dying on network resets ⇒ the full
  PitchLogic suite stays **CI-only**. For PitchLogic-only work use the scratch
  package (recipe in §5).
- **THE SAME IMAGE COMPILES C++** — use it for `vendor/**` and the app
  target's C++ (a C++17/C++20 mismatch is EXACTLY what made L-613's first run
  red):
  `docker run --rm -m 4g -v "$PWD":/w -w /w swift:6.1 bash -lc 'clang++ -std=gnu++17 -fsyntax-only -I vendor/demucs.cpp/third_party/eigen -I vendor/basicpitch/src vendor/basicpitch/src/midi_notes.cpp'`
  (run it for gnu++17 AND gnu++20).
- **THE QUEUE.md LOG is rebuilt PROGRAMMATICALLY** — `/tmp/queue_log.py` (row
  by exact id + LOG insert) and `/tmp/add_rows.py` (new rows into the Leto
  section). **/tmp MAY BE WIPED — recreate them.**
- Commit + push after every commit. Docs-only pushes fire no CI. Fire-and-
  continue: never wait on CI. One main push per gate attempt.

---

## 1. WHAT THE HUMAN ASKED (this list, verbatim)

1. "remove the demos once you configure something"
2. "when am i supposed to see the vocal ranges and calibration??"
3. "for the track i import cause everything is being taken as vocals and is not
   being seperated based on the voice e.g T11"

**PLUS (from the previous list, still owed as a deliverable):** the master
verification checklist ⇒ **DONE — `Docs/VERIFICATION-CHECKLIST.md` is written
and pushed.** The next chat should read it once and correct anything the
device trip proves wrong.

---

## 2. THE STATE (read `git log` to confirm, but this is the truth)

| Row | Item | State |
|---|---|---|
| L-619 | #10 the graded-session interface | **DONE — GREEN 9/9 (47130137396@85fa172)** |
| — | the master verification checklist | **DONE — `Docs/VERIFICATION-CHECKLIST.md`** |
| L-622 | #1 the demos | **the app-side change is written and PUSHED (@da4a1c7); the CI compile proof is the pending run** |
| L-621 | #2 the ranges + calibration | **the app-side change is written and PUSHED (@da4a1c7); the CI compile proof is the pending run** |
| L-620 | #3 the per-voice split | **DOING — the pure engine rules are landed; the WIRING is not** |

**THE PREVIOUS LIST IS DONE: all ten of the human's first ten items are
landed and GREEN 9/9** (L-601, L-611…L-619). The most recent green run is
**47130137396@85fa172 (L-619, GREEN 9/9)**.

### 2.1 A CI ARTIFACT YOU MUST NOT RE-DIAGNOSE

L-619's FIRST attempt at @85fa172 read RED with **eight of nine jobs green**
and `Logic tests` **cancelled** at 15m02s. The check-run annotation says it
plainly: **"The job was not acquired by Runner of type hosted even after
multiple attempts"** + the macOS arm64 capacity notice. **It was a GitHub
runner-capacity artifact, NOT a code failure.** `gh run rerun 47130137396
--failed` on the SAME SHA went GREEN 9/9 with no code change. **If a
`logic-tests` job is CANCELLED (not FAILED) with the other jobs green, re-run
it — do not debug the code.**

---

## 3. WHAT LANDED IN THIS SESSION (all pushed; verify with `git log`)

### 3.1 L-619 — the scrolling note highway + the live pitch trace (DONE, green)

- NEW `Tests/Logic/Sources/PitchLogic/SessionHighway.swift` — the PURE rules
  (the transformed view axis, the D-22 tuning offset, the trace's states, the
  gap rule, the breath gate, the latency-corrected time, the scroll anchor,
  the cents window).
- NEW `App/Sources/Features/Learn/SessionHighwayView.swift` — the Canvas (the
  grid, the bars coloured by the session's marker classes, the live trace
  dashed when low-confidence and broken at every gap, the playhead, the
  legend).
- `LearnSessionModel` publishes `highwayNotes` / `highwayTrace` /
  `highwayPlayhead_s`; the trail is a ROLLING 8 s buffer (the full history
  stays in `liveFrames` for the grader); `traceConfig` is CACHED.
- `SessionView` shows the highway in READY / COUNT-IN / ACTIVE / PAUSED, above
  the markers row (the markers row stays — the accessible text list).
- 20/20 pure-rule tests green in the local Docker scratch loop.

### 3.2 L-622 — the demos go away once the library is real (PUSHED @da4a1c7)

- `RootTabView` now OWNS the `LibraryModel` (one model, one disk scan) and
  passes it to `LibraryView` (`@ObservedObject`) and `LearnView`.
- `LearnView`: the "Start a graded session (demo)" button is a **first-run**
  affordance — it is shown ONLY while `libraryModel.songs.isEmpty`; once a
  real song exists it is replaced by a line pointing at the real path.
- `BundleInspectorView`: a REAL song's inspector carries **no demo entries** —
  "Piano roll (demo mock tracks)" and "Score & alignment (demo mock tracks)"
  are REMOVED, and the **UltraStar export never falls back to the synthetic
  demo tracks** for a real song (when the bundle has no notes it says so).

### 3.3 L-621 — the vocal ranges are visible (PUSHED @da4a1c7)

- `LearnView` gained a **"Vocal ranges"** card: every voice part's contract
  range (`PartRangeChips.all` — the same table the tuner draws and the
  assignment engine scores against) + a line naming where the per-song
  calibration lives.
- The inspector's entry is renamed **"Piano roll & vocal ranges"** and its
  accessibility hint names the range calibration.

### 3.4 L-620 — the per-voice split: THE PURE RULES (PUSHED @da4a1c7)

- **NEW `Engine/Sources/EngineCore/Transcription/VoiceTrackAssembly.swift`** —
  portable, Foundation-only:
  - `VoiceSetPreset`: `.mixed` (today's one-track shape) / `.barbershopQuartet`
    (T1, T2, Baritone, Bass) / `.barbershopQuintet` (T1, T2, Baritenor,
    Baritone, Bass), with `parts`, `isPerVoice`, `displayName`, `explanation`.
  - `VoiceTrackAssembly.tracks(salience:frameCount:parts:duration:)` — the
    PURE bridge from the model's posterior to the contract's per-part
    NoteTracks (table → `VoiceAssignmentEngine.assign` → the D-41 4.0 s
    phrase grid → `buildTracks`). **Every asked-for part gets a track** — an
    EMPTY one when the voice never sang (the absence is data).
  - `VoiceTrackAssembly.meanConfidence(of:)`.
- **PROVEN LOCALLY: the whole EngineCore suite is GREEN — 359 tests / 0
  failures** in the Docker `swift:6.1` loop (so the new file compiles and
  nothing broke).
- **The new file is NOT WIRED TO ANYTHING YET** — nothing calls
  `VoiceTrackAssembly.tracks`.

---

## 4. THE ROOT CAUSE OF #3 (READ — DO NOT RE-DIAGNOSE)

**THE HUMAN'S THIRD ISSUE IS A WIRING GAP, NOT A RESEARCH GAP.**

- The basic-pitch bridge **already returns the model's MULTI-F0 POSTERIOR**
  (`PitchnotesBasicPitchResult.salience` — `frame_count × 88` bins, the
  per-frame pitch posterior) — see `Engine/Transcription/BasicPitchBridge.h`.
- P-303's voice assignment **already exists and is measured**:
  `VoiceAssignmentEngine.assign(table:parts:)` →
  `buildTracks(from:spans:)` → the contract's per-part NoteTracks.
  **MEASURED: macro part accuracy 1.000 (frozen SATB fixture) and 0.989
  (moving one) — `Docs/BENCHMARKS.md` §5.3**; the configuration is pinned
  against the Python mirror by `VoiceAssignmentTests`.
- **BUT `Engine/Transcription/BasicPitchTranscriber.swift`'s `runBridge`
  READS ONLY THE DECODED NOTE EVENTS** — the `salience` array is DISCARDED on
  the floor — and the orchestrator writes ONE flat track ⇒ every imported song
  is "VOCALS" and no voice ever exists.
- The voice-set choice is the USER's (D-63 §3): the number of voices cannot be
  read reliably off a mix, and a WRONG voice is worse than no voice.

---

## 5. THE ORDER TO WORK IN

1. **READ THE PENDING CI RUN** for `da4a1c7` (L-621 + L-622's app-side
   change). If it is green → mark L-621/L-622 DONE on the board (row + LOG,
   programmatically) and push. If it is red → read the error; the app-target
   compile is the only thing Linux cannot prove.
2. **L-620 — THE PER-VOICE SPLIT.** The work, in order:
   1. **Capture the posterior** in `BasicPitchTranscriber.runBridge` (the
      bridge already returns it) → build the `PitchSalienceTable`.
   2. **The import seam**: `ImportOrchestrator` needs a voice-track seam and
      the per-voice parts must ENTER `parts[]` (they replace the VOCALS part
      when a voice set is chosen — one vocals lane plus four voice lanes
      would double the audio). The existing per-part seam
      (`NoteTrackProduction`) stays for the mixed path.
   3. **THE STEM QUESTION — THE OPEN DECISION.** A manifest part REQUIRES a
      stem file (C-1 + the V-rules), so a per-voice part needs per-voice
      audio. Two candidate shapes: **(a) a pitch-tracked isolation** (a
      best-effort separation with audible bleed) and **(b) a GUIDE stem**
      (the mix gated to one voice's notes — NOT a separation). EITHER WAY the
      UI must say which one the human is hearing, and NEITHER may be called
      "an isolated voice" (D-63 §4). If you implement (a), it must be
      PORTABLE (Foundation-only, in EngineCore) and TESTED in the local
      Docker loop — e.g. two synthetic voices a fifth apart, asserting that
      each extracted stem carries its own fundamental and attenuates the
      other.
   4. **The UI**: the import setup sheet's VOICE-SET picker (a picker, not a
      toggle — the choice is one of three) + the done screen's honest report
      ("assigned T1, T2, Baritone, Bass — 184 / 121 / 96 / 77 notes; the
      split is a best guess — check it on the piano roll").
   5. **Tests**: EngineCore tests for the new pure rules + the isolation;
      PitchLogic tests for the settings' persistence (the full PitchLogic
      suite is CI-only — use the scratch package).
   6. **One push per logical fix**; fire-and-continue; never wait on CI.
3. **The scratch package recipe** (for PitchLogic-only work — the full
   package's GRDB clone dies on network resets):
   ```
   mkdir -p /tmp/hwy/Sources/PitchLogic /tmp/hwy/Tests/PitchLogicTests
   cp -r Tests/Logic/Sources/PitchLogic/. /tmp/hwy/Sources/PitchLogic/
   rm -f /tmp/hwy/Sources/PitchLogic/History/SessionHistoryStore.swift
   rm -f /tmp/hwy/Sources/PitchLogic/History/SessionHistoryAnalysis.swift
   cp Tests/Logic/Tests/PitchLogicTests/<YourTests>.swift /tmp/hwy/Tests/PitchLogicTests/
   # /tmp/hwy/Package.swift: name PitchLogicScratch, .package(path: "/w/Engine"),
   #   target PitchLogic (path "Sources/PitchLogic"), test target PitchLogicTests
   docker run --rm -m 4g -v "$PWD":/w -v /tmp/hwy:/s -w /s swift:6.1 \
     swift test --scratch-path /tmp/sbuild -j 1 --filter <YourSuite>
   ```
   (**BOTH** `History/` files must be excluded: `SessionHistoryAnalysis`
   depends on the GRDB-only `SessionHistoryEntry`.)
4. **The final answer to the human** must carry: the FILE ask (MP3/FLAC/WAV/
   M4A via Finder → On My iPhone → PitchNotes, then the document picker), the
   WEIGHTS ask (`htdemucs` ~84 MB Tier B; `nmp.onnx` ~2 MB **TIER C —
   study/sideload only, never "clean", X-401 open**), the honest "is that
   Smule-shaped?" answer (**NO** — it is a single-part scrolling note highway
   with the live pitch trace), and **NOTHING IS DEVICE-VERIFIED**.

---

## 6. THE FACTS YOU MAY RELY ON

- The import pre-flight MUST measure the app's own container (L-601).
- D-8's channel policy: voice stems MONO, INSTRUMENTAL STEREO. D-9: two-stem
  separation ALWAYS runs; a near-silent instrumental ⇒ `hasInstrumental ==
  false` and no `stems/INSTRUMENTAL.m4a` (V15 ⇔ no INSTRUMENTAL entry in
  `parts[]`). The L-611 bypass is the OTHER route to the same shape.
- C-8's progress bands: decode [0, 0.05], separate [0.05, 0.90], assemble
  [0.90, 1.0]. The progress is GLOBAL and MONOTONIC.
- C-2.2: a bundle is complete IFF it carries a parseable `song.json`; the
  publish is ATOMIC (staging → rename); a cancelled import leaves NO partial
  bundle and NO residue.
- C-1's Part raw values are STABLE FOREVER; only ADDITIVE cases are allowed
  (each addition is a contract change needing a DECISIONS ruling). C-1 has
  TWO orderings: the NUMERIC `sortOrder` (DISPLAY order) and the VOICE RANK
  prose.
- The app's bundle root: `Application Support/PitchNotes/Bundles`.
- `Models/manifest.json` carries `htdemucs` (Tier B) and `basic-pitch`
  (TIER C) with their SHA256 trust anchors; the weights are NEVER in git.
- M4 is CLOSED (`m4` tagged). M5 is OPEN with L-501 DONE (D-59/D-60/D-61) and
  L-502…L-504 still TODO. The ONE device trip (D-56) and the Tier B sign-off
  are still outstanding human asks.

---

*Affects: QUEUE.md rows L-619…L-622, DECISIONS.md D-62/D-63,
`Docs/HANDOFF-2026-12-03-PER-VOICE-DEMOS-RANGES.md`,
`Docs/VERIFICATION-CHECKLIST.md`.*
