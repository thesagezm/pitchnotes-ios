# HANDOFF — the FIRST DEVICE TRIP (Leto, 2026-12-04)

**You are Leto.** Continue the device-trip work in this chat. The human walked
`Docs/VERIFICATION-CHECKLIST.md` on a real iPhone and reported the results.
**This is the first real device feedback in the project's history** — it found
defects that no amount of CI proved.

Start by reading this file, then `QUEUE.md`'s Leto section + the LOG top, then
`git log`.

---

## 0. THE STANDING RULES (UNCHANGED)

- **NO SUBAGENTS. NO DELEGATION.** Every read, every line of code is YOUR work.
- **Work ONLY in `/home/sagestation/code/pitchnotes-ios-main-wt`** (branch
  `main`). NEVER in Paul's worktree or Jess's. Do not touch the stale `leto`
  worktree.
- **D-63 EXTENDS D-62's lane deviation** to the human's third list (L-620,
  L-621, L-622) — and **D-64 extends it to the device trip's rows**
  (L-623…L-631). Paul-lane (`Engine/**`) and Jess-lane (`App/**`,
  `Tests/Logic/**`) files may be edited **for these items only**.
  Everything else in D-62 survives: the branch rule, one push per logical fix,
  never push a known-red tree, `CONTRACTS.md` is not renegotiated (an additive
  change needs its own ruling), **the D-46/D-53 Tier C rail and the D-51 §5
  no-fabrication rail are UNAFFECTED**.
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

## 1. WHAT THE HUMAN REPORTED (verbatim, condensed)

The human walked the checklist on a phone and gave PASS / FAIL / NV per item:

- **PASS:** 1; 2.1–2.10; 3.1–3.6; 3.9–3.10; 4.1–4.2; 4.5; 4.7; 6.4; 7.1;
  7.3; 7.4; 8.
- **FAIL:** **3.7–3.8** (the per-voice split); **4.3–4.4** (pressing mute for
  one track mutes both; moving the fader for the unmuted track resumes the
  unmuted track without resuming the muted one; pressing S activates the mute
  button); **4.6** (the seeker restarts after the 10 s mark; the first play
  progresses and finishes but the slider alone loops at 10 s; on replay both
  song and slider restart at 10 s; the loop acts as a play/pause button; it
  "currently cannot play with loop off"); **4.8** (the region loop loops the
  seeker, not the audio; the loop-off button does not work); **4.9** (with the
  10 s loop on the slider is inaccurate; loop-off only happens when the human
  drags the slider); **5.1** (the graded session's Start is greyed out; no
  part picker, no tolerance, no count-in); **5.2–5.12** (fail/NV);
  **7.2** (NV/fail); **7.5** (the latency calibration does not work "neither
  in settings nor in learn tab (shows mock engine — need the real thing — no
  demos)").
- **NV:** 6.1–6.3 (6.1 depends on 5.1), 7.6, and the device-only legs.
- **#9:** "add all necessary weights in the app for now. i expect the basic
  pitch".
- **#10:** "good upgrade dots where terible. It should be able to keep track
  of the singing on top of the songs on singing which is displayed".
- **RECOMMENDATIONS:** (1) "allow the import to take place in background while
  a person does other things in the app"; (2) "any tierr C items that need my
  approval you can put in the app for now - note tracks is curently very
  behind/poor"; (3) "for tier B and other files with strict permisions we will
  need add the ability to import the files... so people can use them
  personally afterwards".

**D-64 (RULED 2026-12-03/04) records all of this, the five read root causes,
and the three recommendations as rulings.** The Tier C rail is UNCHANGED:
`nmp.onnx` stays Tier C (D-46) — the human's authorization covers the
SIDELOADED build only; it is never "clean"; it never ships commercially
(X-401).

---

## 2. THE STATE (read `git log` to confirm, but this is the truth)

| Row | Item | State |
|---|---|---|
| L-623 | #5.1 the session can start | **REVIEW — code committed @622ddb3; the pure rule is GREEN locally (7/7)** |
| L-624 | #4.6/4.8/4.9 the region loop | **REVIEW — code committed @2ae0726; the pure decision is GREEN locally (9/9 mixer tests)** |
| L-625 | #4.3/4.4 mute/solo | **REVIEW — code committed @2ae0726; the pure rule is GREEN locally** |
| L-626 | #7.5/#10 the tuner is the mock | **REVIEW — code committed @b1a552d** |
| L-627 | #7.5 the latency calibration | **REVIEW — code committed @b1a552d** |
| L-628 | #7.2 the model file picker | **TODO — the next clean win** |
| L-629 | #9 the weights in the app | **TODO — the next big one** |
| L-630 | rec 1 the background import | **TODO** |
| L-631 | the checklist's device column | **TODO** |
| L-620 | #3.7/3.8 the per-voice split | **DOING — the pure rules are landed; the WIRING is not** |
| L-621 / L-622 | the ranges / the demos | **the app-side change is pushed (@da4a1c7); build-ipa was GREEN in 47172178676; the separation spike was CANCELLED (runner capacity) — re-run it, do not debug it** |

**THE THREE CODE COMMITS ON `main` (not yet pushed at the time of writing — push
them if they are still local):**

- `622ddb3` **L-623** — the NEW pure `SessionPartChoice` (PitchLogic) + the
  launcher and `LearnSessionModel` now ask "does this stem carry notes a
  singer can follow?" (the contract's `carriesReferenceNotes`) instead of
  "is it a singable voice" ⇒ **the two-stem `notes/VOCALS.json` is a song to
  sing against and the Start button works.** It also fixes the ORDER (C-1's
  `sortOrder`, not `Part.allCases`'s declaration order, which put BASS first).
- `b1a552d` **L-626 + L-627** — the tuner's default source is now the **REAL
  microphone** (`.liveMic`), not the MockEngine singer; the NEW
  `LatencyCalibrationView` (model + shared control + Settings page) writes the
  store the GRADER READS, and the tuner's disabled `LatencyStubRow` (which
  wrote a store nobody read) is GONE.
- `2ae0726` **L-624 + L-625** — the loop toggle's decision is now the pure
  `TransportModel.toggleLoopAroundCurrent()` AND the app re-cuts the AUDIO
  schedule on every toggle in both directions; a mute/solo/fader change
  re-applies **ALL** lanes' gains (muting the soloed lane used to leave the
  mixer in TOTAL SILENCE); the gain glide carries a per-lane generation; the
  UI says "silenced by solo" (never "muted") for a solo-silenced lane.

**THE LOCAL PROOF:** the scratch package, 16/16 green (7 `SessionPartChoice`
+ 9 `MixerDeviceTrip`).

---

## 3. THE ORDER TO WORK IN

1. **PUSH the three commits** (if they are still local) and **fire the CI**
   (`gh workflow run build.yml --ref main`) — the app-target compile is the
   ONE thing Linux cannot prove, and three of these fixes are SwiftUI.
   **Fire-and-continue: do not wait.**
2. **L-628 — THE MODEL FILE PICKER (7.2 + recommendation 3).** The root cause
   is read: `ModelDownloadService.adoptFromDocuments` SCANS the app's
   Documents folder for a file whose SHA256 matches — **there is no document
   picker at all**, so the human cannot choose a file. **THE FIX:** a real
   `fileImporter` (SwiftUI) on the Models screen → the SAME SHA256
   verification → the cache under the canonical name. A file that does not
   match is REFUSED and stated, never cached. The manifest's SHA256 anchor is
   NOT weakened and an unknown/NC weight does not become ship-safe.
3. **L-629 — THE WEIGHTS IN THE APP (item 9 + recommendation 2).** The human
   wants the app to work offline from the FIRST launch, with the basic-pitch
   weights present. **THE IMPLEMENTATION THAT RESPECTS BOTH RAILS: the weights
   NEVER enter git — CI DOWNLOADS them at BUILD time, verifies each against the
   manifest's SHA256, and EMBEDS them in the app bundle as resources.** The
   app then prefers the bundled copy and falls back to the one-time download.
   The pieces: `project.yml` (the app target's resources), `.github/workflows/
   build.yml` (the download + verify step — `scripts/models/download.py` is
   the existing tool), `ModelCache` (a "bundled first" branch in
   `verifiedModelURL(named:)`), and `Models/manifest.json` (UNCHANGED — it
   stays the trust anchor). The four hosted weights are `htdemucs` (84 MB,
   Tier B), `basic-pitch/nmp.onnx` (2 MB, Tier C), `swiftf0` (135 KB),
   `silero-vad` (2.3 MB) — all four are on
   `https://huggingface.co/thesagezm/pitchnotes-models`. **Tier C rides along
   because the human ruled it, with the provenance stated in the app's
   licenses screen.**
4. **L-620 — THE PER-VOICE SPLIT (the human's third list, still owed).** The
   pure rules are landed (`Engine/Sources/EngineCore/Transcription/
   VoiceTrackAssembly.swift`: the `VoiceSetPreset` enum — mixed / barbershop
   quartet / barbershop quintet — and the posterior → per-part-NoteTrack
   bridge; the whole EngineCore suite is GREEN, 359/359). **THE WIRING IS
   NOT DONE:** (1) capture the bridge's `salience` array in
   `BasicPitchTranscriber.runBridge` (it is DISCARDED on the floor today);
   (2) the import seam — `ImportOrchestrator` needs a voice-track seam and
   the per-voice parts must ENTER `parts[]`; (3) **THE STEM QUESTION — THE
   OPEN DESIGN DECISION:** a manifest part REQUIRES a stem file, so a
   per-voice part needs per-voice audio. Two candidate shapes: **(a) a
   pitch-tracked isolation** (a best-effort separation with audible bleed)
   and **(b) a GUIDE stem** (the mix gated to one voice's notes — NOT a
   separation). EITHER WAY the UI must say which one the human is hearing,
   and NEITHER may be called "an isolated voice" (D-63 §4). If you implement
   (a), it must be PORTABLE (Foundation-only, in EngineCore) and TESTED in the
   local Docker loop (e.g. two synthetic voices a fifth apart, asserting that
   each extracted stem carries its own fundamental and attenuates the other);
   (4) the import setup sheet's VOICE-SET picker (a picker, not a toggle) +
   the done screen's honest report ("assigned T1, T2, Baritone, Bass — 184 /
   121 / 96 / 77 notes; the split is a best guess — check it on the piano
   roll").
5. **L-631 — THE CHECKLIST'S DEVICE COLUMN.** `Docs/VERIFICATION-CHECKLIST.md`
   gets the human's verdict for every item they walked; the FAILED items name
   the row that owns the fix; the "what is proven" table no longer claims a CI
   verdict where the device says otherwise. **NO DEVICE NUMBER IS FABRICATED
   (D-51 §5):** the doc records WHAT THE HUMAN OBSERVED, never a measurement
   we did not take.
6. **L-630 — THE BACKGROUND IMPORT (recommendation 1).** The HONEST version
   (D-64 §3): the import already continues while the user navigates (it is an
   async task, not a modal) and must KEEP doing so; **PLUS** a
   `BGProcessingTask` registration so iOS can grant it time when the app is
   backgrounded; **PLUS** an honest caption ("the import continues while you
   use the app; if iOS suspends the app, re-open it and the import resumes
   from its last completed stage"). **A FULLY RESUMABLE STAGE-BY-STAGE IMPORT
   IS A FOLLOW-UP ROW, NOT A CLAIM** — iOS decides how long a background task
   runs.
7. **THE SCRATCH PACKAGE RECIPE** (for PitchLogic-only work — the full
   PitchLogic package's GRDB clone dies on network resets):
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

---

## 4. THE FACTS YOU MAY RELY ON

- **THE FIVE ROOT CAUSES ARE READ, NOT GUESSED** (D-64 §2): the launcher's
  part list; the loop toggle that never re-cut the schedule; the mute that
  only re-applied one lane; the latency calibration with no writer; the
  tuner's mock default. **Do not re-diagnose them.**
- **THE MIXER'S PURE MODEL IS CORRECT** (11 green tests before this session,
  9 more now) — the bugs were in the AUDIO LAYER and in the UI's words.
- **THE SESSION'S LIVE PATH IS ALREADY REAL** (`RibbonSessionFrameProducer` →
  the causal MPM/YIN ribbon); it could not be reached because the session
  could not start.
- `MicCapture` IS in the app target and `MicCaptureEngine` sets
  `.playAndRecord` itself — the live microphone path works.
- **THE IMPORT PRE-FLIGHT MUST measure the app's own container (L-601).**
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

## 5. THE FINAL ANSWER TO THE HUMAN MUST CARRY

The FILE ask (MP3/FLAC/WAV/M4A via Finder → On My iPhone → PitchNotes, then
the document picker), the WEIGHTS ask (`htdemucs` ~84 MB Tier B; `nmp.onnx`
~2 MB **TIER C — study/sideload only, never "clean", X-401 open**), the honest
"is that Smule-shaped?" answer (**NO** — it is a single-part scrolling note
highway with the live pitch trace), and **NOTHING IS DEVICE-VERIFIED beyond
what the human themselves just verified**.

---

*Affects: QUEUE.md rows L-620…L-631, DECISIONS.md D-62/D-63/D-64,
`Docs/HANDOFF-2026-12-04-DEVICE-TRIP.md`, `Docs/VERIFICATION-CHECKLIST.md`.*
