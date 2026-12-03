# HANDOFF — the human's 10-item list (Leto, 2026-12-02, FIFTH REWRITE — 9 of 10 landed; #4's CI proof was RED, the root cause is FIXED)

**You are Leto.** Continue the human's 10-item list in this chat. The human is
moving to a NEW chat — start by reading this file, then `QUEUE.md`'s Leto
section + the LOG top, then `git log`.

---

## 0. THE STANDING RULES (UNCHANGED — they outrank this file)

- **NO SUBAGENTS. NO DELEGATION TO SUB-CHATS.** Every read, every search,
  every line of code is YOUR work, in your tools. No `Agent` calls, no helper
  sessions, no background explorers.
- **Work ONLY in `/home/sagestation/code/pitchnotes-ios-main-wt`** (the `main`
  worktree, currently on branch `main`). **NEVER write into Paul's worktree**
  (`/home/sagestation/code/pitchnotes-ios`) **or Jess's**
  (`/home/sagestation/code/pitchnotes-ios-jess-wt`). Do not touch the stale
  `leto` worktree (`/home/sagestation/code/pitchnotes-ios-leto-wt`, at 7b74368)
  either — it is far behind `main`.
- **THE HUMAN ORDERED LETO TO DO EVERYTHING HIMSELF** ("THE OTHER TWO PAUL AND
  JESS ARE DONE... SO DO EVERYTHING YOURSELF"), and then "Solve these issues
  yourself before we continue with m5". This IS the written authorization for
  the lane deviation: Paul/Jess's code is yours to edit for these ten items.
  **IT IS RECORDED AS `D-62` in DECISIONS.md** (the scope, the worktree rule,
  and what does NOT move: CONTRACTS, the M5 lane rows, the Tier C rail, the
  no-fabrication rail, the no-subagents rule).
- **THE LOCAL DOCKER LOOP EXISTS AND WORKS** (this is NEW and it matters):
  there is no local Swift toolchain, BUT the `swift:6.1` IMAGE is on this
  machine, so the Linux EngineCore job runs locally:
  ```
  cd /home/sagestation/code/pitchnotes-ios-main-wt
  docker run --rm -m 4g -v "$PWD":/w -w /w/Engine swift:6.1 swift test --scratch-path /tmp/enginebuild -j 1
  ```
  (`-m 4g` and `-j 1` are REQUIRED on this 7.6 GB host — the parallel build
  dies with a bare `error: fatalError` that HIDES the real compile error; add
  `--filter <Suite>` to narrow.) It caught a REAL compile error before an
  earlier push. **The full `Tests/Logic` package needs GRDB, whose clone
  keeps dying on network resets — re-confirmed AGAIN this session (`curl 56
  Recv failure`) ⇒ the full PitchLogic suite stays CI-only.** For PitchLogic
  changes that do NOT need GRDB, build a scratch package in /tmp with
  `.package(path: "/w/Engine")` (or with NO dependency at all when the new
  file only needs Foundation) and copy the changed files in — that is how the
  17 L-618 progress tests were run locally (17/17 green).
- **THE SAME IMAGE COMPILES C++ — AND YOU MUST USE IT FOR `vendor/**` AND THE
  APP TARGET'S C++ (this is the lesson of #4's RED, and it is NEW).** The
  Swift loop CANNOT see a C++ error, and the basicpitch-spike compiles the
  vendored file at `-std=c++20` while the app target compiles it at
  `gnu++17` ⇒ a vendored file both builds touch MUST compile under BOTH, and
  ONLY a local `clang++` run proves it:
  ```
  docker run --rm -m 4g -v "$PWD":/w -w /w swift:6.1 bash -lc '
    clang++ -std=gnu++17 -fsyntax-only \
      -I vendor/demucs.cpp/third_party/eigen -I vendor/basicpitch/src \
      vendor/basicpitch/src/midi_notes.cpp'
  ```
  Run it for `gnu++17` AND `gnu++20`.
- **D-51 §5: no device number may ever be fabricated.** M2/M3/M4 are NOT
  device-verified. Every benchmark number is RUNNER/dev-box labelled.
- **D-46 / D-53: the basic-pitch `nmp.onnx` weights are TIER C** (MAESTRO +
  MedleyDB-pitch = CC BY-NC-SA 4.0 were training data). Never call them
  "clean"; no sign-off promotes them. Sideloading/study is allowed; a
  COMMERCIAL build must exclude or replace them (X-401 is the open file).
- **Commit and push after every commit.** Docs-only pushes fire no CI
  (`paths-ignore: Docs/**`, `**/*.md`). **The QUEUE.md LOG is rebuilt
  PROGRAMMATICALLY, never hand-spliced** — the script used this session is
  `/tmp/queue_log.py` (it replaces the row by EXACT id and inserts the LOG
  block under the LOG header, then verifies newest-first + no duplicate
  lead-in). Fire-and-continue: never wait on CI; check pending runs at natural
  checkpoints only. **One main push per gate attempt.**
- The basic-pitch CODE stays Apache-2.0/MIT. No copyleft. No network at
  runtime beyond the one-time model download.

---

## 1. WHAT THE HUMAN ASKED (verbatim, all ten)

1. "I cant import a new file/song it says storage full though i have free
   space - i want to test this right now fix , build and then continue with
   the rest"
2. "Some songs have no instruments at all, they are pure acapella - that
   instrument remover should allow an option to bypass it - it should be
   optional"
3. "That thermal throtling or regulator should also be optional"
4. "Ensure pipeline for the notetracker is working"
5. "when i tap on an imported song, bundle inspector, listen(mixer)... then
   play button, the seeker/slider moves up to 10 seconds then starts
   restarts/looping... the song continues playing but the seeker does not
   move well"
6. "In the mixer make sure the S and M... do what they are supposed to... and
   are able to change well based on what is pressed"
7. "The Instrument and vocals sliders work well, but the default state is
   misleading it shows the vocals at -2db but they are normally loud... once
   i start moving the slider it works correctly"
8. "There are soo many demos all over... i want you to start seeing real
   things start removing demos and start asking for the files so that things
   progress coorrectly"
9. "I want progresss indicators for everything that is not a toggle... a
   proces that takes some time should show the progress indicator whether
   download, import, processing etc"
10. "I dont know whats happening with that graded session(demo) but the
    interface does not look like smule or simply sing is that the plan??"

PLUS: **"Give me a master list of all features am supposed to verify work
before we continue"** — DELIVER THIS. It is still outstanding. Put it in the
final answer to the human AND in `Docs/VERIFICATION-CHECKLIST.md`.

---

## 2. THE STATE (read `git log` to confirm, but this is the truth)

| Item | Row | State |
|---|---|---|
| #1 false "storage full" | L-601 | **DONE — GREEN 9/9 (46535096294@49d78af). Installable NOW.** |
| #5 mixer seeker | L-614 | **DONE — GREEN 9/9 (46633261854@467a259).** |
| #6 mixer S/M | L-615 | **DONE — GREEN 9/9 (46633261854@467a259).** |
| #7 mixer default dB | L-616 | **DONE — GREEN 9/9 (46633261854@467a259).** |
| #2 instrument bypass | L-611 | **DONE — GREEN 9/9 (46645294953@f7e216f).** |
| #3 thermal optional | L-612 | **DONE — GREEN 9/9 (46645294953@f7e216f).** |
| #8 demo rows | L-617 | **DONE — GREEN 9/9 (46649136369@13b12f0).** |
| #9 progress indicators | L-618 | **DONE — GREEN 9/9 (46662794213@a2b93aa).** |
| #4 note-tracker pipeline | L-613 | **CODED + PUSHED. The CI compile proof 46740226221@ee90eac was RED on ONE C++ error (a C++20-vs-C++17 spelling in the vendored basicpitch); the fix is `f4dc2be` and run 47084072450@f4dc2be is IN FLIGHT.** |
| #10 graded-session UI | L-619 | TODO — root cause READ (see §4). |
| master verification list | — | **NOT DELIVERED YET — the human is waiting for it.** |

**NINE of the ten are LANDED.** Eight of them are DONE and GREEN 9/9 on CI
(every one of them includes `build-ipa` ⇒ the IPA the human installs); #4
(L-613) is coded, tested and PUSHED — and its CI compile proof came back
**RED on one C++ error**, whose root cause was found, reproduced locally and
**fixed at `f4dc2be`** (the vendored basicpitch used C++20's parenthesized
aggregate init while the app target compiles `gnu++17`; the fix makes the
file build under BOTH standards, with a value-parity proof). The re-run
**47084072450@f4dc2be** is IN FLIGHT.

**NOT DEVICE-VERIFIED — NO DEVICE NUMBER MAY BE FABRICATED (D-51 §5):** on no
device has the basic-pitch model itself been run. The weight onboarding, the
on-device RTF and an actual `notes/VOCALS.json` inside a real import are NOT
verified. Say so, always.

**Commits on `main` (all pushed, newest first):**
- `f4dc2be` vendor: L-613 FIX (PATCH 8) — the vendored basicpitch builds under
  BOTH gnu++17 (the app) and gnu++20 (the spike)
- `b2564f8` docs: the handoff doc's FOURTH rewrite
- `6e6f828` queue: L-613 → REVIEW
- `ee90eac` import: L-613 — THE NOTE-TRACKER PIPELINE RUNS (the bridge wired +
  `notes/<PART>.json` written)
- `f85054e` queue: claim L-613
- `a2b93aa` progress: L-618 — every long operation shows a progress indicator
- `9df553c` queue: L-618 → REVIEW (+ the LOG)
- `13b12f0` library: L-617 — the DEMO ROWS ARE GONE
- `f7e216f` import: L-611 + L-612 — the bypass + the optional regulator
- `6a35ba4` decisions: D-62 + the handoff
- `467a259` mixer: the RED was my own test's expectation (the code was right)
- `1a29b54` queue: the board state for the human's 10-item list

**RUN HISTORY (the reds were READ, not assumed):**
- `46535096294@49d78af` — **GREEN 9/9** (the #1 fix; build-ipa green)
- `46539091767@8179ac6` — **RED on `logic-tests` only** (build-ipa GREEN):
  two of MY OWN new assertions failed and exposed a REAL flaw (setMuted /
  setSoloed silently cleared each other) ⇒ the fix at `433414c` is a
  behaviour change, not a test edit.
- `46595842653@433414c` — **RED again, on the SAME test**: my assertion
  encoded the VOICE-RANK prose ("bass < t1") while the contract's NUMERIC
  `sortOrder` is the DISPLAY order (t1 = 2 < bass = 6; C-1 + D-18.4 say
  `Part.bass < Part.t1` is FALSE). **The implementation was right; the TEST
  was wrong.** Fixed at `467a259`.
- `46633261854@467a259` — **GREEN 9/9** (the mixer three).
- `46645294953@f7e216f` — **GREEN 9/9** (the bypass + the regulator).
- `46649136369@13b12f0` — **GREEN 9/9** (the demo-row removal).
- `46662794213@a2b93aa` — **GREEN 9/9** (the progress indicators).
- `46740226221@ee90eac` — **RED in `build-ipa` on ONE error** (the note-tracker
  wiring): `no matching constructor for initialization of 'basic_pitch::NoteEvent'`
  at `vendor/basicpitch/src/midi_notes.cpp:128`/`:325`. **Root cause: the
  vendored code used C++20's parenthesized aggregate init; the app target is
  `gnu++17`; the spike compiles the same file at `-std=c++20`, so NO test ever
  exercised the C++17 spelling.** Fixed at `f4dc2be` (PATCH 8).
- `47084072450@f4dc2be` — **IN FLIGHT** (the note-tracker wiring, again — the
  app-target compile proof of the C++ bridge + the vendored basicpitch).

---

## 3. WHAT WAS CHANGED (so you do not re-derive it)

### #1 — the false "storage full" (DONE)

- `Tests/Logic/Sources/PitchLogic/ImportFlowRules.swift`: new
  `ImportCapacitySource` enum (`.appContainer` / `.sourceFile`) and
  `ImportDiskBudget.verdict(sourceBytes:availableBytes:measuredOn:)`.
  **TWO RULES:** a source-file volume reading NEVER refuses an import; an
  unknown capacity lets the import proceed.
- `App/Sources/Features/Import/ImportModel.swift`:
  `beginImport()` now measures `store.root` (Application Support) via
  `volumeAvailableCapacityForImportantUsageKey`; new
  `static func availableCapacityBytes(at:)`.
- `Tests/Logic/Tests/PitchLogicTests/ImportFlowTests.swift`: 3 new tests.

### #5/#6/#7 — the mixer (DONE, green)

- `Tests/Logic/Sources/PitchLogic/MixerModel.swift`:
  `resolvedGain(for:)` — order is now **MUTE → EFFECTIVE SOLO → FADER**.
  `setMuted`/`setSoloed` — **M and S are INDEPENDENT**. New
  `isEffectivelySoloed(_:)`. New `preferredFocusTarget(_:)` — a voice part,
  else the VOCALS stem, in CONTRACT DISPLAY order (C-1 `sortOrder`).
  New `TransportModel.setPosition(_:)` — a position MEASURED FROM THE AUDIO.
- `App/Sources/Features/Mixer/MixerPlayer.swift`: the position comes from the
  **audio clock**; `scheduleAll` carries a **generation** (a stale
  `node.stop()` completion handler cannot restart the song); a loop armed ends
  the segment AT THE LOOP'S END; `scrub(to:)` (drag preview) + `commitScrub()`
  (the audio jumps ONCE on the finger lift); `prepare()` calls
  `applyAllGains()`.
- `App/Sources/Features/Mixer/MixerView.swift`: the preset picker gained a
  **Custom** segment; the S button lights on the EFFECTIVE state; the slider
  uses scrub/commit.
- `Tests/Logic/Tests/PitchLogicTests/MixerModelTests.swift`: 11 new tests.

### #2 — the optional instrument-removal bypass (DONE, green)

- **NEW `Engine/Sources/EngineCore/Bundle/ImportOptions.swift`** —
  `InstrumentRemovalMode` (`.remove` / `.bypass`), `ThermalRegulatorMode`,
  `ImportOptions`, and `ThermalPacing` (`standard` / `disabled`).
- **NEW `Engine/Sources/EngineCore/Separation/SourceOnlySeparator.swift`** —
  the BYPASS as a separator: reads the staged mix, folds it to MONO (D-8),
  writes the vocal stem (PCM16). PORTABLE (WAV only) ⇒ Linux-testable.
  `SourceOnlySeparator.separationRun` is the `SeparationRun` the app injects.
- **NEW `Tests/Logic/Sources/PitchLogic/ImportSettings.swift`** — the
  device-local store (`ImportSettingsStore`, the GradingSettingsStore
  pattern) + the mapping onto the engine's options.
- `Tests/Logic/Sources/PitchLogic/ImportFlowRules.swift` — the COPY for both
  choices (`ImportInstrumentRemovalCopy`, `ImportThermalRegulatorCopy`).
- `Engine/Sources/EngineCore/Bundle/ImportOrchestrator.swift` — **V15 is now
  ENFORCED HERE**: a manifest may not claim `hasInstrumental = true` while
  carrying no instrumental stem.
- `Engine/Separation/DemucsEngine.swift` — `init(..., paceDelays:)`.
- `App/Sources/Features/Import/ImportEngineSeam.swift` — the factory protocol
  now takes `options: ImportOptions`.
- `App/Sources/Features/Import/RealImportEngineFactory.swift` — the bypass
  branch (no model needed) + the pacing table.
- `App/Sources/Features/Import/ImportModel.swift` — `importSettings`,
  `setRemoveInstruments`, `setThermalRegulatorEnabled`, `currentThermalLevel`,
  `lastImportInstrumentRemoval`.
- `App/Sources/Features/Import/ImportView.swift` — the two toggles + the
  done-screen result line.
- **NEW `Engine/Tests/EngineCoreTests/ImportOptionsTests.swift`** (5 tests)
  and **NEW `Tests/Logic/Tests/PitchLogicTests/ImportSettingsTests.swift`**
  (8 tests).

### #8 — the demo rows (DONE)

- `App/Sources/Features/Library/LibraryCatalog.swift` — `makeCatalog()` and
  the mock generators are REMOVED (not merely unused).
- `App/Sources/Features/Library/LibraryModel.swift` — `load()` no longer
  merges the demo catalog.
- `App/Sources/Features/Library/LibraryView.swift` — the "demo rows below…"
  line is gone; the empty state says how to get a file onto the phone.
- `App/Sources/Features/Library/BundleInspectorView.swift` — "Demo row" is
  replaced by "This bundle could not be read…".
- `LibrarySong.scenarioCaption` is GONE (the field and its two uses).

### #4 — the note-tracker pipeline (CODED + PUSHED; the CI proof was RED, the root cause is FIXED, the re-run is in flight)

- **NEW `Engine/Transclusion/module.modulemap`** — NO, the real path is
  `Engine/Transcription/module.modulemap`: `module BasicPitchShim { header
  "BasicPitchBridge.h" export * }` (the DemucsShim precedent, literally).
- **`project.yml`:** the app target's `sources:` gains
  `Engine/Transcription/BasicPitchBridge.cpp`, the NEW
  `Engine/Transcription/BasicPitchTranscriber.swift` and
  `vendor/basicpitch/src/{midi_notes,ort_inference}.cpp`. `HEADER_SEARCH_PATHS`
  gains `$(SRCROOT)/Engine/Transcription`, `$(SRCROOT)/vendor/basicpitch/src`,
  `$(BUILT_PRODUCTS_DIR)/onnxruntime.framework/Headers` (the ONE ORT's C++ API
  headers — the pod's iOS slice is a STATIC archive ⇒ no new @rpath surface);
  `SWIFT_INCLUDE_PATHS` gains `$(SRCROOT)/Engine/Transcription` so
  `import BasicPitchShim` resolves; `FRAMEWORK_SEARCH_PATHS: $(inherited)
  $(BUILT_PRODUCTS_DIR)`. **Eigen is NOT re-vendored** (D-39 §5 — the
  already-vendored `vendor/demucs.cpp/third_party/eigen` is used, Tensor
  module included).
- **`vendor/basicpitch/src/ort_inference.cpp`** — the ORT include is now
  `__has_include`-based (framework-style first, flat second, loud `#error` if
  neither), so the app build AND the basicpitch-spike compile the SAME
  vendored file (D-39 §7 — Leto's lane; the spike's build-time shim stays).
- **NEW `Engine/Transcription/BasicPitchTranscriber.swift`** (app target) —
  the missing call path: `PCMWaveReader.read` → `AudioResampler.resample`
  (44.1 k → 22.05 k, the model's native rate) →
  `pitchnotes_basicpitch_transcribe` → `[TranscribedNote]` →
  `NoteTrackBuilder.build(part:notes:)` (+ `engineVersion`). It exposes
  `noteTrackProduction(modelPath:)` — nil path ⇒ it SKIPS every part (never a
  fabricated track); a real failure throws and the whole import fails.
- **`Engine/Sources/EngineCore/Bundle/ImportOrchestrator.swift`** — the new
  ASYNC seam `NoteTrackProduction = @Sendable (Part, URL) async throws ->
  NoteTrack?` + `Config.noteTrackProduction`. Stage 3b writes
  `notes/<PART>.json`, sets `notesFile` + per-part `noteConfidence`, and C-2.1
  `confidenceSummary.meanNoteConfidence`, INSIDE the C-8 assembling band
  (0.90 → 0.96, monotonic, "reading the notes for <PART>"). Order is C-1
  `sortOrder` (deterministic → byte-identical manifests).
- **NEW `Engine/Sources/EngineCore/Bundle/NoteTrackAssembly.swift`** — the
  pure rules: `relativePath(for:)` (V10 naming), `perPartConfidence`,
  `meanConfidence(tracks:over:)` (C-2.1's mean over the parts that CARRY a
  track; 0.0 when none) and `carriesReferenceNotes(_:)` — the accompaniment
  and VP do not, the two-stem VOCALS DOES (NOT `Part.isSingableVoice`, which
  excludes VOCALS on purpose).
- **`Engine/ImportKit/Sources/ImportKit/SongBundleImportEngine.swift`** — new
  `noteTrackProduction:` parameter (default nil = the M2 shape), threaded into
  `ImportOrchestrator.Config`.
- **App:** `RealImportEngineFactory` takes `noteTrackModelURL` and injects
  `BasicPitchTranscriber.noteTrackProduction(modelPath:)` in BOTH branches
  (bypass and separation); `ImportEngineResolver.factory(modelURL:
noteTrackModelURL:)`;
  `ImportModel.resolveEngineFactory()` resolves the VERIFIED basic-pitch path
  at import time; `PublishedImport.noteTrackParts` (read off the manifest's
  declarations) and `ImportModel.lastImportNoteTracks`; the done screen shows
  the three honest sentences.
- **NEW `Tests/Logic/Sources/PitchLogic/ImportNoteTracks.swift`** (+4 tests) —
  the three outcome sentences. The display order is the CONTRACT's numeric
  order (T1 = 2 < BASS = 6) — the L-615 lesson, applied on purpose.
- **NEW `Engine/Tests/EngineCoreTests/NoteTrackAssemblyTests.swift`** — 8
  tests: the file is written and declared, the accompaniment is never asked,
  a nil conformer leaves a valid bundle with no notes, a throwing conformer
  fails the whole import with no residue, progress stays inside the assembling
  band, and the pure rules.

**PROVEN LOCALLY:** 8 new EngineCore tests GREEN; the WHOLE EngineCore suite
GREEN (359 tests / 0 failures) in the local Docker `swift:6.1` loop; 4
PitchLogic tests GREEN in a `/tmp` scratch package with a
`.package(path: "/w/Engine")` dependency (GRDB's clone still dies on network
resets, so the full PitchLogic suite stays CI-only).

**THE RED AND THE FIX — THE NEXT CHAT MUST NOT RE-DIAGNOSE THIS (the CI
compile proof run 46740226221@ee90eac FAILED, and the fix is `f4dc2be`):**

- **THE RED:** `build-ipa` failed with ONE error, twice:
  `error: no matching constructor for initialization of 'basic_pitch::NoteEvent'`
  at `vendor/basicpitch/src/midi_notes.cpp:128` and `:325`. Everything else
  was GREEN — the logic-tests job passed all 14 steps, the separation/ribbon/
  silero/bench spikes passed, and `ort_inference.cpp` itself compiled (warnings
  only) ⇒ **the `__has_include` ORT header resolution WORKS.**
- **THE ROOT CAUSE — A C++ STANDARD MISMATCH:** the vendored basicpitch built
  its note events with `note_events.emplace_back(a, b, c, d, nullopt)` —
  C++20's **parenthesized aggregate initialization (P0960)**, a C++20-ONLY
  spelling. The app target compiles the vendored C++ as `gnu++17`
  (`project.yml`: `CLANG_CXX_LANGUAGE_STANDARD: gnu++17`, pinned there for the
  vendored demucs.cpp per D-32.4 / X-201), while the **basicpitch-spike
  compiles the SAME file with `-std=c++20`** (`Tests/Spikes/basicpitch_real.py`)
  ⇒ **the C++17 spelling of the app target was never exercised by any test.**
  The upstream code was never broken; the two builds disagreed about the
  language.
- **THE FIX (`f4dc2be`, `vendor/**` is LETO's lane per D-39 §7 — a compile
  failure there is a FIX on Leto, never a vendor edit by Paul):** the two
  constructions are now `note_events.push_back(basic_pitch::NoteEvent{...})`
  with explicit `static_cast<int>` on the integer members. **Braced aggregate
  initialization is valid in C++17 AND C++20 and fills the SAME five members
  in the SAME order** ⇒ the decoded note events are IDENTICAL and the spike's
  parity assertion against the Python reference still holds. The casts are the
  narrowing fix braced-init requires (Eigen's `Index` is `long`); every value
  is in range, so they change nothing.
- **THE PROOF IS LOCAL AND IT IS A REAL PROOF:** (a) the patched file compiles
  clean under BOTH `clang++ -std=gnu++17` AND `-std=gnu++20`; (b) a
  value-parity harness compiled the upstream spelling and the patched spelling
  side by side and asserted all five members equal — **PARITY OK**; (c) the
  whole EngineCore suite is GREEN (359 tests, 0 failures); (d)
  `BasicPitchBridge.cpp` compiles clean under `gnu++17` too (it was the file
  CI never reached, because the batch aborted first). **PATCH 8 is logged in
  `vendor/basicpitch/patches.log`** and the vendored README's patch count is 8.
- **THE RE-RUN IS IN FLIGHT:** `47084072450@f4dc2be`.

**THREE LESSONS WORTH KEEPING:** (1) the Docker loop needs
`-m 4g ... -j 1` on this 7.6 GB host — the parallel build crashed twice with
a bare `error: fatalError` that hid a REAL compile error (a missing
`tracks:` argument label) until the serial run surfaced it; (2) the same
label mistake was in my TEST — and the test's part-list expectation was the
L-615 display-order vs voice-rank confusion AGAIN (the implementation was
right both times); (3) `/tmp` IS WIPED BETWEEN AGENT CHATS — the queue tool
(`/tmp/queue_log.py`) and every temp file were gone this session, so the next
chat must recreate them (expect them gone too).

**A FOURTH LESSON, AND IT IS THE GENERAL ONE:** **THE DOCKER LOOP PROVES
SWIFT, NOT C++.** The vendored C++ the app target compiles had NEVER been
compiled at `gnu++17` locally — the Swift tests cannot see a C++ error, and
the spike compiles the same file at `-std=c++20`, so the two builds disagreed
about the language and NOTHING caught it until CI. **For any change that
touches `vendor/**` or the app target's C++, the next chat must ALSO run the
C++ compile locally**, inside the same `swift:6.1` image (it has `clang++`):
```
docker run --rm -m 4g -v "$PWD":/w -w /w swift:6.1 bash -lc '
  clang++ -std=gnu++17 -fsyntax-only \
    -I vendor/demucs.cpp/third_party/eigen -I vendor/basicpitch/src \
    vendor/basicpitch/src/midi_notes.cpp'
```
**AND THE SPIKE'S STANDARD MATTERS:** the app target is `gnu++17`, the
basicpitch-spike is `-std=c++20` ⇒ **a vendored file that both builds touch
must compile under BOTH.** That is the invariant the PATCH 8 fix restores.

### #9 — the progress indicators (DONE, green)

- **NEW `Tests/Logic/Sources/PitchLogic/LongOperationProgress.swift`** — the
  ONE state every long operation runs on, with FOUR guarantees enforced IN
  LOGIC: (1) an operation CANNOT start twice; (2) the fraction NEVER goes
  backwards (clamped 0...1); (3) an operation that cannot say how far along it
  is is INDETERMINATE (`fraction == nil` ⇒ a SPINNER, never a bar frozen at
  0%); (4) only a RUNNING operation changes. It also carries the COPY
  (`LongOperationCopy`).
- **NEW `App/Sources/Design/LongOperationProgressView.swift`** — the one
  shared affordance (a determinate linear bar with its percentage, or the
  honest spinner) with the title, the detail line and the accessibility
  label/value.
- Wired to: the storage LOAD + DELETE-ALL (determinate, "Deleted 3 of 12
  songs…") + CLEAN-UP (indeterminate); the LIBRARY delete (the indicator sits
  on the row; the swipe action is disabled while it runs); the HISTORY load
  (moved off the main actor) + delete; the NOTE-TRACKS corrections read; and
  the MODELS "use the file from Files" path (now indeterminate).
- **NEW `Tests/Logic/Tests/PitchLogicTests/LongOperationProgressTests.swift`**
  — 17 tests (run green locally in the Docker loop).

---

## 4. THE TWO REMAINING — ROOT CAUSES ALREADY READ (do not re-diagnose)

### #4 (L-613) — THE NOTE-TRACKER PIPELINE — **DONE, see §3 (#4). The root cause that used to be written here is CONFIRMED by what actually landed.**

- Everything exists on `main` and NOTHING calls it:
  - `Engine/Transcription/BasicPitchBridge.{h,cpp}` — the C ABI
    (`pitchnotes_basicpitch_transcribe`, `..._result_free`,
    `..._last_error`, `..._version`), 22.05 kHz mono in, note events +
    the P-302 salience posterior out.
  - `Engine/Sources/EngineCore/Transcription/NoteTrackBuilder.swift` —
    `build(part:...)`, `applyCleanup`, `confidence(for:)`, `range(for:)`.
  - `MultiFOSalience` (`PitchSalience.swift`), `VoiceAssignment.swift`,
    `ScoreAligner.swift`.
  - `Engine/Sources/EngineCore/Transcription/PitchSalience.swift` —
    `BasicPitchFrameClock` (the frame→seconds mapping).
- **THE GAP:** `project.yml` does NOT list `Engine/Transcription/*.cpp`
  (only the Demucs bridge + the vendored demucs.cpp) ⇒ the bridge is not
  compiled into the app target; `SongBundleImportEngine.noteTrack(_:part:)`
  THROWS `unsupportedFormat("noteTrack lands in M3 (P-301/P-303)")`; and
  `ImportOrchestrator` writes NO `notes/<PART>.json` at all.
- **THE WIRING PRECEDENT IS READ (the DemucsShim pattern):**
  - `Engine/Separation/module.modulemap` → `module DemucsShim { header
    "DemucsShim.h" export * }`, and `project.yml` lists the bridge + the
    vendored `.cpp` files under the app target's `sources:`, with
    `HEADER_SEARCH_PATHS: $(SRCROOT)/Engine/Separation …` and
    `SWIFT_INCLUDE_PATHS: $(SRCROOT)/Engine/Separation` so `import DemucsShim`
    resolves.
  - The basic-pitch equivalents: `Engine/Transcription/{BasicPitchBridge.h,
    BasicPitchBridge.cpp, BasicPitchNotes.hpp}` +
    `vendor/basicpitch/src/{basicpitch.hpp,midi_notes.cpp,ort_inference.cpp}`.
    The vendor needs **Eigen** (`vendor/demucs.cpp/third_party/eigen` is
    already on the header search path) and the **ORT C++ API**
    (`<onnxruntime_cxx_api.h>` — the SPM ORT pod is already a dependency).
  - So the app target needs: a NEW `Engine/Transcription/module.modulemap`, the
    three Engine/Transcription + two vendor/basicpitch sources, the header
    search paths (`Engine/Transcription`, `vendor/basicpitch/src`) and
    `SWIFT_INCLUDE_PATHS` for the new module.
- **THE SHAPE OF THE REAL PIPELINE (what "working" means):** separate → the
  VOCALS stem → resample to 22.05 kHz mono → `pitchnotes_basicpitch_transcribe`
  → `NoteTrackBuilder.build(part: .vocals, notes:)` → write
  `notes/VOCALS.json` into the bundle + set the manifest's `notesFile` and
  `meanNoteConfidence` (C-2.1). The TWO-STEM bundle (D-9) has ONE singable
  part (VOCALS) plus INSTRUMENTAL — the per-VOICE parts (T1/T2/…) are the
  M3 voice-assignment work (P-303) and must NOT be faked.
- **HONESTY (read this before you wire it):** the weights are TIER C (D-46).
  Sideloading/study is EXPLICITLY ALLOWED; a commercial build must exclude
  or replace them (X-401). The in-app licenses screen must state the NC
  provenance and NEVER say "clean". If you wire it, the note-track step must
  be HONEST about the tier in the manifest/engineVersion and the UI.
- If full wiring is too large for the remaining time, the ACCEPTABLE outcome
  is a **honest, tested seam** (the bridge compiled into the app target + a
  Swift wrapper + a unit-tested call path) plus a written statement of
  exactly what is still missing — NOT a silent no-op.

### #10 (L-619) — the graded-session interface

- `App/Sources/Features/Learn/SessionView.swift` — a header + a count-in
  ring + a **markers row** (one dot per reference note) + `ResultsSection`
  (grade numeral + accuracy + `HeatmapStrip` + weakest phrases).
- **THERE IS NO SCROLLING NOTE HIGHWAY and NO LIVE PITCH TRACE.** It does
  NOT look like Smule/Simply Sing. **THE HONEST ANSWER TO THE HUMAN'S
  "is that the plan?" IS NO** — say it plainly, then build the scrolling
  highway + the live pitch trace (the reference notes scrolling with the
  sung pitch overlaid).
- The pure helpers already exist: `Tests/Logic/Sources/PitchLogic/
  RibbonMapping.swift`, `PianoRollModel.swift`, and `SessionFeedback` in
  `SessionFlow.swift`. The app's tuner already has a scrolling ribbon
  (`App/Sources/Features/Learn/` + the M1 tuner) — **reuse its geometry
  rather than inventing a second one.**
- `App/Sources/Features/Learn/LearnSessionModel.swift` — the session model;
  `ribbon`/`frameProducer` give the live frames; `composed[selectedPart]`
  gives the reference notes; `markers` gives the per-note verdicts.

### THE MASTER VERIFICATION LIST — still owed

The human asked for it explicitly. Deliver it in `Docs/VERIFICATION-CHECKLIST.md`
AND in the final chat answer. It must cover EVERY feature the human should
verify before M5 continues — not just these ten: the import flow, the mixer
(S/M/faders/seeker/loop), the library + inspector, the learner session
(grade, history, transposition), the settings (storage, models, grading),
and the OFFLINE/airplane-mode promise.

---

## 5. THE ORDER TO WORK IN

1. **CHECK THE IN-FLIGHT RUN FIRST (47084072450@f4dc2be, the note-tracker
   wiring — the SECOND attempt).** It is the app-target COMPILE proof of the
   C++ bridge + the vendored basicpitch under the ORT pod — the only thing
   Linux could not prove. **THE FIRST ATTEMPT (46740226221@ee90eac) WAS RED**
   on ONE error — the C++20-vs-`gnu++17` aggregate-init spelling in
   `vendor/basicpitch/src/midi_notes.cpp` — and the root cause is ALREADY
   FOUND, REPRODUCED LOCALLY and FIXED at `f4dc2be` (PATCH 8; the fix makes
   the file build under BOTH `gnu++17` and `gnu++20`, with a value-parity
   proof — see §3 #4). **The next chat must NOT re-diagnose this.** If the
   re-run is GREEN → move #4 to DONE on the board (row + LOG + commit +
   push). If it is RED again → read the error; it will be a DIFFERENT error
   (the C++ one is fixed and locally proven), fix it, push ONE fix commit.
   **Do NOT push a second commit before checking.**
   **AND IF YOU TOUCH `vendor/**` OR THE APP TARGET'S C++ AGAIN: run the
   local `clang++` check for BOTH standards FIRST (see §0) — the Swift loop
   cannot see a C++ error, and that gap is exactly what made #4's first run
   red.**
2. **#10 (L-619)** — the session highway + the live pitch trace. The visible
   "Smule/Simply Sing" gap. Root cause ALREADY READ (see §4 #10) — do not
   re-diagnose it: reuse the tuner's ribbon geometry (`RibbonMapping.swift`,
   `PianoRollModel.swift`, `SessionFeedback`, `LearnSessionModel.ribbon`);
   **do not invent a second geometry**.
3. **THE MASTER VERIFICATION LIST** — the human asked for it explicitly.
   Deliver it in `Docs/VERIFICATION-CHECKLIST.md` AND in the final chat
   answer. Cover EVERY feature, not just the ten: the import flow, the mixer
   (S/M/faders/seeker/loop), the library + inspector, the learner session
   (grade, history, transposition), the settings (storage, models, grading)
   and the OFFLINE/airplane-mode promise — and for each item, say whether it
   is verified ON A DEVICE (nothing is) or only proven ON CI / LOCALLY.
4. **THE FINAL ANSWER** must also carry: the file ask (which formats — MP3 /
   FLAC / WAV / M4A are all declared `CFBundleDocumentTypes` with
   `LSHandlerRank: Alternate` — and how to get them onto the device: the app
   has `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`, so copy
   the file into the app's Documents folder over USB/Finder, then import from
   the document picker), the honest answer to "is that Smule-shaped plan?"
   (**NO** — say it plainly), and the list of what is NOT device-verified
   (**nothing is** — D-51 §5: no device number may ever be fabricated).
5. **THE WEIGHTS ASK:** the note-tracker needs `basic-pitch`'s `nmp.onnx`
   (~2 MB) and the separation needs `htdemucs` (~84 MB) in Settings → Models
   (or dropped into the Files container — the app verifies their SHA256).
   The nmp.onnx weights are TIER C (D-46): study/sideload only; the human
   must know they may never ship in a commercial build (X-401).

---

## 6. THE QUEUE PROTOCOL (unchanged, but the rows are already there)

- `QUEUE.md` Leto section: **L-601 (DONE), L-611/L-612 (DONE), L-614/L-615/
  L-616 (DONE), L-617 (DONE), L-618 (DONE), L-613 (REVIEW → DONE once
  47084072450@f4dc2be is read), L-619 (TODO).**
  **L-602 is the pre-existing APP STORE MEMO row — DO NOT touch it.** The
  ID gap is deliberate. Each item has exactly ONE row (the stale duplicates
  were deleted in the previous session).
- Claim ⇒ set `DOING` + a LOG line + commit `queue: claim <id>` + push
  (queue edits are their own tiny commits).
- Finish ⇒ set `REVIEW`/`DONE` + the handoff note + LOG + commit + push.
- **The LOG is append-only, newest at TOP, and is REBUILT PROGRAMMATICALLY
  (never hand-spliced)** — the script this session used is `/tmp/queue_log.py`
  (it replaces the row by EXACT id — one row per task, no duplicates —
  inserts the LOG block under the LOG header, and verifies newest-first).
- **One main push per gate attempt** — for these hotfixes, one push per
  logical fix is correct (each push is its own CI attempt), but never push a
  known-red tree.

---

## 7. THE FACTS YOU MAY RELY ON (read from the primary sources this session)

- The import pre-flight MUST measure the app's own container. A picked
  file's volume is a different volume (a Files/iCloud provider reports its
  own quota).
- D-8's channel policy: voice stems MONO, INSTRUMENTAL STEREO. D-9: two-stem
  separation ALWAYS runs; a near-silent instrumental ⇒ `hasInstrumental ==
  false` and NO `stems/INSTRUMENTAL.m4a` (V15 ⇔ no INSTRUMENTAL entry in
  `parts[]`). **L-611 adds the OTHER route to the same shape: the bypass
  (no separation at all) — and V15 is now enforced in the orchestrator.**
- C-8's progress bands: decode [0, 0.05], separate [0.05, 0.90], assemble
  [0.90, 1.0]. The progress is GLOBAL and MONOTONIC.
- C-2.2: a bundle is complete IFF it carries a parseable `song.json`; the
  publish is ATOMIC (staging → rename); a cancelled import leaves NO
  partial bundle and NO residue.
- C-1's Part raw values are STABLE FOREVER; only ADDITIVE cases are allowed
  (and each addition is a contract change needing a DECISIONS ruling).
  **C-1 has TWO orderings: the NUMERIC `sortOrder` (DISPLAY order) and the
  VOICE RANK prose (descending sortOrder over the singable voices, D-18.4).**
- The app's bundle root: `Application Support/PitchNotes/Bundles`.
- The app target's `SWIFT_ACTIVE_COMPILATION_CONDITIONS` includes
  `SEPARATION_IMPORT_ENGINE`, so the real engine IS compiled in on `main`;
  `RealEngineBuild.isCompiledIn` is therefore TRUE.
- `Models/manifest.json` carries `htdemucs` (Tier B) and `basic-pitch`
  (TIER C) with their SHA256 trust anchors; the weights are NEVER in git.
- M4 is CLOSED (`m4` tagged, gate 46310250951 GREEN 9/9). M5 is OPEN with
  L-501 DONE (D-59/D-60/D-61) and L-502…L-504 still TODO. The ONE device
  trip (D-56) and the Tier B sign-off are still outstanding human asks.
