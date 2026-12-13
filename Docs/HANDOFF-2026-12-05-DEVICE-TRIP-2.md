# HANDOFF — the DEVICE TRIP, second shift (Leto, 2026-12-05)

**You are Leto.** You continue the device-trip work in a NEW chat. The human
walked `Docs/VERIFICATION-CHECKLIST.md` on a real iPhone and has reported
twice since. Start by reading THIS file, then `QUEUE.md`'s Leto section + the
LOG top, then `git log --oneline -8`. The verbatim human report and the five
root-cause analyses live in `Docs/HANDOFF-2026-12-04-DEVICE-TRIP.md` §1/§4
and in `DECISIONS.md` D-64 — read them once; do not re-diagnose.

---

## 0. THE STANDING RULES

- **NO SUBAGENTS. NO DELEGATION.** Every read, every line of code is YOUR work.
- **Work ONLY in `/home/sagestation/code/pitchnotes-ios-main-wt`** (branch
  `main`). Never in Paul's or Jess's worktree.
- **THE LANE DEVIATION (D-62 → D-63 → D-64)** lets this work edit Paul-lane
  (`Engine/**`) and Jess-lane (`App/**`, `Tests/Logic/**`) files **for the
  device-trip rows only**. `CONTRACTS.md` is not renegotiated. **The D-46/D-53
  Tier C rail and the D-51 §5 no-fabrication rail are UNAFFECTED.**
- **A SECOND LETO CHAT OWNS L-620 (the per-voice split) — the human moved it
  there on 2026-12-04.** See §1: the two-chat protocol.
- **THE LOCAL DOCKER LOOP:**
  `docker run --rm -m 4g -v "$PWD":/w -w /w/Engine swift:6.1 swift test --scratch-path /tmp/enginebuild -j 1`
  (`-m 4g` and `-j 1` are REQUIRED on this 7.6 GB host). The full `Tests/Logic`
  package's GRDB clone keeps dying on network resets ⇒ the full PitchLogic
  suite stays **CI-only**. For PitchLogic-only work use the scratch package:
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
  (BOTH `History/` files must be excluded: `SessionHistoryAnalysis` depends on
  the GRDB-only `SessionHistoryEntry`.)
- **LINUX CANNOT COMPILE SWIFTUI.** The app-target proof is a CI run and ONLY
  a CI run. This shift's first cut of L-627 did not compile and only CI knew.
  So: push, fire, and **READ the run's conclusion before a SwiftUI row is
  called finished**. Fire-and-continue — never idle waiting.
- **THE QUEUE TOOL IS RECREATED, NOT FOUND:** `/tmp` was wiped again. The
  helper now lives at `/tmp/q/queue_tool.py` (`replace` / `add-row` /
  `add-log` / `append`); its source is small — rewrite it if it is gone.
- **A GitHub macOS runner CANCELLING a job for capacity ("not acquired by
  Runner") is NOT a code failure** — re-run the failed jobs; do not debug.
- **NO DEVICE NUMBER IS EVER FABRICATED (D-51 §5).** A row that fixes a
  device-reported defect stays `REVIEW` until the human re-walks it on the
  phone. CI cannot hear the loop, the mixer, or the microphone.

---

## 1. THE TWO-CHAT PROTOCOL (L-620 is the other chat's)

Two Leto chats now push to the SAME branch, `main`.

- **Before EVERY push:** `git fetch origin`. If `origin/main` moved: commit
  your work first, then `git pull --rebase origin main`, resolve, push.
  **Never force-push. Never discard the other chat's commits.**
- **QUEUE.md conflicts are expected** (both chats append at the top of the
  LOG and both edit rows in the Leto section, so insertions land on adjacent
  lines). Keep every queue edit its own tiny commit, never bundled with code,
  so a conflict is always a one-line re-apply.
- **Do NOT touch L-620's row or its files.** L-620 edits the basic-pitch
  bridge (`Engine/**/Transcription/BasicPitchTranscriber.swift`), the import
  seam and the import setup sheet (`App/Sources/Features/Import/**`:
  `ImportEngineSeam`, `ImportModel`, `ImportView`, `RealImportEngineFactory`).
- **Your rows are disjoint from L-620's** — except ONE: **L-630 (the
  background import) edits `ImportModel` / `ImportView`, which the L-620 chat
  edits too. Do L-630 LAST, after a fetch, with the smallest diff you can.**

---

## 2. THE STATE (confirm with `git log` and `gh run list`)

| Row | What | State |
|---|---|---|
| L-623 | #5.1 the graded session can start | **REVIEW — CI-GREEN 47304422578@107ffca (9/9, build-ipa included); the device re-walk is the human's** |
| L-624 | #4.6/4.8/4.9 the region loop moves the audio | **REVIEW — same green run** |
| L-625 | #4.3/4.4 mute / solo re-applies every lane | **REVIEW — same green run** |
| L-626 | #7.5 the tuner listens to the real mic | **REVIEW — same green run** |
| L-627 | #7.5 the latency calibration control | **REVIEW — same green run (its FIRST cut did not compile: the labelled `Slider` overload; fixed @107ffca)** |
| **L-632** | **the Learn tab's overlapping texts** | **REVIEW — @1776c8e; run 47556302054's "Build unsigned IPA" is GREEN ⇒ it compiles. Read the run's final conclusion. The device re-walk is the human's.** |
| L-628 | #7.2 the real document picker | **DOING — the reading is done, the design is written (§3.1); NO code yet** |
| L-629 | #9 the weights in the IPA | **DOING — nothing written yet (§3.2)** |
| L-631 | the checklist's device column | **DOING — nothing written yet (§3.3)** |
| L-630 | the background import | **TODO — LAST, it collides with L-620 (§3.4)** |
| L-633 | the Swift-6 concurrency warnings | **TODO, low (§3.5)** |
| L-620 | the per-voice split | **THE OTHER LETO CHAT'S ROW — not yours** |
| L-621 / L-622 | the ranges / the demos | **REVIEW — pushed @da4a1c7, inside the green run; the device re-walk is the human's** |

**The two CI runs you must not misread:**

- `47293624288` (failure) and `47296377205` (failure) are the SAME,
  **pre-fix** tree: L-627's labelled `Slider` did not compile. Both are
  superseded by `47304422578` (success). Do not debug them.
- `47556302054` is the Learn-tab overlap fix (@1776c8e). Its build-ipa job is
  green; read the run's final conclusion for the rest.

---

## 3. THE ORDER TO WORK IN, WITH THE READING ALREADY DONE

### 3.1 L-628 — THE REAL DOCUMENT PICKER (7.2 + recommendation 3)

**THE ROOT CAUSE (read):** `ModelDownloadService.adoptFromDocuments(entry:)`
**SCANS** the app's Documents folder for a file whose SHA256 matches — there
is no picker at all, so the human can never choose a file and the button can
only say "no file in the Files container matches".

**WHAT IS ALREADY THERE (use it; do not re-invent):**

- `App/Sources/Features/Settings/ModelDownloadService.swift` —
  `adoptFromDocuments` (it MOVES the matching file into the cache),
  `Outcome` with `.alreadyCached` / `.downloaded` / `.verificationFailed(
  expected:actual:)` / `.failed(String)`. **The mismatch case already exists
  and the screen already renders it as "…was NOT cached".**
- `App/Sources/Features/Settings/SettingsScreens.swift` —
  `ModelsScreenModel` (`@MainActor`), `adoptFromFiles(_:)`, and
  `finish(name:outcome:)`; `ModelsScreen` renders the manifest-driven
  `downloadRows` with a "Download" and a **"Use file from Files"** button per
  row. (The screen ALSO carries a static `models` list — that one has no
  buttons; do not confuse the two.) This file does **not** import
  `UniformTypeIdentifiers` yet.
- **The repo's picker idiom:** `App/Sources/Features/Library/LibraryView.swift`
  — `.fileImporter(isPresented:allowedContentTypes:allowsMultipleSelection:)
  { model.handlePickerResult($0) }`. `ImportModel.handlePickerResult` treats a
  DISMISSED picker as not-an-error (`ImportFailure.cause(from:) != .cancelled`)
  and `openSetup` calls `url.startAccessingSecurityScopedResource()`.
- `SHA256.hexDigest(ofFileAt:)` (PitchLogic, `SHA256.swift`) streams a file in
  1 MB chunks; `SHA256.matches(computed:expected:)` is case-insensitive and
  never matches a malformed trust anchor.
- `ModelCache.cachedURL(for: entry)` is the canonical name
  (`<name>-<sha256 prefix 16>` under `Application Support/PitchNotes/Models/
  downloads`); `ModelCache.verifiedModelURL(named:)` is what the engine reads.
- `project.yml` already sets `UIFileSharingEnabled` and
  `LSSupportsOpeningDocumentsInPlace` (both `true`), so the app's own
  Documents folder is visible in Files as "On My iPhone → PitchNotes".

**THE DESIGN:**

1. **A picked file is COPIED, never moved.** It is the human's file — it may
   sit in iCloud Drive. (`adoptFromDocuments` may move: Documents is the
   app's own container.) Copy into a temporary file inside the app container,
   hash the copy, and only then move the verified COPY into the cache.
2. `ModelDownloadService.adopt(fileAt:entry:) async -> Outcome` — hold the
   security scope for the duration, verify against `entry.sha256`, cache under
   the canonical name, return `.verificationFailed` on a mismatch (the
   temporary copy is deleted; nothing is cached).
3. `ModelsScreen` gets ONE `.fileImporter` (a modifier sits on a view, not on
   a row): the row's button records WHICH model is the target, then presents.
   `allowedContentTypes: [.data]` — model files are `.onnx` / `.bin` with no
   UTType, and **the SHA256 is the gate, never the file extension.**
4. A dismissed picker says nothing. A picked file that is the wrong model is
   refused with the honest checksum message.
5. Keep `adoptFromDocuments` as the "it is already in the app's folder" route
   if you like — the picker is the fix for 7.2.
6. **A pure rule belongs in PitchLogic with a test** (the repo's
   pure-logic-first rule; run it in the Docker scratch loop): the adoption
   decision given a computed digest and a manifest entry — accept → the
   canonical name; anything else → refuse, never cache.

**ac:** the Models screen opens a REAL document picker for every manifest
model; the picked file is verified against the manifest's SHA256 and cached
under the canonical name; a file that does not match is REFUSED and stated,
never cached. **The SHA256 anchor is NOT weakened and an unknown or NC weight
set does not become ship-safe by being imported.**

### 3.2 L-629 — THE WEIGHTS IN THE IPA (item 9 + recommendation 2)

**THE RAILS ARE UNCHANGED (D-64 §4):** the weights NEVER enter git. **CI
DOWNLOADS them at BUILD time, verifies each against the manifest's SHA256, and
EMBEDS them in the app bundle.** The app prefers the bundled copy and falls
back to the one-time download. `Models/manifest.json` stays the trust anchor.

**FACTS READ FROM THE MANIFEST (six entries — embed only four):**

| name | declared size | tier | embed? |
|---|---|---|---|
| `swiftf0` | 135,090 B | MIT | **yes** |
| `silero-vad` | 2,327,524 B | MIT | **yes** |
| `htdemucs` | 83,994,361 B | **Tier B (D-30)** | **yes** |
| `basic-pitch` | **230,444 B** | **TIER C (D-46)** | **yes — in the SIDELOADED build only** |
| `test-blob` | 1,024 B | — | NO (a CI probe) |
| `http-probe` | 15,616 B | — | NO (a CI probe) |

**A discrepancy to know:** the previous handoff called `nmp.onnx` "~2 MB"; the
manifest declares **230,444 B**. Trust the manifest. Never hard-code a size.

- All four URLs are `https://huggingface.co/thesagezm/pitchnotes-models/
  resolve/main/…`.
- **`nmp.onnx` stays TIER C.** It rides along because the human ruled it
  (D-64 §4), in the UNSIGNED sideload build only; it is never "clean", never
  an App Store build (X-401 unchanged), and the in-app licenses screen keeps
  stating the NC provenance.

**THE PIECES (not yet read by this shift — read them before editing):**

1. `scripts/models/download.py` — the existing download + verify tool; reuse
   it in CI rather than writing a second verifier.
2. `.github/workflows/build.yml` (Leto-owned) — a download + verify step
   before the archive; a mismatch FAILS the build.
3. `project.yml` (Leto-owned) — the app target's resources. **Read how
   `Models/manifest.json` is wired today (X-207):** `ModelCache.
   bundledManifestData()` is deliberately LAYOUT-AGNOSTIC because XcodeGen can
   land a `sources:` entry at the bundle root OR under a folder — the weights
   lookup must cope with the same two shapes, or you use a folder reference
   and say so.
4. `ModelCache.verifiedModelURL(named:)` in `ModelDownloadService.swift` —
   the "bundled first" branch.
5. The Models screen's rows should say "Bundled with this build" when the
   bundled copy is present — never "Downloaded".

> **SUPERSEDED BY D-72 (2026-12-13).** This handoff describes L-629's
> build-time embed. The human has since ruled the other way — the weights are
> NOT preinstalled; they are downloaded once from the **Models section** (each
> row links its source), verified there against the manifest's SHA256, cached,
> and never needed again. The locator order is now **cache → bundle → nil**
> (not "bundled first"), the CI download+embed steps are gone, and the rows
> say "Not downloaded yet." until they are fetched. The rail is unchanged:
> the weights never enter git, and the TIERS (`nmp.onnx` Tier C per D-46,
> `htdemucs` Tier B per D-30) are unchanged by where a weight lives.

**Do L-628 before this one:** both edit `ModelDownloadService.swift`.

### 3.3 L-631 — THE CHECKLIST'S DEVICE COLUMN

`Docs/VERIFICATION-CHECKLIST.md` gets the human's verdict for every item they
walked. The verdicts are verbatim in the 12-04 handoff §1 and ruled in D-64:
PASS 1, 2.1–2.10, 3.1–3.6, 3.9–3.10, 4.1–4.2, 4.5, 4.7, 6.4, 7.1, 7.3, 7.4, 8;
**FAIL 3.7–3.8, 4.3–4.4, 4.6, 4.8, 4.9, 5.1, 5.2–5.12, 7.2, 7.5**; NV 6.1–6.3,
7.6. **Add the SECOND report** (the Learn tab's overlapping texts — L-632).
Every FAILED item names the row that owns the fix; the "what is proven" table
no longer claims a CI verdict where the device says otherwise (7.5's old "CI"
verdict was wrong about the control itself — it did not exist). Line 166 is
item 7.2. **Record what the human OBSERVED — never a measurement nobody took.**

### 3.4 L-630 — THE HONEST BACKGROUND IMPORT (recommendation 1) — LAST

The import already continues while the user navigates (it is an async task,
not a modal) and must KEEP doing so; **PLUS** a `BGProcessingTask`
registration so iOS can grant it time when the app is backgrounded; **PLUS**
an honest caption ("the import continues while you use the app; if iOS
suspends the app, re-open it and the import resumes from its last completed
stage"). **A fully resumable stage-by-stage import is a FOLLOW-UP row, not a
claim** — iOS decides how long a background task runs.

**A TRAP TO KNOW BEFORE YOU TOUCH IT:** `project.yml` sets
`UIBackgroundModes` to EXACTLY `[audio]`, and the comment above it says the
build-ipa verify step guards that list against drift in BOTH directions (the
speechnotes precedent). A `BGProcessingTask` needs the `processing` mode — so
L-630 must ADD that value AND update the guard **in the same change**, as a
deliberate recorded decision (both are Leto-owned files). Read the verify
step in `.github/workflows/build.yml` before editing either; a build that
goes red there is the guard doing its job, not a bug to work around.

**It collides with the L-620 chat (§1) — fetch first, keep the diff small.**

### 3.5 L-633 — LOW, ANY TIME

The failing build's log printed three Swift-6 diagnostics (warnings under
`SWIFT_VERSION 5.0`): `LearnSessionModel.swift:720/721/725` ("captured var
'self' in concurrently-executing code"), `LearnView.swift` (the
`extension LearnSessionModel: Identifiable` conformance), and
`SessionFrameProducer.swift:102/109` (`lock` / `unlock` in an async context).
Pre-existing code; they did not break the build; **not re-checked against the
green run** (that job's log would not fetch from this box). Line numbers have
shifted since. Fix them the way Swift 6 wants and compile-proof in CI.

---

## 4. THE FACTS YOU MAY RELY ON

- **The five root causes are READ and RULED (D-64 §2)** — do not re-diagnose.
- **The Learn-tab overlap's root cause is a LAYOUT CRUSH** (L-632): the column
  was taller than the screen and not scrollable, so the ribbon canvas — its
  one flexible view — collapsed, and every octave label was drawn at one y.
- **The mixer's pure model is correct** (20 green tests) — the bugs were the
  AUDIO layer and the UI's words.
- D-8: voice stems MONO, INSTRUMENTAL STEREO. D-9: two-stem separation always
  runs; a near-silent instrumental ⇒ no `stems/INSTRUMENTAL.m4a`.
- C-8's progress bands: decode [0, 0.05], separate [0.05, 0.90], assemble
  [0.90, 1.0] — GLOBAL and MONOTONIC. C-2.2: a bundle is complete IFF it
  carries a parseable `song.json`; the publish is ATOMIC.
- C-1: Part raw values are stable forever; `sortOrder` is DISPLAY order.
- The app's bundle root: `Application Support/PitchNotes/Bundles`.
- M4 is CLOSED (`m4` tagged). M5 is OPEN.

---

## 5. THE FINAL ANSWER TO THE HUMAN MUST CARRY

What is now CI-proven (L-623…L-627, L-632 compile and the pure rules are
green) versus what only THEY can prove (everything that makes a sound); the
FILE ask (a real picker now — or, until L-628 lands, Finder → On My iPhone →
PitchNotes); the WEIGHTS ask in the manifest's own numbers; and **"is that
Smule-shaped?" — NO: it is a single-part scrolling note highway with the live
pitch trace.** Never a device number nobody measured.

*Affects: QUEUE.md rows L-628…L-633, `Docs/VERIFICATION-CHECKLIST.md`,
`project.yml`, `.github/workflows/build.yml`,
`App/Sources/Features/Settings/{SettingsScreens,ModelDownloadService}.swift`.*
