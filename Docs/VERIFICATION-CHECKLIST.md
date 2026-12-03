# VERIFICATION CHECKLIST — everything the human should test before M5 continues

**Written 2026-12-03 by Leto (D-62 §1 names this doc explicitly; the human
asked for it in plain words: "Give me a master list of all features am
supposed to verify work before we continue").**

---

## 0. READ THIS FIRST — THE STATUS OF EVERYTHING BELOW

### 0.1 NOTHING ON THIS LIST IS DEVICE-VERIFIED. NOT ONE THING.

**No feature in PitchNotes has ever been walked on a real iPhone.** M2, M3 and
M4 are all NOT device-verified (D-51 §5: no device number may ever be
fabricated). Every number in `Docs/BENCHMARKS.md` is a RUNNER or dev-box
number. The CI runs prove the code COMPILES and that the pure logic passes its
tests — they prove nothing about the microphone, the speaker, the thermals,
the file importer or the model download on a real phone.

⇒ **This list is the human's job.** It is the first device trip.

### 0.2 HOW TO READ THE VERDICT COLUMN

| Verdict | Meaning |
|---|---|
| **CI** | Proven by a CI job on the GitHub runner (compile + pure-logic tests). NOT proven on a device. |
| **LOCAL** | Proven in the local Docker `swift:6.1` loop on this Linux box (pure logic only). |
| **DEVICE** | Proven on a real iPhone. **NOBODY HAS DONE THIS YET.** |
| **NOT PROVEN** | Known gap, stated honestly. |

### 0.3 WHAT IS PROVEN, IN ONE TABLE

| Area | Compile (CI) | Pure logic (CI/local) | On a device |
|---|---|---|---|
| Import pipeline (decode → separate → assemble) | YES | YES (EngineCore 359 tests) | **NO** |
| Note tracker (basic-pitch → note tracks) | YES | YES + the real-model spike | **NO** |
| Mixer (S/M/faders/seeker/loop) | YES | YES | **NO** |
| Grading (notes → grade) | YES | YES (the scoring suite, 77 methods) | **NO** |
| Session UI (the highway + the trace) | YES | YES (20 rules) | **NO** |
| Offline / airplane mode | n/a | n/a | **NO** |
| Model download + SHA256 | YES (the manifest tests) | YES | **NO** |

### 0.4 THE THREE THINGS THAT WILL BITE FIRST

1. **THE MODELS.** The app needs `htdemucs` (~84 MB) and `nmp.onnx` (~2 MB).
   Without them the import cannot remove instruments and cannot write note
   tracks — and **the basic-pitch model has NEVER been run on a device**: the
   weight onboarding, the on-device RTF and a real `notes/VOCALS.json` inside
   an actual import are all unverified.
2. **`nmp.onnx` IS TIER C (D-46).** It was trained on MAESTRO + MedleyDB-pitch
   (CC BY-NC-SA 4.0) ⇒ **study / sideload only**. It may NEVER ship in a
   commercial build (X-401), and **no sign-off promotes it**. It is never
   called "clean". The app's licenses screen says so.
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

---

## 2. THE IMPORT FLOW (L-601, L-611, L-612, L-613, L-618)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 2.1 | Import a file with free space on the phone | **NO "storage full"** — the pre-flight measures the APP CONTAINER's volume, not the picked file's (L-601) | CI + LOCAL |
| 2.2 | Import when the free space really is low | An honest refusal naming the free space | CI |
| 2.3 | The setup sheet: "Remove instruments" ON/OFF | ON = the separator runs; OFF = **bypass** (no model needed, one mono vocal stem, `hasInstrumental = false`) (L-611) | CI (EngineCore) |
| 2.4 | The setup sheet: "Thermal regulator" ON/OFF | OFF = the chunked driver NEVER waits; the copy states the trade (L-612) | CI |
| 2.5 | Import an A CAPPELLA song with the bypass ON | One vocals part, no instrumental, no crash | CI |
| 2.6 | Import with the bypass OFF | Separation runs, the instrumental stem appears | CI + the separation spike |
| 2.7 | The progress indicator during import | A determinate bar over the C-8 bands (decode 0–0.05, separate 0.05–0.90, assemble 0.90–1.0) with a line naming the stage (L-618, L-613) | CI |
| 2.8 | Cancel an import | NO partial bundle, NO residue (C-2.2 atomic publish) | CI |
| 2.9 | A long import on a warm device | The progress keeps moving; the device's own thermal protection still applies | **NOT PROVEN** (device) |
| 2.10 | The done screen | What ACTUALLY happened: "Imported as-is — no separation was run" / "separated" / the note-track outcome and WHY (no model ⇒ no notes) | CI |

---

## 3. THE LIBRARY + THE BUNDLE INSPECTOR (L-617, L-620, L-621, L-622)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 3.1 | The library with songs on the phone | ONLY the real songs — **no demo rows** (L-617) | CI |
| 3.2 | The library with nothing imported | An honest empty state that says how to get a file onto the phone | CI |
| 3.3 | A real song's inspector | **NO demo entries** — no "demo mock tracks", no demo score, and the UltraStar export NEVER falls back to synthetic notes (L-622) | CI (compile) |
| 3.4 | The Learn tab with a real song imported | The **demo session is GONE**; the tab points at Library → the song → "Learn this song" (L-622) | CI (compile) |
| 3.5 | The inspector's "Piano roll & vocal ranges" | The per-part piano roll, the confidence shading, the unison badges and the **per-song range calibration** (L-621) | CI (compile) |
| 3.6 | The Learn tab's "Vocal ranges" card | Every voice part's contract range — the same table the tuner draws and the assignment engine scores against (L-621) | CI (compile) |
| 3.7 | **THE PER-VOICE SPLIT** — import a barbershop song with the voice set set to quartet/quintet | The bundle carries **T1, T2, (Baritenor,) Baritone, Bass** with their own note tracks and their own lanes in the mixer + learner (L-620) | **WIP — the engine rules are landed, the wiring is NOT** |
| 3.8 | The per-voice stems (L-620) | **HONEST EXPECTATION:** a best-effort pitch-tracked isolation or a guide stem — audible bleed is EXPECTED and the UI says which one you are hearing. It is NOT an "isolated voice" (D-63 §4). | **NOT PROVEN** (device) |
| 3.9 | The inspector's parts list | Every part's stem + notes + confidence, as declared in `song.json` | CI |
| 3.10 | Delete a song | The row's progress indicator, then the song is gone; the original file you imported is NOT touched (L-618) | CI (compile) |

---

## 4. THE MIXER (L-614, L-615, L-616)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 4.1 | The dB values at first load | The displayed dB MATCHES the rendered gain from the first frame (L-616 — `prepare()` now applies the gains) | CI |
| 4.2 | The default focus | The vocals (or the first voice part) at full level, the others at −12 dB — never the instrumental by accident | CI |
| 4.3 | **M (mute) and S (solo)** | M and S are **INDEPENDENT**; a fader move NEVER unmutes; the resolution order is MUTE → EFFECTIVE SOLO → FADER (L-615) | CI (11 tests) |
| 4.4 | The S button's lit state | It lights on the **effective** solo state (a muted part is not "soloed") | CI |
| 4.5 | The preset picker | "Custom" appears once you move a fader — a press does NOT force the preset back | CI |
| 4.6 | **The seeker/slider** | It tracks the AUDIO CLOCK exactly; it does not drift, restart or loop on its own (L-614) | CI |
| 4.7 | Dragging the seeker | The audio jumps ONCE on the finger lift (no audible restart) | CI |
| 4.8 | The region loop | The segment ends AT the loop's end; no phantom loop | CI |
| 4.9 | The audio + the sliders together | What you hear matches what the sliders show | **NOT PROVEN** (device) |

---

## 5. THE LEARNER SESSION (L-619 + the M4 scoring gate)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 5.1 | Start a graded session from a real song | The READY sheet: the part picker, the tolerance, the count-in | CI (compile) |
| 5.2 | **The note highway** | The reference notes SCROLL under a fixed playhead (90 px/s, the playhead at 30% — the tuner's own geometry) (L-619) | CI (compile) + 20 rule tests |
| 5.3 | **The live pitch trace** | Your live pitch as a line over the bars, in the tuner's colours (in tune / flat / sharp) | CI (compile) |
| 5.4 | A gap in the trace | A **BREAK**, never an interpolated pitch — the app never draws a pitch you did not sing | CI (rule test) |
| 5.5 | A note you never sang | An **EMPTY (hollow)** bar; a note you sang out of tolerance stays a miss-coloured bar | CI (rule test) |
| 5.6 | The bars' colours | Hit / miss / not sung — and a LEGEND, because colour never carries the meaning alone | CI (compile) |
| 5.7 | The count-in | The ring counts you in; arming is not a long operation | CI |
| 5.8 | The grade | The numeral, the accuracy, the heatmap strip and the weakest phrases; the per-note markers row stays as the readable text list | CI (the scoring suite) |
| 5.9 | The transposition | The key shift moves the reference AND the highway together (C-20) — the highway is the grader's own view | CI (rule test) |
| 5.10 | The latency offset | The trace sits at the latency-corrected time; the badge shows the calibration state | CI (rule test) |
| 5.11 | The history | The session is saved, listed, and its trend is plotted (the history load shows a progress indicator) | CI (compile) |
| 5.12 | **Sing for real** | The end-to-end loop: mic → pitch → grade → history | **NOT PROVEN** (device — needs the model + a quiet room) |

---

## 6. THE TUNER, THEORY + EAR TRAINING

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 6.1 | The tuner ribbon | The live pitch ribbon with the reference band and the follow window | CI + the ribbon spike |
| 6.2 | The theory tab | The pitch-class/chord theory over a song (M5 — L-501 ruled, J-501/J-505 still TODO) | **NOT LANDED** |
| 6.3 | The ear-training tab | The exercises (M5 — still TODO) | **NOT LANDED** |
| 6.4 | The mic permission prompt | Asked at the right moment, with a plain explanation | CI (compile) |

---

## 7. THE SETTINGS (models, storage, grading)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 7.1 | **Settings → Models** | Download `htdemucs` (~84 MB) and `nmp.onnx` (~2 MB) with a determinate progress bar; the SHA256 is verified; a corrupt file is refused (L-618) | CI (the manifest tests) + **NOT PROVEN** (device download) |
| 7.2 | "Use the file from Files" | The indeterminate spinner (it reads and checksums the file — a 0% bar would lie) (L-618) | CI (compile) |
| 7.3 | The model's license line | The NC provenance of `nmp.onnx` is stated — **never "clean"** (D-46/D-53) | CI |
| 7.4 | **Settings → Storage** | The on-disk total, the delete-all with a determinate bar, and the clean-up with an indeterminate spinner (L-618) | CI (compile) |
| 7.5 | **Settings → Grading** | The tolerance (±50 / ±25 / ±10), the octave-equivalence toggle, the onset grace, the latency calibration | CI |
| 7.6 | A deleted model | The app says which features are unavailable instead of failing silently | CI |

---

## 8. THE OFFLINE / AIRPLANE-MODE PROMISE (the product's hardest constraint)

| # | Check | Expected | Verdict so far |
|---|---|---|---|
| 8.1 | Airplane mode ON, then import + sing | Everything works: decode, separation, transcription, grading. **No network call, no server, no upload, no analytics.** | **NOT PROVEN** (device) |
| 8.2 | Watch the network while using the app | The ONLY network traffic is the ONE-TIME model download. Nothing else. | **NOT PROVEN** (device) |
| 8.3 | The app's storage + privacy | "No data collected"; the stems never leave the phone | CI (the manifest) |
| 8.4 | A model already downloaded | The app never asks for it again | CI |

---

## 9. THE FILE ASK + THE WEIGHTS ASK (the two things the human asked in writing)

**THE FILE ASK — how to get a song onto the phone:**
MP3 / FLAC / WAV / M4A are all declared `CFBundleDocumentTypes` with
`LSHandlerRank: Alternate`. Copy the file into the app's Documents folder over
USB/Finder (**On My iPhone → PitchNotes** — the app exposes Documents via
`UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`), then import it
from the document picker (Library → +).

**THE WEIGHTS ASK — what the app needs, and its license status:**

| Model | Size | What it does | Tier |
|---|---|---|---|
| `htdemucs` | ~84 MB | Removes the accompaniment | **Tier B** — ship with recorded risk + human sign-off before any commercial/App Store distribution |
| `nmp.onnx` (basic-pitch) | ~2 MB | The note tracker (the reference notes you sing against) | **Tier C (D-46)** — **study / sideload ONLY.** Trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0). It may **NEVER** ship in a commercial build (X-401) and **no sign-off promotes it**. **Never call it clean.** |

Both are downloaded in **Settings → Models** (or dropped into the app's Files
container — the app verifies their SHA256). **Neither is ever in git.**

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

---

## 11. WHAT IS STILL NOT TRUE — THE HONEST LIST

- **NOTHING is device-verified.** No feature, no number, no screenshot (D-51 §5).
- The **basic-pitch model has never run on a device**: the weight onboarding,
  the on-device RTF and a real `notes/VOCALS.json` inside an actual import are
  unverified.
- The **per-voice split (L-620) is WIP**: the pure rules are landed and
  green, the import wiring is not, and the per-voice stems will carry audible
  bleed (they are a best-effort isolation or a guide — never "an isolated
  voice").
- **M5 (theory + ear training) is not built** — L-501's rulings are in, the
  feature rows (J-501…J-505, P-501…P-503) are not.
- The **Tier B sign-off** (htdemucs, dettatto) and the **one device trip**
  (D-56) are still outstanding human actions.
- **X-401** (the commercial replacement for the Tier C weights) is still open.

---

*Affects: `Docs/VERIFICATION-CHECKLIST.md`, QUEUE.md rows L-601…L-622,
D-46, D-51, D-53, D-56, D-62, D-63. Written by Leto, 2026-12-03.*
