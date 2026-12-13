# VERIFICATION CHECKLIST — everything the human should test before M5 continues

**Written 2026-12-03 by Leto (D-62 §1 names this doc explicitly; the human
asked for it in plain words: "Give me a master list of all features am
supposed to verify work before we continue").**

**UPDATED 2026-12-05 by Leto (L-631, D-64): the FIRST DEVICE TRIP's verdicts
are in the DEVICE column of every table.** The human walked this list on a
real iPhone on 2026-12-03/04 and reported twice since.

---

## 0. READ THIS FIRST — THE STATUS OF EVERYTHING BELOW

### 0.1 THE FIRST DEVICE TRIP HAS HAPPENED — AND IT OVERRULES CI

The human walked this list on a real iPhone (2026-12-03/04) and reported
PASS / FAIL / NV per item. **A device verdict is the truth: where it disagrees
with the "CI" column, the device wins (D-64 ruling 1).** The trip found
defects no CI job could have — **the graded session could not start, the
mixer's loop and mute/solo never touched the audio, the latency calibration
had no control at all, and the Learn tab's tuner was the mock singer.**

**What this doc records is exactly what the human reported — a verdict and
their words. It is NOT a measurement.** No device number was taken on that
trip (no RTF, no RSS, no thermal reading, no latency figure), so none appears
here (D-51 §5). Every number in `Docs/BENCHMARKS.md` is still a RUNNER or
dev-box number.

### 0.2 HOW TO READ THE VERDICT COLUMNS

| Verdict | Meaning |
|---|---|
| **CI** | Proven by a CI job on the GitHub runner (compile + pure-logic tests). NOT proof of a device. |
| **LOCAL** | Proven in the local Docker `swift:6.1` loop on this Linux box (pure logic only). |
| **DEVICE PASS** | The human walked it on a real iPhone and it worked. |
| **DEVICE FAIL** | The human walked it and it did NOT work. The cell names the QUEUE row that owns the fix. |
| **DEVICE NV** | Not verified on the device: the human did not reach it, or did not report it. |
| **NOT PROVEN** | Known gap, stated honestly. |

**A fix that is green in CI is NOT a device pass.** Every DEVICE FAIL stays a
fail on this list until the human re-walks it on a current build (D-51 §5 —
CI cannot hear the loop, the mixer, or the microphone).

### 0.3 WHAT IS PROVEN, IN ONE TABLE

| Area | Compile (CI) | Pure logic (CI/local) | On a device (the 2026-12-03/04 trip) |
|---|---|---|---|
| Import pipeline (decode → separate → assemble) | YES | YES (EngineCore 359 tests) | **PASS** — 2.1–2.10, as reported |
| Note tracker (basic-pitch → note tracks) | YES | YES + the real-model spike | **FAIL** — 3.7/3.8: everything came out as "vocals", no voice was split; the note tracks were called "very behind/poor" |
| Mixer (S/M/faders/seeker/loop) | YES | YES | **FAIL** — 4.3, 4.4, 4.6, 4.8, 4.9 (4.1, 4.2, 4.5, 4.7 passed) |
| Grading (notes → grade) | YES | YES (the scoring suite, 77 methods) | **NOT REACHED** — the session could not start (5.1) |
| Session UI (the highway + the trace) | YES | YES (20 rules) | **NOT REACHED** — the same gate (5.1) |
| Offline / airplane mode | n/a | n/a | **PASS, as reported** — "8 pass" (not itemised; see the note on 8.1) |
| Model download + SHA256 | YES (the manifest tests) | YES | **PASS** for the download (7.1). **FAIL** for "use file from Files" (7.2) |

### 0.4 THE THREE THINGS THAT WILL BITE FIRST

1. **THE MODELS.** The app needs `htdemucs` (83,994,361 B) and `nmp.onnx`
   (230,444 B) — the sizes the MANIFEST declares. (This doc used to say
   "~2 MB" for `nmp.onnx`; that was wrong — trust the manifest, never a
   hard-coded size.) **Device status:** the download was walked and passed
   (7.1); the note tracks it produced were reported "very behind/poor" and
   nothing was split by voice (3.7). The basic-pitch model's on-device speed
   is unmeasured.
2. **`nmp.onnx` IS TIER C (D-46).** It was trained on MAESTRO + MedleyDB-pitch
   (CC BY-NC-SA 4.0) ⇒ **study / sideload only**. It may NEVER ship in a
   commercial build (X-401), and **no sign-off promotes it**. It is never
   called "clean". The app's licenses screen says so — and the human walked
   that line: 7.3 passed on the device.
3. **THE SEPARATION IS A BEST EFFORT.** A cappella that leaks into the
   instrumental stem, a voice that bleeds across parts — the design expects
   bleed (focus mixes, confidence, note-track grading, score alignment). Do
   not expect a perfect 5-way split; nothing in the product claims one.

---

## 1. GETTING A FILE ONTO THE PHONE (do this first — everything else needs it)

The app declares **MP3, FLAC, WAV and M4A** as `CFBundleDocumentTypes` with
`LSHandlerRank: Alternate`, and it exposes its Documents folder
(`UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`).

**Two ways:**

1. **Finder / USB (the reliable one):** connect the iPhone → Finder → the
   device → **On My iPhone → PitchNotes** → drop the file into the app's
   folder. Then in the app: **Library → + → pick the file**. (The file picker
   also shows the app's own Documents folder.)
2. **The document picker directly:** Library → + → "On My iPhone → PitchNotes"
   → the file.

**Check:** the file appears; the import starts; a progress bar moves; the song
lands in the Library with its real title.

**DEVICE (2026-12-03/04): PASS** — the human reported "1 pass".

---

## 2. THE IMPORT FLOW (L-601, L-611, L-612, L-613, L-618)

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 2.1 | Import a file with free space on the phone | **NO "storage full"** — the pre-flight measures the APP CONTAINER's volume, not the picked file's (L-601) | CI + LOCAL | **PASS** |
| 2.2 | Import when the free space really is low | An honest refusal naming the free space | CI | **PASS** |
| 2.3 | The setup sheet: "Remove instruments" ON/OFF | ON = the separator runs; OFF = **bypass** (no model needed, one mono vocal stem, `hasInstrumental = false`) (L-611) | CI (EngineCore) | **PASS** |
| 2.4 | The setup sheet: "Thermal regulator" ON/OFF | OFF = the chunked driver NEVER waits; the copy states the trade (L-612) | CI | **PASS** |
| 2.5 | Import an A CAPPELLA song with the bypass ON | One vocals part, no instrumental, no crash | CI | **PASS** |
| 2.6 | Import with the bypass OFF | Separation runs, the instrumental stem appears | CI + the separation spike | **PASS** |
| 2.7 | The progress indicator during import | A determinate bar over the C-8 bands (decode 0–0.05, separate 0.05–0.90, assemble 0.90–1.0) with a line naming the stage (L-618, L-613) | CI | **PASS** |
| 2.8 | Cancel an import | NO partial bundle, NO residue (C-2.2 atomic publish) | CI | **PASS** |
| 2.9 | A long import on a warm device | The progress keeps moving; the device's own thermal protection still applies | — | **PASS** (as reported — no thermal reading was taken) |
| 2.10 | The done screen | What ACTUALLY happened: "Imported as-is — no separation was run" / "separated" / the note-track outcome and WHY (no model ⇒ no notes) | CI | **PASS** |
| 2.11 | **Put the import screen away mid-import** (L-630) | The import KEEPS RUNNING while you use the rest of PitchNotes; the Library banner shows the stage and percent and [Show] brings the screen back; an import that finishes or fails while the sheet is away STAYS on the banner until you open it; + does nothing while an import runs | CI (compile + the pure rule `ImportContinuation`, 24 tests) | **NOT WALKED — a NEW item (the human's recommendation 1); L-630 landed 2026-12-05** |
| 2.12 | **Leave the app mid-import** (L-630) | The app ASKS iOS for time — a background assertion when it leaves the foreground plus ONE `BGProcessingTask` held only while an import is alive. iOS decides how long it continues; the app never names a duration. If iOS CLOSES PitchNotes the import is lost, and nothing partial is saved (C-2.2) | — (the decision rule is tested; iOS's answer is a device fact) | **NOT WALKED — and only your device can answer it (D-51 §5): whether a sideloaded install is ever granted a processing wake is UNMEASURED. The import must be correct without it: for a song you care about, keep the app on screen** |

---

## 3. THE LIBRARY + THE BUNDLE INSPECTOR (L-617, L-620, L-621, L-622)

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 3.1 | The library with songs on the phone | ONLY the real songs — **no demo rows** (L-617) | CI | **PASS** |
| 3.2 | The library with nothing imported | An honest empty state that says how to get a file onto the phone | CI | **PASS** |
| 3.3 | A real song's inspector | **NO demo entries** — no "demo mock tracks", no demo score, and the UltraStar export NEVER falls back to synthetic notes (L-622) | CI (compile) | **PASS** |
| 3.4 | The Learn tab with a real song imported | The **demo session is GONE**; the tab points at Library → the song → "Learn this song" (L-622) | CI (compile) | **PASS** |
| 3.5 | The inspector's "Piano roll & vocal ranges" | The per-part piano roll, the confidence shading, the unison badges and the **per-song range calibration** (L-621) | CI (compile) | **PASS** |
| 3.6 | The Learn tab's "Vocal ranges" card | Every voice part's contract range — the same table the tuner draws and the assignment engine scores against (L-621) | CI (compile) | **PASS** — but see §13: a later report said the Learn tab's texts overlap (L-632) |
| 3.7 | **THE PER-VOICE SPLIT** — import a barbershop song with the voice set set to quartet/quintet | The bundle carries **T1, T2, (Baritenor,) Baritone, Bass** with their own note tracks and their own lanes in the mixer + learner (L-620) | — | **FAIL — L-620.** "everything is being taken as vocals and is not being seperated based on the voice e.g T1" |
| 3.8 | The per-voice stems (L-620) | **HONEST EXPECTATION:** a best-effort pitch-tracked isolation or a guide stem — audible bleed is EXPECTED and the UI says which one you are hearing. It is NOT an "isolated voice" (D-63 §4). | — | **FAIL, reported with 3.7 — L-620.** No voice parts were produced, so there were no per-voice stems to hear. |
| 3.9 | The inspector's parts list | Every part's stem + notes + confidence, as declared in `song.json` | CI | **PASS** |
| 3.10 | Delete a song | The row's progress indicator, then the song is gone; the original file you imported is NOT touched (L-618) | CI (compile) | **PASS** |

---

## 4. THE MIXER (L-614, L-615, L-616)

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 4.1 | The dB values at first load | The displayed dB MATCHES the rendered gain from the first frame (L-616 — `prepare()` now applies the gains) | CI | **PASS** |
| 4.2 | The default focus | The vocals (or the first voice part) at full level, the others at −12 dB — never the instrumental by accident | CI | **PASS** |
| 4.3 | **M (mute) and S (solo)** | M and S are **INDEPENDENT**; a fader move NEVER unmutes; the resolution order is MUTE → EFFECTIVE SOLO → FADER (L-615) | CI (11 tests) | **FAIL — L-625.** "pressing mute for one track mutes both". Reported with it: "moving the fader for the unmuted track resumes the unmuted track without resuming the muted one" |
| 4.4 | The S button's lit state | It lights on the **effective** solo state (a muted part is not "soloed") | CI | **FAIL — L-625.** "pressing S activates the mute button" |
| 4.5 | The preset picker | "Custom" appears once you move a fader — a press does NOT force the preset back | CI | **PASS** |
| 4.6 | **The seeker/slider** | It tracks the AUDIO CLOCK exactly; it does not drift, restart or loop on its own (L-614) | CI | **FAIL — L-624.** The seeker restarts after the 10 s mark; the first play progresses and finishes but the slider alone loops at 10 s; on replay both song and slider restart at 10 s; the loop acts as a play/pause button; "it currently cannot play with loop off" |
| 4.7 | Dragging the seeker | The audio jumps ONCE on the finger lift (no audible restart) | CI | **PASS** |
| 4.8 | The region loop | The segment ends AT the loop's end; no phantom loop | CI | **FAIL — L-624.** "the region loop loops the seeker, not the audio"; the loop-off button does not work |
| 4.9 | The audio + the sliders together | What you hear matches what the sliders show | — | **FAIL — L-624.** With the 10 s loop on the slider is inaccurate; loop-off only happens when you drag the slider |

---

## 5. THE LEARNER SESSION (L-619 + the M4 scoring gate)

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 5.1 | Start a graded session from a real song | The READY sheet: the part picker, the tolerance, the count-in | CI (compile) | **FAIL — L-623.** "the graded session's Start is greyed out; no part picker, no tolerance, no count-in" |
| 5.2 | **The note highway** | The reference notes SCROLL under a fixed playhead (90 px/s, the playhead at 30% — the tuner's own geometry) (L-619) | CI (compile) + 20 rule tests | **FAIL / NV — not reachable.** The session could not start (5.1). Reported as "5.2–5.12 fail/NV". |
| 5.3 | **The live pitch trace** | Your live pitch as a line over the bars, in the tuner's colours (in tune / flat / sharp) | CI (compile) | **FAIL / NV — not reachable** (5.1) |
| 5.4 | A gap in the trace | A **BREAK**, never an interpolated pitch — the app never draws a pitch you did not sing | CI (rule test) | **FAIL / NV — not reachable** (5.1) |
| 5.5 | A note you never sang | An **EMPTY (hollow)** bar; a note you sang out of tolerance stays a miss-coloured bar | CI (rule test) | **FAIL / NV — not reachable** (5.1) |
| 5.6 | The bars' colours | Hit / miss / not sung — and a LEGEND, because colour never carries the meaning alone | CI (compile) | **FAIL / NV — not reachable** (5.1) |
| 5.7 | The count-in | The ring counts you in; arming is not a long operation | CI | **FAIL / NV — not reachable** (5.1) |
| 5.8 | The grade | The numeral, the accuracy, the heatmap strip and the weakest phrases; the per-note markers row stays as the readable text list | CI (the scoring suite) | **FAIL / NV — not reachable** (5.1) |
| 5.9 | The transposition | The key shift moves the reference AND the highway together (C-20) — the highway is the grader's own view | CI (rule test) | **FAIL / NV — not reachable** (5.1) |
| 5.10 | The latency offset | The trace sits at the latency-corrected time; the badge shows the calibration state | CI (rule test) | **FAIL / NV — not reachable** (5.1) |
| 5.11 | The history | The session is saved, listed, and its trend is plotted (the history load shows a progress indicator) | CI (compile) | **FAIL / NV — not reachable** (5.1) |
| 5.12 | **Sing for real** | The end-to-end loop: mic → pitch → grade → history | — | **FAIL / NV — not reachable** (5.1) |

---

## 6. THE TUNER, THEORY + EAR TRAINING

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 6.1 | The tuner ribbon | The live pitch ribbon with the reference band and the follow window | CI + the ribbon spike | **NV.** And see 7.5: what the Learn tab showed was the MOCK singer, not the microphone (L-626). A later report: its texts overlapped (§13, L-632). |
| 6.2 | The theory tab | The pitch-class/chord theory over a song (M5 — L-501 ruled, J-501/J-505 still TODO) | — | **NV — NOT LANDED** |
| 6.3 | The ear-training tab | The exercises (M5 — still TODO) | — | **NV — NOT LANDED** |
| 6.4 | The mic permission prompt | Asked at the right moment, with a plain explanation | CI (compile) | **PASS** |

---

## 7. THE SETTINGS (models, storage, grading)

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 7.1 | **Settings → Models** | Download `htdemucs` (83,994,361 B) and `nmp.onnx` (230,444 B) with a determinate progress bar; the SHA256 is verified; a corrupt file is refused (L-618) | CI (the manifest tests) | **PASS** |
| 7.2 | "Use the file from Files" | The indeterminate spinner (it reads and checksums the file — a 0% bar would lie) (L-618) | CI (compile) | **FAIL — L-628.** Reported "NV/fail": the button never opened a picker. (On the build that was walked, the button only SCANNED the app's own folder — there was no picker to open.) |
| 7.3 | The model's license line | The NC provenance of `nmp.onnx` is stated — **never "clean"** (D-46/D-53) | CI | **PASS** |
| 7.4 | **Settings → Storage** | The on-disk total, the delete-all with a determinate bar, and the clean-up with an indeterminate spinner (L-618) | CI (compile) | **PASS** |
| 7.5 | **Settings → Grading** | The tolerance (±50 / ±25 / ±10), the octave-equivalence toggle, the onset grace, the latency calibration | CI | **FAIL — L-626 + L-627.** The latency calibration "does not work neither in settings nor in learn tab (shows mock engine — need the real thing — no demos)". **The "CI" this row used to carry was WRONG about the control itself: no latency control existed in the app.** |
| 7.6 | A deleted model | The app says which features are unavailable instead of failing silently | CI | **NV** |

---

## 8. THE OFFLINE / AIRPLANE-MODE PROMISE (the product's hardest constraint)

The human reported this section as **"8 pass"**. It was not itemised, so the
same verdict is recorded on all four rows. **One honest caveat:** row 8.1
expects "import + **sing**" in airplane mode, and the session could not start
on that trip (5.1) — so 8.1's "sing" half could not have been exercised and
needs a re-walk with the session.

| # | Check | Expected | CI / local | DEVICE (2026-12-03/04) |
|---|---|---|---|---|
| 8.1 | Airplane mode ON, then import + sing | Everything works: decode, separation, transcription, grading. **No network call, no server, no upload, no analytics.** | — | **PASS, as reported ("8 pass")** — the "sing" half still needs a walk (5.1 failed on that trip) |
| 8.2 | Watch the network while using the app | The ONLY network traffic is the ONE-TIME model download. Nothing else. | — | **PASS, as reported ("8 pass")** |
| 8.3 | The app's storage + privacy | "No data collected"; the stems never leave the phone | CI (the manifest) | **PASS, as reported ("8 pass")** |
| 8.4 | A model already downloaded | The app never asks for it again | CI | **PASS, as reported ("8 pass")** |

---

## 9. THE FILE ASK + THE WEIGHTS ASK (the two things the human asked in writing)

**THE FILE ASK — how to get a song onto the phone:**
MP3 / FLAC / WAV / M4A are all declared `CFBundleDocumentTypes` with
`LSHandlerRank: Alternate`. Copy the file into the app's Documents folder over
USB/Finder (**On My iPhone → PitchNotes** — the app exposes Documents via
`UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`), then import it
from the document picker (Library → +). **Walked on the device: PASS (1).**

**THE WEIGHTS ASK — what the app needs, and its license status:**

| Model | Size (the manifest) | What it does | Tier |
|---|---|---|---|
| `htdemucs` | 83,994,361 B (~84 MB) | Removes the accompaniment | **Tier B** — ship with recorded risk + human sign-off before any commercial/App Store distribution |
| `nmp.onnx` (basic-pitch) | 230,444 B | The note tracker (the reference notes you sing against) | **Tier C (D-46)** — **study / sideload ONLY.** Trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0). It may **NEVER** ship in a commercial build (X-401) and **no sign-off promotes it**. **Never call it clean.** |

Neither is ever in git. On the build that was walked, both were downloaded in
**Settings → Models** (7.1 passed on the device).

**THE HUMAN'S 2026-12-04 INSTRUCTIONS ON MODELS (D-64 rulings 4 and 5):**

- **"add all necessary weights in the app for now. i expect the basic pitch"**
  — and "any tierr C items that need my approval you can put in the app for
  now". ⇒ **L-629** did that: the weights rode INSIDE the app, so it worked
  offline from the first launch with no download step. **SUPERSEDED BY D-72
  (2026-12-13):** the human then ruled the other way — *"going forward the
  weights/models/sourcefiles that are needed should be linked(weblink/source)
  to the download in the models section... coming preinstalled is making the
  ipa bigger than it needs to be"*. So the DEFAULT build now ships **no**
  weights: each model is downloaded once from the **Models section** (every
  row links its source), verified there against the manifest's SHA256, cached,
  and never needed again — airplane mode works from then on. **The rail is
  unchanged:** they never enter git; `nmp.onnx` stays **Tier C** — never
  "clean", never an App Store build — and `htdemucs` stays Tier B.
- **"for tier B and other files with strict permisions we will need add the
  ability to import the files... so people can use them personally
  afterwards"** ⇒ **L-628:** the Models screen opens a real document picker;
  the chosen file is verified against the manifest's SHA256 exactly as a
  download is, and a file that does not match is refused, never cached.

---

## 10. THE HONEST ANSWER TO "is that Smule-shaped?"

**NO — it was not, and it is not.** The session screen used to be a header, a
count-in ring, a row of dots and a results block. What it is NOW (L-619) is a
**single-part scrolling note highway with the live pitch trace** — the
reference notes scrolling under a fixed playhead with your sung pitch drawn
over them, reusing the tuner's own geometry and the tuner's own colour
mapping. **It is a singing screen, not a karaoke game.** There is no scrolling
lyrics line, no video, no duet mode, no scoring of other singers, no social
layer, and no plan to add them.

**DEVICE (2026-12-03/04), item 10 of the human's report:** "good upgrade dots
where terible. It should be able to keep track of the singing on top of the
songs on singing which is displayed". The row that owns it is **L-619** (the
highway + the live trace). **Which build the human had is not recorded**, and
the session could not be reached on that trip (5.1) — so this item needs a
re-walk on a current build, with the session started.

---

## 11. WHAT IS STILL NOT TRUE — THE HONEST LIST

- **No device NUMBER exists.** The first trip produced verdicts, not
  measurements: on-device RTF, peak RSS, thermal behaviour and latency are
  still unmeasured (D-51 §5).
- **Every DEVICE FAIL above is still open until the human re-walks it**
  (§12). Most of the fixes are green in CI — which is not a device pass.
- The **basic-pitch model's quality was reported poor** ("note tracks is
  curently very behind/poor") and **no voice was ever split** (3.7 — L-620).
- The **per-voice split (L-620) is WIP**: the pure rules are landed and
  green, the import wiring is not, and the per-voice stems will carry audible
  bleed (they are a best-effort isolation or a guide — never "an isolated
  voice").
- **M5 (theory + ear training) is not built** — L-501's rulings are in, the
  feature rows (J-501…J-505, P-501…P-503) are not (6.2, 6.3).
- The **Tier B sign-off** (htdemucs, dettatto) is still an outstanding human
  action.
- **X-401** (the commercial replacement for the Tier C weights) is still open.

---

## 12. THE RE-WALK LIST — what to walk again, and on what

Each row below was a DEVICE FAIL. The status column is a snapshot from
2026-12-05 — **the live status is the row in `QUEUE.md`.** None of these is a
device pass until the human says so.

| Walk this | The row that owns the fix | What the fix is | CI status on 2026-12-05 |
|---|---|---|---|
| **5.1** — then 5.2–5.12 and 6.1, which were behind it | L-623 | The graded session can START: the two-stem VOCALS track is a song to sing against | GREEN 9/9 (47304422578@107ffca) |
| **4.6, 4.8, 4.9** — the seeker and the region loop | L-624 | Arming or clearing the loop re-cuts the AUDIO schedule, in both directions | GREEN 9/9 (same run) |
| **4.3, 4.4** — mute and solo | L-625 | Every lane's gain is re-applied; a solo-silenced lane reads "silenced by solo", never "muted" | GREEN 9/9 (same run) |
| **7.5** — "shows mock engine" | L-626 | The tuner listens to the REAL microphone by default | GREEN 9/9 (same run) |
| **7.5** — the calibration | L-627 | A real latency control, in Settings → Audio and in the Learn tab | GREEN 9/9 (same run) |
| **7.2** — "Use file from Files" | L-628 | A real document picker; the picked file is checksum-verified | Pushed @807e399 — its compile proof is run 47561068430; read the row |
| **The Learn tab's texts** (§13) | L-632 | The column scrolls; the ribbon keeps its height; no two labels are drawn at one y | GREEN 9/9 (47556302054@1776c8e) |
| **3.7, 3.8** — the per-voice split | L-620 | The import produces T1 / T2 / … note tracks | The other Leto chat's row — read the row |
| **8.1's "sing" half** | rides with 5.1 | — | — |
| **Item 10** — the highway and the live trace | L-619 | The scrolling note highway + the live pitch trace | GREEN 9/9 (47130137396@85fa172) |
| **2.11 / 2.12 — the import in and out of the foreground** (NOT a reported failure: this is the human's recommendation 1, new in this build) | L-630 | The sheet can be put away without cancelling; a Library banner carries the progress and the outcome; the caption names no duration and promises no resumption | Push 1 @147301e — its first run 47568877255 was RED on ONE retyped selector (this chat's slip; fixed @1ccf276, one line). **Compile proof: run 47570917969@d2acd7e, GREEN 9/9 — build-ipa included — the L-630 tree rides inside it.** **Push 2 (asking iOS for time: `[audio, processing]` + the guard, D-65) IS PROVEN TOO: run 48187940538@df088cf, GREEN 9/9 (build-ipa included), and its build-ipa log prints the two guard proof lines — "Archived UIBackgroundModes: audio,processing" and "Archived BGTaskSchedulerPermittedIdentifiers: com.thesagezm.pitchnotes.import-processing". On the build you install from that run, the background modes are exactly `[audio, processing]` and the permitted task identifier is the one the app registers.** **NOT device-verified (D-51 §5)** |

**Until the L-628 build is installed,** a model file still reaches the phone
the way the walked build did it: download it on a computer, drop it into
**Finder → On My iPhone → PitchNotes**, then tap "Use file from Files". On
that build the button does NOT open a picker: it scans that folder and adopts
a file whose checksum matches (that route was never walked on a device). On
the L-628 build the same button opens a picker, and the file can be anywhere
— including that same folder.

---

## 13. THE SECOND REPORT (2026-12-04) — THE LEARN TAB'S TEXTS OVERLAP

**The human's words:** "fix overlapping text in the learn tab... texts are
overlapping".

**What was found when it was read (L-632):** not a font — a LAYOUT CRUSH. The
Learn tab's column (the tuner, the graded-session card and the seven-row
vocal-ranges card) is taller than a phone screen and was not scrollable, so
its one flexible view — the ribbon canvas — was squeezed towards zero height.
At that height every octave label (C2, C3, C4…) was drawn at the same place,
so the note names printed on top of each other. A second, horizontal overlap
sat in the controls below it.

**What landed (@1776c8e):** the column scrolls, the ribbon keeps a minimum
height, the canvas never draws two octave labels closer than their own height,
and the source picker and the demo menu sit on separate rows.

**Status: CI-GREEN 9/9 (47556302054@1776c8e) — NOT device-verified.** This
item passed on the first trip (3.6) and failed in the later report; both are
recorded. The human's phone decides it.

---

*Affects: `Docs/VERIFICATION-CHECKLIST.md`, QUEUE.md rows L-623…L-633, D-46,
D-51, D-53, D-56, D-62, D-63, D-64. Written by Leto, 2026-12-03; the DEVICE
column added 2026-12-05 (L-631).*
