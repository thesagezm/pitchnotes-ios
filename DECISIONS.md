# DECISIONS.md — PitchNotes-iOS append-only rulings

> Leto writes rulings; anyone may append `OPEN` items for Leto to resolve (AGENTS.md §1).
> Rulings are final for the current milestone. Do not re-litigate within the same
> milestone; if new evidence appears, append a new entry referencing the old one and
> let Leto rule again. Newest entries at TOP.

Entry format (one `##` block per decision):

```
## D-### | YYYY-MM-DD UTC | <author: Leto for rulings / agent name for OPEN items> | RULED|OPEN
**Context:** ...
**Ruling:** ...        (for RULED)   /   **Question:** ...   (for OPEN)
**Affects:** files / contracts / task IDs
```

---

## D-73 | 2026-12-15 UTC | Leto | RULED (**THE VAMP COMPONENTS' LICENCE VERDICTS (D-68 §6) — THE SDK IS BSD AND SHIP-SAFE; SILVET AND pYIN ARE GPL-2.0, STUDY-ONLY, PERSONAL-BUILD-ONLY AND MEASURED OUT OF TREE. AN UNKNOWN LICENCE IS REFUSED AT RUNTIME, BEHIND THE FLAG OR NOT. THE PARITY ORACLE IS THE SDK's OWN BSD REFERENCE HOST, NOT SONIC ANNOTATOR — AND THAT SUBSTITUTION IS RECORDED, NOT HIDDEN.**)

**Context.** D-68 §6 requires every Vamp component R1 brings in to carry a
`{url, licence, capability, portability, verdict}` record, verified **before**
porting, and states that *"the flag governs distribution, not provenance"*.
R-08 (the static Vamp host) needs the API header; R-09/R-10/R-11 need the
plugins themselves. The licences below were read from the **upstream trees
themselves** — the `COPYING` files, read verbatim, plus the GitHub licence SPDX
id — not from a badge, a README sentence or a search result:

| component | upstream | state used | licence **as found** | verdict |
|---|---|---|---|---|
| `vamp-plugin-sdk` | `https://github.com/vamp-plugins/vamp-plugin-sdk` | pinned `44c2487763eb248a933e9eff9169cfadee375009` | **BSD-style** (`COPYING` verbatim; © Chris Cannam 2005–2006, Queen Mary, University of London 2006–2024) | **SHIP-SAFE** (AGENTS §9) |
| `silvet` | `https://github.com/cannam/silvet` | upstream master, built **out of tree** in scratch at R-09 | **GNU GPL, Version 2** (`COPYING` verbatim, "Version 2, June 1991") | **STUDY-ONLY / personal build** (D-68) |
| `pyin` | `https://github.com/c4dm/pyin` | upstream master, built **out of tree** in scratch | **GNU GPL, Version 2** (`COPYING` verbatim, "Version 2, June 1991"; GitHub SPDX id `GPL-2.0`) | **STUDY-ONLY / personal build** (D-68) |

**Ruling.**
1. **THE SDK IS SHIP-SAFE, AND ONLY ITS PUBLIC C HEADER IS VENDORED.**
   `vendor/vamp-plugin-sdk/` holds `vamp/vamp.h` (the plugin-facing C ABI) and
   `COPYING`, with both files' SHA-256 recorded in that directory's README.
   The SDK's **dynamic loader** (`PluginLoader`, `dlopen`) and its **C++
   convenience layer** (`src/vamp-sdk/`) are **NOT vendored**: iOS forbids
   loading arbitrary dynamic code, and R-08's host speaks the raw C API
   instead. The C++ layer is still used — **out of tree, at the pinned commit**
   — as the parity oracle (ruling 5). BSD is ship-safe under AGENTS §9.
2. **SILVET AND pYIN ARE STUDY-ONLY AND ARE NEVER VENDORED, NEVER LINKED INTO
   THE IPA, AND NEVER COMMITTED TO THIS REPOSITORY.** They are GPL-2.0, so
   linking them into a shipped target would impose the GPL on that target.
   Under D-68 they may be built into the **personal** build behind
   `PERSONAL_RESEARCH_STACK`, and R-09/R-10/R-11 measure them **in a scratch
   directory outside the repository**. **Silvet's `data/*.csv` instrument
   templates are GPL-2.0 with the rest of the tree**: the voice/choir template
   R-09 needs is therefore **our own** data (authored by us from the published
   method), and any template derived from Silvet's files stays study-only.
3. **THE LICENCE VERDICT IS PART OF THE REGISTRY ENTRY, AND THE HOST REFUSES
   AN UNKNOWN LICENCE AT RUNTIME.** Every entry in the static registry carries
   its `licence` string and a `distribution` verdict (`ship` / `personal` /
   `study`), and `Host::availablePlugins()` / `Host::findPlugin()` **skip any
   entry whose licence is empty or `UNKNOWN` — behind the flag or not**. A
   compile flag therefore cannot launder an unverified provenance: the licence
   has to be right in the source AND in the descriptor.
4. **THE COMMERCIAL BUILD REGISTERS NO PLUGIN AT ALL.** With
   `PERSONAL_RESEARCH_STACK` off, the registry table is empty, so **no plugin
   descriptor symbol is linked into the binary** — the exclusion is a flip,
   not a rip-out (D-68 §1). Two independent proofs are kept in CI: the parity
   script builds a **flagless** CLI and asserts it lists **no** plugin, and
   `build-ipa` compiles `VampHostBridge.cpp` without the flag and asserts with
   `nm -g` that **no `pitchnotes_vamp` symbol** survives. The flag reaches the
   C/C++ side through `GCC_PREPROCESSOR_DEFINITIONS` (a Swift compilation
   condition does not reach `.cpp`/`.c` files) — both declarations are counted
   by the same guard.
5. **THE PARITY ORACLE IS THE SDK's OWN BSD REFERENCE HOST (`vamp-simple-host`),
   NOT SONIC ANNOTATOR — AND THIS IS STATED, NOT PAPERED OVER.** The R-08 row's
   acceptance criterion says "output matches Sonic Annotator CSV on the same
   input/params". **Sonic Annotator is not installed on the build machines and
   is itself GPL**, so it cannot be the automated oracle here. The oracle is
   the SDK's reference host, built **out of tree from the pinned commit**, which
   drives the **same `PluginHostAdapter` layer** Sonic Annotator uses; the
   comparison is a **byte-for-byte `diff` of the two CSV files** for the same
   plugin, input and parameters. **What is claimed is therefore: "our static
   host's CSV is byte-identical to the SDK's reference host's CSV". It is NOT
   claimed that Sonic Annotator's own export format was compared byte-for-byte
   — Sonic Annotator's CSV writer may add its own headers or columns.** The
   full statement, the pinned commit and the two artefacts' contents are in
   `Docs/R1-VAMP-HOST.md`.
6. **NO WEIGHTS, NO AUDIO AND NO GPL SOURCE ENTER THE REPOSITORY.** The
   upstream plugin trees are cloned into scratch directories only; the
   copyrighted audio used in R1 stays out of git; model weights follow D-72
   (download once, verify SHA-256, then offline).

**Affects:** `vendor/vamp-plugin-sdk/**`, `Engine/VampHost/**`,
`project.yml` (`PERSONAL_RESEARCH_STACK` + `GCC_PREPROCESSOR_DEFINITIONS`),
`.github/workflows/build.yml` (the `vamp-host-spike` job + the commercial
exclusion guard), `Docs/R1-VAMP-HOST.md`, `Docs/RESEARCH.md`, the in-app
licences screen, R-08, R-09, R-10, R-11, R-22, L-602, X-401.

## D-72 | 2026-12-13 UTC | Leto | RULED (**THE MODEL WEIGHTS ARE NO LONGER PREINSTALLED IN THE IPA. THEY ARE DOWNLOADED FROM THE MODELS SECTION, ONE-TIME, VERIFIED BY SHA256, AND THEN THE APP IS FULLY OFFLINE. THIS SUPERSEDES D-64 RULING 4 (L-629) FOR ALL FUTURE BUILDS.**)
**Context:** The human: *"going forward the weights/models/sourcefiles that are needed
should be linked(weblink/source) to the download in the models section... coming
preinstalled is making the ipa bigger than it needs to be"*. D-64 ruling 4 (L-629)
did the opposite: CI downloaded the four core weights at BUILD time, verified each
against `Models/manifest.json`'s SHA256, and embedded them in the app bundle via
`project.yml`'s `Models/bundled` folder reference — so the app worked offline from
the FIRST launch at the cost of ~82 MB of weights inside every IPA. The human has
now ruled the other way: the IPA should not carry the weights, and each model's row
in the **Models section** must show **where it is downloaded from** (the source
link).

**Ruling:**
1. **NO WEIGHTS IN THE BUNDLE.** `project.yml`'s `Models/bundled` folder reference
   is REMOVED. CI no longer downloads weights at build time, no longer embeds them,
   and no longer runs the "exactly 4 files" verification inside the archived `.app`.
   The IPA carries the **app code + the manifest** (a few KB), not the weights.
2. **THE MODELS SECTION IS THE DOWNLOAD SURFACE.** Every model row carries a
   **source link** (the manifest's own `url` — the project Hugging Face repo's
   `resolve/main/...` link) so the human can see where a model comes from and open
   it, next to the **Download** button and the **Use file from Files** button.
3. **THE ONE-TIME DOWNLOAD AND ITS VERIFICATION ARE UNCHANGED AND MANDATORY.** A
   model is cached only after its SHA256 matches the manifest entry. An unverifiable
   file is never cached, and a failed verification is never reported as a success.
4. **AIRPLANE MODE AFTER THE DOWNLOAD IS UNCHANGED** (AGENTS hard constraint 1). The
   download happens ONCE, on demand; after it, the app never needs the network
   again. The weights are never in git either way.
5. **THE TIERS ARE UNCHANGED BY WHERE A WEIGHT LIVES.** `htdemucs` stays **Tier B**
   (D-30) and `nmp.onnx` (basic-pitch) stays **TIER C** (D-46) — study/sideload
   only, never "clean", never in a commercial / App Store build. Bundling did not
   promote them; not bundling does not demote them. The in-app licenses screen
   keeps stating the NC provenance.
6. **THE LOCATOR ORDER CHANGES.** The lookup is now: the **on-device cache** first,
   then the **bundle** (a bundle copy can only exist if a build shipped one — a
   future build may choose to, e.g. a "core lite" build), then nil. A missing model
   is a **stated** state, never a silent no-op: the app says the model is not
   installed and points at the Models section.
7. **D-64 RULING 4 IS SUPERSEDED, NOT DELETED.** L-629's commit stays in history and
   its rationale (a bundled weight is a manifest-vouched file) stays true for a
   build that ships one — but the DEFAULT build ships none.

**Affects:** `project.yml` (the `Models/bundled` folder reference), `.github/workflows/build.yml`
(the L-629 download/embed/verify steps and the "exactly 4 files" check),
`Tests/Logic/Sources/PitchLogic/ModelFileLocator.swift` (the lookup order and the
row copy), `App/Sources/Features/Settings/SettingsScreens.swift` (the Models section's
source link and the "not installed" copy), `App/Sources/Features/Settings/ModelDownloadService.swift`,
`Tests/Logic/Tests/PitchLogicTests/ModelFileLocatorTests.swift`, `AGENTS.md` §6's model
paragraph, board row R-41.

---

## D-71 | 2026-12-11 UTC | Leto | OPEN (**R-01's HAND LABEL NEEDS A HUMAN EAR — THE GATE OF D-70 CANNOT BE COMPUTED UNTIL THE HUMAN PROVIDES, OR CORRECTS, A REFERENCE. THE HUMAN DECIDES; LETO DOES NOT WAIT.**)

**Question.** Which reference does the human provide for the R1 gate — the
corrected machine proxy, a label made from scratch or from an arrangement,
or a re-ruled acceptance — and when?

**Context.** R-01 set out to hand-label 30–60 s of one real SDA a cappella
recording, per part. Leto, working solo, has no ear to hand-label with, so
R-01's machine half was built first and its limits were MEASURED rather than
assumed (all of it on the Linux dev box, numpy only, no model — none of it a
device number, none of it an accuracy on real audio):
- **The excerpt is fixed:** 'Shower Power – Spirit Of God', 90.000–130.000 s
  (samples 3,969,000–5,733,000 at 44.1 kHz; source BLAKE3
  `8a15a704…baaa5a8`; the recording sings +16 cents sharp of A440). The audio
  is copyrighted and stays out of git; only its hashes are committed.
- **The tooling works on clean audio:** the model-free annotator finds 5/5
  and 19/20 notes on the synthetic fixtures (frame F1 0.994–0.997), and
  `scripts/groundtruth/score.py` scores any estimate against a CSV at the
  gate's own tolerances (±50 cents, ±100 ms; its `coverage` is the gate's
  voiced-time coverage).
- **It does not work on the recording:** the left and right channels of the
  stereo mix, annotated separately, agree on note F1 **0.335** and on pitch
  and part in **58%** of part-frames; of the proxy's 346 notes, 19% reappear
  in at most one of four other mix balances. The proxy never rests a part
  and never splits a repeated pitch.
- **So the committed proxy is a first pass, not a reference.** A gate number
  computed against it would measure the proxy, not the app.
- **A machine cannot close this gap here.** "Correcting" the reference with
  the app's own pipeline would make the gate circular; the label-free
  measures available (split-half agreement, coverage against a voiced mask
  of the mix) say nothing about per-part recall.
- **Rests cannot be tested on this material:** neither recording on the dev
  box has a quiet passage (no 10-second block is more than 6 dB below the
  median).

**Options.**
1. **Correct the proxy by ear** (the committed CSV, ordered by `support`:
  the 65 notes of support ≤ 1 first, then the 116 of support 2, then rests).
  Gives a per-part reference for 40 s, so the gate as written is computable.
  Cost: the human's listening time.
2. **Label from scratch, or from an arrangement** if one exists. Same result;
  slower unless a score is at hand — a hymn score carries at most the lead
  and the bass, an a cappella arrangement re-harmonises the inner parts.
3. **Re-rule the acceptance** to label-free measures. NOT recommended as the
  gate: it cannot say how many of the song's notes were found. It can serve
  as a progress indicator beside the gate.

**Recommendation.** Option 1. Leto builds a local correction page (row
R-40: load the recording and the proxy, audition the label against the song,
edit, export the CSV) so the human's half is listening and deciding, not
spreadsheet work — then continues with R-02, which needs no hand label.

**What proceeds meanwhile.** R-02 (stage instrumentation) measures where the
app's own pipeline loses notes, against a voiced mask of the mix, labelled as
such. R-01 stays `BLOCKED(human-ear)` — that blocks one row, not the
milestone (AGENTS §2, §11).

**Affects:** `QUEUE.md` (R-01 `BLOCKED(human-ear)`, new row R-40),
`Tests/Spikes/GroundTruth/` (the proxy, the README), `scripts/groundtruth/`,
`Docs/BENCHMARKS.md` §5.5, the gate of D-70.

## D-70 | 2026-12-11 UTC | Leto | RULED (**R1 IS OPEN — THE SONG-SIDE ACCURACY RESCUE MILESTONE. THE HUMAN'S ORDER IS THE REQUIREMENT: THE SONG IS THE PRIMARY REFERENCE, THE SCORE IS A SECONDARY AID, RECALL COMES FIRST, AND THE APP MUST SHOW A TRUTHFUL PICTURE OF THE SINGERS EVEN WHERE THE NOTES ARE NOT PERFECT.**)

**Context.** The human reported the one failure that matters: *"up to M4 the
app/engines/architecture work, EXCEPT the most important feature — song-side
note recognition fails badly on real SDA a cappella recordings. The mic-side
input tracking works well. Notes from the SONG are missed almost completely."*
M5 is HALTED and no further milestone work proceeds until this is fixed. The
human has also **already ruled out the obvious suspect**: htdemucs instrumental
stripping is OPTIONAL, the bypass is DONE, and bypassing it did **not** fix it
— so the failure is **DOWNSTREAM of separation**: the transcriber, its
thresholds, or the assignment/filter stages. **This milestone does not
re-litigate separation.** The human's priorities, in order, are: (1) notes
recognised as completely as possible from the song — **recall first**;
(2) separating the voices comes **second**; (3) the **song** is the primary
reference and the hymn score is a **secondary aid only**; (4) this is **personal
use**, licences are deprioritised for now; (5) a **truthful visual
representation** (spectrogram / salience / frequency view) that lets the user
see and follow the singers is explicitly wanted, even if note extraction stays
imperfect.

**Ruling.**
1. **R1 — "Song-side accuracy rescue" — is OPEN**, owned entirely by Leto,
   running SOLO. It is inserted ahead of M4's resumption and ahead of M5.
   **M5 stays HALTED** until the human agrees song-side recognition is
   acceptable. **M4's code milestone was CLOSED on 2026-11-29 (L-403) and `m4`
   IS TAGGED** — "pause M4" therefore means **pause M4's OPEN continuation
   rows** (the M5-prep/device-trip rows L-620…L-634), **not** reopen M4.
   Every paused row is **marked, never deleted** (AGENTS §2).
2. **THE ARCHITECTURE IS TO BE VALIDATED WITH NUMBERS, NOT ADOPTED ON
   TASTE.** Three candidates are on the bench, ranked, and the ranking is a
   HYPOTHESIS until the real-song bake-off (R-22) says otherwise:
   **(PRIMARY HYPOTHESIS)** original mix → **per-part separation** (jaCappella
   MRDLA/XUMX, SepACap) → **monophonic pitch per stem** (SwiftF0 +
   Praat-style autocorrelation cross-check) → notes. The rationale is
   structural: *the mic-side monophonic tracking already works well, so give it
   monophonic input.*
   **(FALLBACK A)** a **recall-first polyphonic ensemble** on the original mix —
   dettato (transcriber + evidence repairer, relaxed thresholds) ∪ Silvet ∪
   Melodia ∪ Basic Pitch → merge/dedupe → confidence-weighted NoteTrack; keep
   the hypotheses and let confidence + manual correction absorb the false
   positives.
   **(FALLBACK B)** **CQT / harmonic-salience** spectrogram + user
   lasso-to-select-a-line → a monophonic tracker follows that line.
   **(SECONDARY AID)** score alignment (MusicXML + DTW) **only when a score
   exists** — never the main path, and a missing score degrades to detection,
   never to failure.
   **(IMMEDIATE HATCH)** external analysis import (MIDI / MusicXML / CSV from
   Melodyne / RipX / AnthemScore / Sonic Annotator) — local, offline at
   runtime — so the app is usable **today** while the on-device engines mature.
   **The winning architecture is written into PLAN.md + CONTRACTS.md (additive)
   at R-22, and it may be a chain that is NOT in the list above if the
   measurements say so.**
3. **THE ENGINE VERDICT TO ADOPT, WITH ITS LIMITS RECORDED.** **dettato is the
   PRIMARY transcription engine; Basic Pitch is a fast fallback only.** The
   evidence: dettato's published Dagstuhl ChoirSet row (onset 55.9 / frame 82.0
   / offset 44.4, against MuScriptor's 14.4 / 80.7 / 11.5), **2 voices per
   key** (unison handling), **tuning estimation + retune** (≥10 cents off
   A440 — old SDA recordings drift), an **evidence repairer** that adds missed
   notes and repairs boundaries, and performance-timing MIDI. Basic Pitch has
   **no comparable choral evidence**, is **failing in our own bench** (P-306),
   and is **TIER C (D-46)**. **P-307 (the dettato port) is PROMOTED TO GATING
   FOR R1.** **dettato's limits are recorded here, not buried:** **at most 2
   notes on the same key; no metre and no downbeat; CPU cost — the author's
   own figure is a 15 s clip → 87 s on a laptop CPU, model load included.**
4. **R1's acceptance is MEASURED ON REAL AUDIO and is HONEST:** note recall
   **≥ 0.80** at **±50 cents / ±100 ms** onset tolerance and **voiced-time
   coverage ≥ 0.90** on the hand-labelled excerpt, **reported per part**. If a
   target is unreachable, **the real number is reported and an amended target
   is ruled** — a number is never faked. **Every number is environment-labelled
   (runner / dev-box / device); no device result is fabricated (D-51 §5).**
5. **A VISUAL SALIENCE VIEW MUST SHIP** so the app is usable regardless of
   detection quality (R-17 + R-18), and the honesty UI (R-19) keeps
   detected / uncertain / not-assessable VISIBLE with manual correction
   first-class. **§11's rail stands: perfect 5-way isolation is never
   promised.**
6. **R-01 (GROUND TRUTH) AND R-02 (STAGE INSTRUMENTATION) ARE THE FIRST TWO
   TASKS, in that order, because they are the only two that can tell us
   whether the notes were never found or were found and then thrown away by
   the assignment / range-filter stages.** Every other R1 task is downstream
   of that answer.
7. **THE PRE-FLIGHT DELTA IS LOGGED (the repo is trusted over the brief):**
   **(a)** the board is at **2026-12-09** (`main` @ `4a47bb0`), eleven days
   past the brief's mental model; `origin/paul` is **fully merged** into
   `main` (0 commits ahead), so `main` is the single R1 baseline; **(b)** **M4
   is CLOSED and tagged (`m4`)**, not merely open — see (1); **(c)** **M5 is
   OPEN but UNBUILT** (L-501 DONE; L-502/503/504, J-501…J-505, P-501…P-503 all
   TODO); **(d)** **P-307 is TODO in Paul's lane** with D-45's Tier B note
   already on it, and **X-302** (the per-singer model-evaluation memo, which
   names SepACap and jaCappella) is TODO in Leto's lane — **R-13/R-14 carry
   X-302's evaluation work**; **(e)** **THE REAL SDA RECORDING IS NOT ON THE
   DEV BOX.** An exhaustive sweep of the home tree found no SDA / barbershop /
   a cappella recording — the audio books present are medical lectures and
   audiobooks, and the one SDA-adjacent item installed is `vocalinux` (an SDA
   choir-practice app with no bundled cappella corpus). **R-01 therefore needs
   the HUMAN's file**, which is a legitimate `BLOCKED(human)` on the *asset*,
   never a silent substitution: **R-01 must NOT be met with a synthetic
   fixture and called "real audio".** **(f)** the first `git fetch` failed with
   a transient DNS error and the retry succeeded — **the refs below are
   verified, not assumed.**
8. **A NEW BOARD STATUS `PAUSED(reason)` IS INTRODUCED** by this ruling (the
   human's word, "mark PAUSED, do not delete"), in the same
   `STATUS(reason)` shape as the existing `BLOCKED(reason)`. It is a **STOP
   state, not a completion state** — a paused row is resumed by the human's
   word, not by an agent's judgement. The device-trip rows (J-206, J-207,
   J-208, J-210, L-205) are **NOT** paused: the human's outstanding device ask
   under D-56 is not withdrawn by R1 — but it must be **re-walked after R1**,
   because R1 changes the engine under it.

**Affects:** `QUEUE.md` (the R1 milestone + the 23 R-01…R-23 rows + the M4/M5
pause), `PLAN.md` (the R1 milestone), `DECISIONS.md` (D-67, D-68, D-69, this
entry), `CONTRACTS.md` (additive, at R-22), `Docs/RESEARCH.md`,
`Docs/ENGINE.md`, `Docs/BENCHMARKS.md`, `project.yml` (the
`PERSONAL_RESEARCH_STACK` condition, D-68).

## D-69 | 2026-12-11 UTC | Leto | RULED (**COREML / ANE AND DESKTOP PREPROCESSING ARE ALLOWED FOR R1 ACCURACY WORK. THE CPU-FIRST RULE IS RELAXED **FOR R1 ONLY**, AND A CPU FALLBACK PATH IS KEPT — NEVER DELETED.**)

**Context.** AGENTS §0 hard-constraint 2 makes CPU-first inference via ONNX
Runtime non-negotiable, with CoreML EP as "a later acceleration phase, same
ONNX models, no retrain". R1's whole purpose is to recover **accuracy** on
real a cappella, and the human has ruled that accuracy and usefulness come
first and that licences are deprioritised for now. The dettato transcriber is
a **GRU** network (dettato's `dettato` transcriber + evidence repairer), and
the brief's own engineering note is that CoreML GRUs can be slow, in which
case the graph is split at the GRUs and the GRUs run on Accelerate/BNNS (the
Muskey recipe). A GRU-heavy model on a CPU-only path is a real risk to R1's
wall-clock budget, and R1's own budget is already measured to be brutal (the
author's 15 s clip → 87 s on a laptop CPU).

**Ruling.**
1. **FOR R1, CoreML / ANE inference IS ALLOWED as an ACCELERATION AND
   ACCURACY PATH, and desktop preprocessing IS ALLOWED** (i.e. the offline
   Python/ONNX toolchains in `scripts/models/**` and `Tests/Spikes/**` may
   preprocess, convert, quantise, retune and bake artefacts for the device —
   this is already the established build-pipeline pattern and is not a
   relaxation of anything).
2. **THE CPU FALLBACK PATH IS KEPT AND MUST CONTINUE TO EXIST.** Every
   R1 engine keeps a **working ONNX Runtime CPU path**; the CoreML path is an
   **additional** path, never a replacement. A model that ships **only** as
   CoreML would violate AGENTS §0's constraint 2 and §11's "no CoreML-only
   models (CPU path must exist)" — **that rail is suspended for the
   *choice* of backend, NOT for the requirement that a CPU path exists.**
3. **NO RETRAINING OF THE EXISTING SHIPPED MODELS.** CoreML/ANE may run the
   SAME ONNX graphs (converted), with the same weights. Any weight set that is
   trained in R1 (e.g. a synthetic-SATB replacement, X-301's path) stays
   governed by D-30's three-tier policy and D-46's `nmp.onnx` Tier C ruling.
4. **THIS RELAXATION IS BOUNDED TO R1 AND EXPIRES WITH IT.** When R1 closes,
   the CPU-first rule returns in force, and R-22's bake-off must record which
   path was used for every number. **The device numbers stay honest:** no
   device measurement is fabricated (D-51 §5), and the CPU-vs-CoreML
   comparison is labelled by environment.
5. **THE NO-SECOND-RUNTIME RAIL STILL STANDS.** CoreML is not a "second
   inference runtime" in the sense AGENTS §0 means (a second *framework* like
   TensorFlow Lite / MNN / ncnn): it is the platform's own accelerator over
   the same ONNX graphs. **PyTorch, TensorFlow, TFLite and any other
   third-party runtime remain BANNED on device.** ONNX Runtime remains the
   only third-party runtime.

**Affects:** `project.yml` (CoreML EP / `.mlmodelc` resources, if and only if
R-07 lands one), `Engine/**`, `scripts/models/**`, `Tests/Spikes/**`,
R-07, R-15, R-22, AGENTS §0 constraint 2 (relaxed for R1 only).

## D-68 | 2026-12-11 UTC | Leto | RULED (**A SCOPED LICENCE EXCEPTION — GPL / AGPL / NC COMPONENTS ARE PERMITTED IN THE **PERSONAL** BUILD ONLY, BEHIND THE `PERSONAL_RESEARCH_STACK` COMPILE FLAG. THE COMMERCIAL-EXCLUSION PATH (L-602) STAYS INTACT AND SWITCHABLE. NO PROVENANCE RECORD IS DELETED.**)

**Context.** AGENTS §9 bans copyleft code from shipped targets, bans NC
training data for weights WE train, and classifies weights in three tiers
(D-30). The human's order for R1 is explicit: **"This is PERSONAL USE.
Licences are deprioritised for now — the human will handle commercial
distribution later. Accuracy and usefulness come first."** The R1 work
contemplates exactly the components that §9 bans: the **Vamp** plugin
ecosystem (**vamp-plugin-sdk / vamp-hostsdk**, and plugins such as **Silvet**,
**pYIN**, **Melodia**, **NNLS Chroma**, **Chordino** — several GPL), and the
**Praat**-style autocorrelation (Praat itself is GPL — R-12 is therefore an
explicit **clean-room implementation from the published method**, never a copy
of Praat's source). Separately, `nmp.onnx` (basic-pitch) is already **TIER C
(D-46)** and `nmp.onnx` is already in the **personal/sideload** build via
L-629; the dettato weights are **TIER B (D-45)** with the human sign-off
outstanding.

**Ruling.**
1. **A NEW COMPILATION CONDITION `PERSONAL_RESEARCH_STACK` IS INTRODUCED**,
   declared on the **app target** in `project.yml` exactly as
   `SEPARATION_IMPORT_ENGINE` is (D-36 §7's precedent — it is a
   `SWIFT_ACTIVE_COMPILATION_CONDITIONS` entry, and the guarded code is
   `#if … && PERSONAL_RESEARCH_STACK`). **Every GPL / AGPL / NC-licensed
   component R1 adds is behind that condition.** The **commercial build sets
   it OFF** and the code disappears — the switch is the deliverable, so the
   exclusion is a **flip, not a rip-out**.
2. **THE SCOPE IS THE PERSONAL BUILD ONLY.** The exception covers the
   **personal / sideload / research** build. It does **not** change any
   existing ruling: **D-30's three tiers stand**, **D-45's dettato Tier B
   risk + outstanding human sign-off stand**, **D-46's `nmp.onnx` TIER C
   standing stands and NO human sign-off can promote it** (MAESTRO +
   MedleyDB-pitch are CC BY-NC-SA 4.0 and were training data), and
   **L-602's App Store memo + X-401's replacement path remain OPEN and
   gating for L-602**.
3. **NO PROVENANCE RECORD IS DELETED OR REWRITTEN.** Every GPL/AGPL/NC
   component's licence, upstream URL, attribution and NOTICE requirement is
   RECORDED in `DECISIONS.md` + `Docs/RESEARCH.md` + the in-app licences
   screen **exactly as it is** — the licence is not laundered by being behind
   a compile flag. **A commercial build that accidentally carries the flag is a
   release-blocking defect**, and `build-ipa` gains a guard that ASSERTS the
   commercial configuration's exclusion (the same style as D-65's
   `UIBackgroundModes` / `BGTaskSchedulerPermittedIdentifiers` guards).
4. **STUDY-ONLY IS NOT "PERSONAL-USE-ONLY" FOR EVERYTHING.** The exception
   covers **CODE LICENCES** (GPL/AGPL linking in the personal build) and the
   human's explicit acceptance of **NC-licensed material in the personal
   build**. It does **not** license *new training* on NC data: **D-30's ban
   on training commercial weights on NC data stands unchanged**, and a model
   R1 *trains* still has to be classified before it ships (D-30's tiers).
5. **R-12's PRAAT IS CLEAN-ROOM, EXPLICITLY, AND ALWAYS.** Praat's GPL source
   is **never copied, linked, or transcribed**. R-12 implements Boersma's
   published autocorrelation method from the paper, and uses the Praat
   **desktop binary** only as an external ORACLE for parity — running a
   licensed program on the human's desktop to compare numbers is not linking
   its code.
6. **THE LICENCE VERIFICATION IS STILL REQUIRED BEFORE PORTING.** R-08's Vamp
   host and R-09/R-10/R-11's plugins each carry a
   `{url, licence, capability, portability, verdict}` record, and **an
   UNKNOWN licence is not shipped** (§9's verify-before-use rule) — behind the
   flag or not. The flag governs *distribution*, not *provenance*.

**Affects:** `project.yml` (the `PERSONAL_RESEARCH_STACK` condition + the
commercial-exclusion guard in `build-ipa`), `Engine/**`, `vendor/**`,
`Docs/RESEARCH.md`, the in-app licences screen (`Tests/Logic/.../
LicensesCatalog.swift`), R-08, R-09, R-10, R-11, R-12, L-602, X-401.

## D-67 | 2026-12-11 UTC | Leto | RULED (**R1's BOUNDED SOLO LANE DEVIATION — LETO MAY WRITE `Engine/**`, `App/**`, `Features/**` AND `Tests/**` DURING R1, ON THE `leto` BRANCH, WITH `leto:`-PREFIXED COMMITS THAT NAME THE LANE. THE DEVIATION ENDS WITH R1.**)

**Context.** AGENTS §1 is a hard rule: *"NO SUBAGENTS. NO DELEGATION TO
SUB-CHATS"* — and §1/§12 give three named lanes with path ownership (Paul:
`Engine/**`, `Models/**`, `scripts/models/**`, `Tests/Spikes/**`; Jess: `App/**`,
`Features/**`, `Resources/Content/**`, `Tests/Logic/**`; Leto: integration, CI,
contracts, arbitration). Paul and Jess are **PAUSED by the human** for the
duration of R1, and R1's decisive work is *in* their lanes: the transcription
and salience engine (`Engine/**`) and the salience view + honesty UI
(`App/**`, `Features/**`). The brief's authorisation: *"Record a bounded solo
lane-deviation (like D-48): for R1 you MAY write `Engine/**`, `App/**`,
`Features/**`, `Tests/**` yourself. Prefix commits `leto:` and name the lane."*
D-48 is the precedent (Leto finished M3 himself, bounded to M3, ended at the
`m3` tag); D-62/D-63 are later precedents for Leto working in the other lanes'
files on `main` for a bounded list of human items.

**Ruling.**
1. **FOR R1 ONLY, LETO MAY WRITE `Engine/**`, `App/**`, `Features/**`,
   `Tests/**`, `Models/**`, `scripts/models/**` and `vendor/**`** — i.e. the
   engine and app lanes — on the **`leto` branch**. **The commit message
   MUST be prefixed `leto:` and MUST name the lane it touches** (e.g.
   `leto: engine (Paul's lane): …`, `leto: app (Jess's lane): …`) so the
   shared brain records the deviation on every single commit, not just in
   this entry.
2. **THE DEVIATION IS BOUNDED TO R1 AND ENDS WITH IT** (R-23's gate). At the
   R1 close the normal ownership is restored, exactly as D-48 restored it at
   `m3`. **No permanent Leto-ownership of another lane is created.**
3. **THE SHARED-FILE RULE IS RELAXED FOR THE R1 FILES ONLY.** `PLAN.md`,
   `CONTRACTS.md`, `DECISIONS.md`, `project.yml`, `.github/**`, `README.md`,
   `CHANGELOG.md` and `AGENTS.md` remain **Leto's** (AGENTS §12) — Leto writes
   them here under his normal ownership, and Paul/Jess are paused anyway.
   `QUEUE.md` remains **Leto's section + the LOG** only; Paul and Jess's
   *sections* are edited **only** for the `PAUSED(R1)` status marks this
   milestone requires, which the human authorised explicitly.
4. **THE AGENTS §1 NO-SUBAGENT RULE IS NOT RELAXED AND IS AFFIRMED HERE.**
   Leto does this work **directly, in this chat, with his own tools**. **No
   subagent, background explorer, helper session or delegated chat is
   spawned for any part of R1** — not for a "just a read", not for research,
   not for the benchmark sweep. (The brief said it too; AGENTS §1 requires it;
   this entry records that the ruling was made in the lane owner's own voice
   and on the lane owner's own reading of the evidence.)
5. **THE BOARD PROTOCOL IS UNCHANGED** — one DOING task at a time, tiny
   queue-only commits pushed immediately, LOG newest-at-top, and the
   `Scripts/queue.py` tool (written for this milestone) is the ONLY way the
   board is edited: *"never hand-splice; rebuild the LOG programmatically and
   CARRY lines[:s]; assert row counts and section headers before committing."*
6. **NO SILENT SCOPE CHANGES.** R1's plan changes go through this file. The
   R1 task list is **fixed by the human**; a task that turns out to be
   impossible or irrelevant is reported and re-ruled, not quietly dropped.

**Affects:** the R1 rows R-01…R-23, `Engine/**`, `App/**`, `Features/**`,
`Tests/**`, `Models/**`, `scripts/models/**`, `vendor/**`, `Scripts/queue.py`,
and the restoration of normal ownership at R-23.

## D-66 | 2026-12-09 UTC | Leto | RULED (**L-620 — THE STEM CHOICE, CLOSED: A PER-VOICE STEM IS A PITCH-TRACKED ISOLATION, NOT A GUIDE STEM. It is a best-effort separation with audible bleed, the app says exactly that, and NOTHING in this ruling is device-verified.**)

**Context.** D-63 §4 left the stem question OPEN: a manifest part REQUIRES a stem
file, so a per-voice part needs per-voice audio, and two shapes were on the table
— **(a) a pitch-tracked isolation** (a best-effort separation with audible bleed)
and **(b) a guide stem** (the mix gated to one voice's notes, which is NOT a
separation). The human's complaint was exact: *"everything is being taken as
vocals and is not being seperated based on the voice e.g T1"*. The build is now
in — the STFT isolation (`PitchTrackedIsolation`, EngineCore, Foundation-only),
the orchestrator's stage 3a, the posterior capture, the picker, and the copy.
This ruling closes the open question and records the evidence it rests on.

**Ruling.**

1. **THE STEM IS A PITCH-TRACKED ISOLATION.** An STFT harmonic mask built from
   the ASSIGNED notes, in EngineCore, **Foundation-only, no new dependency and NO
   contract change.** The contract already sanctions voice parts in `parts[]`
   (C-2.1); V3/D-8 want voice stems MONO; V15 ties INSTRUMENTAL to
   `hasInstrumental`; and **no rule asks for a VOCALS part** — so a bundle that
   carries voice parts WAS split by this path, and the app DERIVES "this bundle
   was split" from `parts[]` plus the engine's version name. The split REPLACES
   the staged VOCALS stem; the INSTRUMENTAL stem is untouched.
2. **WHY NOT A GUIDE STEM.** A guide stem leaves every lane carrying ALL the
   voices — it is the mix gated to one voice's notes, so every lane plays the
   whole mix. That is precisely the human's complaint, restated: "everything is
   being taken as vocals and is not being seperated based on the voice". A guide
   stem would produce a "T1" lane that still contains the bass. It is rejected
   on the product's own terms, not on a quality comparison.
3. **THE LABEL RULE (D-63 §4).** A per-voice stem is a **best-effort separation
   with audible bleed** — NEVER "an isolated voice", NEVER "clean", NEVER
   "perfect". The app says which one the human is hearing: the done screen says
   the split is a best guess and that other voices may bleed through; the mixer
   and the bundle inspector say each lane is a best-effort separation and that a
   voice with no notes has a near-silent lane. The word "isolated" does not
   appear in any of the copy — a test pins that over the whole copy.
4. **THE NAMED, UNTUNED DEFAULTS.** Window = the shortest power of two lasting
   at least **0.17 s** (8192 at 44.1/48 kHz, 4096 at 22.05 kHz); hop = **N/4**;
   tolerance **80 cents**; comb half-width **2…12 bins**; shoulder **0.4**;
   harmonic roll-off **1** (harmonic *h* claims with weight `h^(−1)`); residual
   floor **−24 dB** (gain 0.063); silent floor **−40 dB** (0.010); unvoiced
   floor **−18 dB** (0.1255). They are named, defaulted, validated and printed
   by the code — **chosen from the geometry of the window and the combs and
   measured on synthetic voices, NEVER tuned on real audio.** The isolation
   version string is **`pitch-tracked-isolation-0.1.0`**.
5. **THE MEASURED NUMBERS (runner, synthetic, NOT device-verified).** Two
   voices a fifth apart (C3+G3): each lane keeps ~100% of its own fundamental
   and carries the other's at ~6% (the residual floor); the shared 392 Hz
   harmonic splits **40% / 60%**. A minor third apart in the bass (E2+G2): own
   ~100%, the other's ~7%. A **semitone** apart (E2+F2): the other's fundamental
   ~44% — **both lanes carry both voices, and the test SAYS so.** The synthetic
   quartet (A2 = 110, C3 = 130.8128, E3 = 164.8138, G3 = 195.9977), measured on
   the **PUBLISHED stems** of a quartet import: BASS/BARITONE/T1 keep 100% of
   their own fundamental and T2 keeps 99%, while every lane carries **6% of
   each other voice's** fundamental.
6. **THE UNISON-FILL CONSEQUENCE (P-303 / D-41 §3).** A voice set with MORE
   parts than the song has voices does **NOT** give the extra part an empty
   lane: the assignment lets a unison **fill a gap**, so the extra part gets a
   unison-flagged doubled note and **both lanes carry that voice halved**. In
   the measured quintet on that four-voice song, T2 and T1 both get MIDI 55,
   both flagged `unison` at confidence 0.4134 (the other notes: 0.682 / 0.727 /
   0.931), and each of those two lanes carries 50% of the shared voice. The
   summary's `unisonNoteCounts` is what lets the done screen **NAME** the
   doubled lane instead of leaving the human to discover it by ear.
7. **THE FALLBACK IS A SHAPE, NOT A FAILURE.** When a per-voice set is chosen
   and the split cannot run, the import publishes today's MIXED bundle and
   REPORTS why — no vocal stem to split, the note-reading model not on this
   device, no notes found in the vocal track, the posterior failed, or the
   split failed — with the engine's own message. **A cancelled import is NEVER
   a fallback.** The mixed path's progress numbers are unchanged
   bit-for-bit; a per-voice set's split runs in [0.90, 0.93) and its note
   lines in [0.93, 0.96).
8. **THE ONE-INFERENCE RULE AND THE TIER C RAIL.** The import runs the
   basic-pitch bridge **ONCE**; its multi-F0 posterior is captured BEFORE the
   bridge frees it; the per-voice note tracks are ASSIGNED from that one
   posterior (P-303) and the stems are MASKED from it. The note-track seam is
   not asked for anything. **`nmp.onnx` stays TIER C** (D-46/D-53): study /
   sideload only, never "clean", never commercial — no sign-off promotes it,
   because the constraint is the training DATA's licence. The D-46/D-53 rail
   and the D-51 §5 no-fabrication rail are both untouched by this ruling.
9. **NOTHING HERE IS DEVICE-VERIFIED (D-51 §5).** Every number above is a
   runner number on synthetic fixtures. What the human will hear on a phone —
   how much bleed a real quartet actually carries, whether the assignment picks
   the right voices on a real song — is **UNMEASURED** and is the human's
   device walk. The split is a heuristic the human checks on the piano roll
   and corrects.

**Affects:** `Engine/Sources/EngineCore/Transcription/PitchTrackedIsolation.swift`
(+ `ComplexFFT.swift`), `Engine/Sources/EngineCore/Bundle/VoiceSplit.swift`,
`VoiceSplitAssembly.swift`, `ImportOrchestrator.swift`, `ImportOptions.swift`,
`Engine/Transcription/BasicPitchTranscriber.swift`,
`Engine/ImportKit/.../SongBundleImportEngine.swift`,
`App/Sources/Features/Import/{ImportModel,ImportView,RealImportEngineFactory,ImportEngineSeam}.swift`,
`App/Sources/Features/Mixer/MixerView.swift`,
`App/Sources/Features/Library/BundleInspectorView.swift`,
`Tests/Logic/Sources/PitchLogic/{ImportVoiceSplit,ImportSettings}.swift` (+ their
tests). Contracts: **UNCHANGED** (C-2.1 frozen — no field is added; the label is
derived). Task: **L-620**.

---

## D-65 | 2026-12-05 UTC | Leto | RULED (**L-630 — THE HONEST BACKGROUND IMPORT. D-64 RULING (3)'S PREMISE IS CORRECTED: the import was NOT "an async task, not a modal" — in practice it WAS modal, and the fix is the substance of L-630. `UIBackgroundModes` becomes EXACTLY `[audio, processing]` with the build-ipa guard re-pinned and ONE permitted task identifier, and NO line in the app promises a resumption or names a duration.**)

**Context.** D-64 (3) ruled the import "already continues while the user moves around
the app (it is an async task, not a modal)" and must keep doing so, plus a
`BGProcessingTask` registration and an honest caption. **The premise was false**, and
the human's report ("allow the import to take place in background while a person does
other things in the app") was therefore about something that did not exist. Read of the
tree at claim time (2026-12-05): `ImportView` pinned
`.interactiveDismissDisabled(model.isImportInFlight)` and hid [Close] while an import
ran, and the sheet's dismissal path was `ImportModel.reset()`, which cancels the Task.
The import was an async Task behind a sheet that could not be put away — **modal in
practice** — and the "import continues in the background" caption was drawn only while
the app WAS in the background, where nobody can read it.

**Ruling.**

1. **PUTTING THE SHEET AWAY IS NOT CANCELLING.** A dismissal of the import sheet with
   an import alive only HIDES the sheet; the import keeps running (`ImportModel.sheetDismissed`
   → `ImportContinuation.sheetDismissal(inFlight:)`, a pure rule with tests). With
   nothing in flight a dismissal is the plain reset it always was. The Library carries a
   banner while the sheet is away: the progress and stage while the import runs, the
   outcome after it — an import that finishes or fails out of sight STAYS on the banner
   until the human opens it, never dropped silently. `+` is disabled while an import
   runs (a second pick would walk over a live import). This is L-630 push 1.
2. **THE APP ASKS iOS FOR TIME; IT IS NEVER PROMISED ANY** (push 2,
   `ImportContinuationCenter`): (a) leaving the foreground with an import alive takes a
   standard background assertion and hands it back when the app returns or the import
   ends; the assertion's expiration does NOT cancel the import — an import is never
   cancelled because iOS ran out of patience; (b) ONE `BGProcessingTask`
   (`com.thesagezm.pitchnotes.import-processing`) is registered at launch and its request
   submitted when an import starts, and the launch handler HOLDS the task only while an
   import is still alive in this process — otherwise it completes at once, because there
   is no persisted job to pick up.
3. **WHAT THIS CANNOT DO IS SAID IN THE RULING, the code, and the UI alike:** there is no
   persisted job. If iOS CLOSES the process the import is gone and nothing resumes it.
   A resumable import is a FOLLOW-UP ROW (L-634), not a claim. Whether a sideloaded
   (unsigned, SideStore/LiveContainer-signed) install is ever granted a processing wake
   is **UNMEASURED — a device fact (D-51 §5)**, and the import is correct with or without
   it. No entitlement is requested (`CODE_SIGN_ENTITLEMENTS` stays empty; CI keeps
   archiving unsigned).
4. **D-64 RULING (3)'s SUGGESTED CAPTION IS WITHDRAWN.** "…if iOS suspends the app,
   re-open it and the import resumes from its last completed stage" describes a feature
   that does not exist, and shipping the sentence would be a claim (D-12). The app's
   sentence is: *"The import keeps running while you use other parts of PitchNotes. Once
   you leave the app, iOS decides how long it continues — if PitchNotes is closed, this
   import is lost and nothing partial is saved."* Every line lives in PitchLogic's
   `ImportContinuationCopy`, and two tests pin the honesty of that copy: no line contains
   a digit (nobody has taken a duration measurement), and none contains a promise of
   resumption or unbounded time.
5. **`UIBackgroundModes` IS EXACTLY `[audio, processing]`** (`audio` — J-203 background
   playback; `processing` — this ruling, L-630). The build-ipa guard is re-pinned to that
   exact list; a second assertion pins `BGTaskSchedulerPermittedIdentifiers` to the one
   identifier AND that identifier to the Swift source that registers it (grep both sides).
   A third mode needs a new ruling. **This is App-Store-relevant behaviour**: the mode,
   the task and the entitlement question belong in the L-602 App Store memo beside the
   Tier C weights.
6. **THE HUMAN'S WORDS ARE THE REQUIREMENT.** "allow the import to take place in
   background while a person does other things in the app" is satisfied by (1) — the
   import now survives the human doing other things in the app — and by (2) the app
   *asks* for background time, which the human cannot be promised. "While a person does
   other things in the app" is what is claimed; nothing beyond it is.

**Affects:** `project.yml` (background modes + permitted identifiers),
`.github/workflows/build.yml` (the guard), `App/Sources/Features/Import/ImportModel.swift`,
`ImportView.swift`, `ImportContinuationCenter.swift` (new),
`App/Sources/Features/Library/{LibraryView,ImportBannerView}.swift`,
`App/Sources/PitchNotesApp.swift`, `Tests/Logic/Sources/PitchLogic/ImportContinuation.swift`
+ `ImportContinuationTests.swift`, `Docs/VERIFICATION-CHECKLIST.md`, `Docs/UX.md`,
`QUEUE.md` rows L-630 + L-634, and L-602 (the memo must name the mode).
## D-64 | 2026-12-03 UTC | Leto | RULED (**THE FIRST REAL DEVICE TRIP. THE HUMAN WALKED `Docs/VERIFICATION-CHECKLIST.md` ON AN iPHONE AND REPORTED THE RESULTS. EVERY FAIL IS LOGGED VERBATIM, EVERY ROOT CAUSE IS READ (NOT GUESSED), AND THE THREE RECOMMENDATIONS BECOME RULINGS: (a) THE IMPORT MUST BE ABLE TO RUN IN THE BACKGROUND, (b) THE TIER C WEIGHTS GO IN THE APP "FOR NOW" (STUDY / SIDELOAD ONLY — THE RAIL IS UNCHANGED), (c) THE APP MUST LET A HUMAN IMPORT A MODEL FILE FROM FILES SO THEY CAN USE TIER B / STRICTLY-PERMISSED WEIGHTS PERSONALLY.**)


**Context:** the checklist the human asked for was written by CI and LOCAL
proof only — D-51 §5 says nothing is device-verified, and every number in
`Docs/BENCHMARKS.md` is a runner number. The human then took the IPA to a
phone and walked the list. **THE RESULT IS A DEVICE VERDICT THAT OVERRIDES THE
CHECKLIST'S "CI" COLUMN EVERYWHERE IT DISAGREES.** This is the first real
device feedback in the project's history, and it found defects that no amount
of CI proved: **the graded session cannot start at all, the mixer's loop and
mute/solo do not touch the audio, the latency calibration has no UI, and the
Learn tab's tuner is still the mock singer.**

**Ruling (1) — THE DEVICE TRIP IS THE TRUTH; THE CHECKLIST IS CORRECTED.**
`Docs/VERIFICATION-CHECKLIST.md` gets a DEVICE column that carries the human's
own verdict for every numbered item they walked. The human's PASS/FAIL/NV
words are recorded verbatim. **NO DEVICE NUMBER IS FABRICATED (D-51 §5
survives):** the log records WHAT THE HUMAN OBSERVED, never a measurement we
did not take.

**Ruling (2) — THE ROOT CAUSES ARE READ, NOT GUESSED, AND EACH FIX IS A
SEPARATE ROW.** The five defects this trip exposed, with the code path that
causes each one (all read in this session, before any fix):

- **THE GRADED SESSION'S "START" IS GREYED OUT (the human's 5.1).** The
  launcher's part list is `Part.allCases.filter { $0.isSingableVoice &&
  rawTracks[$0] != nil }` — and `Part.vocals` is **NOT** a singable voice
  (`Part.swift`: the vocals stem is a structural marker). But a real import
  writes exactly ONE note track: `notes/VOCALS.json` (the two-stem shape,
  D-9). ⇒ `singableParts` is EMPTY ⇒ the Start button is disabled, no part
  chips appear, and the session can never run. The contract already has the
  right rule — `NoteTrackAssembly.carriesReferenceNotes` says the two-stem
  VOCALS **DOES** carry reference notes (that is not `isSingableVoice`) — the
  launcher simply never used it. **THE FIX: the launcher offers the parts
  that CARRY REFERENCE NOTES (the voice parts + the vocals stem).**
- **THE REGION LOOP LOOPS THE SLIDER, NOT THE AUDIO (the human's 4.6/4.8/4.9,
  and "the loop is basically functioning as a play or pause button").**
  `MixerPlayer.toggleLoopAroundCurrent()` changes the UI model only; the
  AUDIO's already-scheduled segment is never re-cut. Arm the loop while
  playing ⇒ the slider wraps at the loop's end (the UI-only wrap in
  `TransportModel.setPosition`) while the audio plays on to the end of the
  file — exactly "the region loop only loops the seeker/slider". Clear the
  loop ⇒ the truncated segment is still in force, so playback does not resume
  until the human drags the slider (a drag re-schedules) — exactly "loop off
  occurs only when I manually move the slider" and "it currently cannot play
  with loop off". **THE FIX: arming OR clearing the loop re-cuts the audio
  schedule, in both directions.**
- **MUTING ONE TRACK MUTES BOTH (the human's 4.3/4.4).** The PURE model is
  right (mute wins; soloed-but-muted is not an *effective* solo; a fader move
  never unmutes) and its 11 tests are green. **THE AUDIO LAYER WAS THE BUG:**
  `MixerPlayer.setMuted` re-applies ONLY the changed lane's gain. But
  muting the SOLOED lane silently DISARMS the solo (the muted lane is not an
  effective solo), which changes EVERY OTHER lane's resolved gain — and
  those lanes were never re-applied, so they stayed at the solo's zero ⇒
  **TOTAL SILENCE.** The same class of bug: the solo's effect on the other
  lanes was never shown, and a solo-silenced lane's readout said "muted", so
  the human read the solo as "the mute button activated". **THE FIX: any
  change that can alter another lane's resolved gain re-applies ALL gains,
  and the UI says "silenced by solo" (never "muted") for a solo-silenced
  lane.**
- **THE LATENCY CALIBRATION DOES NOT EXIST IN THE UI (the human's 7.5).**
  `LatencyCalibration` has `load`/`save`/`clear` in PitchLogic and the
  session READS it — but **nothing in `App/**` ever WRITES it.** There is no
  latency control in Settings and none in the Learn tab, so "the latency
  calibration does not work" is literally true: there is no calibration to
  work. The checklist's "CI" verdict for 7.5 was WRONG about the control
  itself. **THE FIX: a latency-calibration control in Settings (manual
  offset + reset, route-bound loopback where it can be measured), plus the
  badge in the Learn tab.**
- **"USE FILE FROM FILES" NEVER OPENS A PICKER (the human's 7.2).**
  `ModelDownloadService.adoptFromDocuments` SCANS the app's Documents folder
  for a file whose SHA256 matches — there is no document picker at all, so
  the human cannot choose a file. **THE FIX: a real document picker
  (`fileImporter`), then the same SHA256 verification, then the cache.**
  This is also recommendation (c) below.

**Ruling (3) — RECOMMENDATION (a): THE IMPORT MUST BE ABLE TO RUN IN THE
BACKGROUND.** The human's words: *"allow the import to take place in
background while a person does other things in the app"*. **THE HONEST
VERSION, RULLED (no over-claim):** the import already continues while the
user moves around the app (it is an async task, not a modal), and it must
KEEP doing so; **PLUS** the app registers a `BGProcessingTask` so iOS can
grant the work time when the app is backgrounded, **PLUS** the UI says
plainly what is true ("the import continues while you use the app; if iOS
suspends the app, re-open it and the import resumes from its last completed
stage"). **NO CLAIM OF UNBOUNDED BACKGROUND EXECUTION** — iOS decides how
long a background task runs, and the app must never promise otherwise
(D-12 honesty). A fully resumable, stage-by-stage import (the work that
makes the promise true) is a follow-up row, not a claim.

**Ruling (4) — RECOMMENDATION (b): THE TIER C WEIGHTS GO IN THE APP "FOR
NOW".** The human's words: *"any tierr C items that need my approval you can
put in the app for now - note tracks is curently very behind/poor"*, and
*"add all necessary weights in the app for now. i expect the basic pitch"*.
**THIS IS THE HUMAN'S OWN RULING AND IT IS RECORDED AS ONE — with the rail
UNCHANGED:** `nmp.onnx` stays **TIER C (D-46)**; **no sign-off promotes it**;
it is **NEVER** described as clean; it may **NEVER** ship in a commercial /
App Store build (X-401 unchanged); the in-app licenses screen keeps stating
the NC provenance. **WHAT CHANGES: the app SHIPS WITH THE WEIGHTS** (the
human's install must work offline, from the first launch, with no download
step and no "the model is missing" state). **THE IMPLEMENTATION THAT
RESPECTS BOTH RAILS: the weights are NEVER COMMITTED TO GIT (AGENTS §4's
rail stands) — CI DOWNLOADS them at BUILD TIME, verifies each against the
manifest's SHA256 trust anchor, and EMBEDS them in the app bundle as
resources.** The app then finds the bundled copy first and falls back to the
one-time download. Tier B (`htdemucs`) rides the same mechanism. **THE
DISTRIBUTION SCOPE IS UNCHANGED: study / sideload / personal use only.**

**Ruling (5) — RECOMMENDATION (c): THE HUMAN MUST BE ABLE TO IMPORT A MODEL
FILE FROM FILES.** The human's words: *"for tier B and other files with strict
permisions we will need add the ability to import the files... so people can
use them personally afterwards"*. **RULED: the Models screen grows a REAL
document picker for every model in the manifest.** The file the human picks
is verified against the manifest's SHA256 (the same trust anchor) and cached
under the canonical name — so a user who holds a licensed copy of a model may
use it personally. **WHAT THIS DOES NOT DO:** it does not make an unknown or
NC-licensed weight set ship-safe, and it does not weaken the SHA256 anchor —
a file that does not match is REFUSED and stated, never cached.

**Ruling (6) — THE LANE DEVIATION IS EXTENDED (D-63's precedent).** The
device trip's fixes touch `App/**` (the launcher's part list, the mixer, the
settings, the tuner) and `Engine/**` (the per-voice split, L-620). The
D-62/D-63 deviation is extended to **the rows this ruling opens**, on `main`,
one push per logical fix, never a known-red tree. `CONTRACTS.md` is NOT
renegotiated: the fixes below are additive or behaviour-restoring and change
no pinned JSON shape. **THE D-46/D-53 TIER C RAIL AND THE D-51 §5
NO-FABRICATION RAIL ARE UNAFFECTED.**

**Affects:** `Docs/VERIFICATION-CHECKLIST.md` (the DEVICE column), `QUEUE.md`
rows **L-623…L-631**, `App/Sources/Features/Learn/SessionLauncherView.swift`,
`App/Sources/Features/Mixer/MixerPlayer.swift`, `App/Sources/Features/Mixer/MixerView.swift`,
`App/Sources/Features/Settings/SettingsScreens.swift`,
`App/Sources/Features/Settings/ModelDownloadService.swift`,
`App/Sources/Features/Tuner/RibbonModel.swift`, `Engine/**` (L-620),
`project.yml` + `.github/workflows/build.yml` (the bundled weights),
`Models/manifest.json` (unchanged — it stays the trust anchor).

---

## D-63 | 2026-12-03 UTC | Leto | RULED (**THE HUMAN'S THIRD ISSUE LIST — D-62's LANE DEVIATION IS EXTENDED TO THREE NEW ITEMS, IN THE SAME CHAT, ON THE SAME TERMS: (1) THE DEMOS GO AWAY ONCE THE HUMAN HAS CONFIGURED SOMETHING, (2) THE VOCAL RANGES + CALIBRATION MUST BE VISIBLE, (3) THE IMPORT MUST SPLIT THE VOCALS BY VOICE (T1, T2, …) INSTEAD OF CALLING EVERYTHING "VOCALS".**)

**Context:** after the ten-item list was landed (L-601…L-619, nine of them
GREEN 9/9 and L-619 GREEN 9/9 on 47130137396@85fa172), the human filed THREE
more issues against the app they are testing on a real iPhone, in the same
chat that D-62 governs: *"remove the demos once you configure something"*,
*"when am i supposed to see the vocal ranges and calibration??"* and *"for the
track i import cause everything is being taken as vocals and is not being
seperated based on the voice e.g T11"*. The third one is the DEEPEST gap in
the product so far: the basic-pitch bridge has always returned the model's
MULTI-F0 POSTERIOR and P-303's voice assignment has always been able to turn
that posterior into per-part note tracks (measured: macro part accuracy 1.000
on the frozen SATB fixture and 0.989 on the moving one — Docs/BENCHMARKS.md
§5.3) — but the import path only ever read the bridge's DECODED note events
and wrote ONE flat track, so every imported song was "VOCALS" and no voice
ever existed. The human's questions are therefore a WIRING gap, not a research
gap, and they land in Paul-lane (`Engine/**`) and Jess-lane (`App/**`,
`Tests/Logic/**`) files — the same lane question D-62 already answered for the
ten items. The human's direct order in this chat ("continue", "do everything
yourself", "will continue from another chat") is the written authorization,
exactly as in D-62.

**Ruling:**
1. **D-62's DEVIATION EXTENDS to these three rows — L-620 (the per-voice
   split), L-621 (the ranges + calibration), L-622 (the demos) — and to the
   master verification checklist D-62 already names.** Leto may edit Paul-lane
   and Jess-lane files for these items, on `main`, in the dedicated main
   worktree only. Everything else in D-62 §2/§3/§4 survives verbatim: the
   branch rule, "one main push per logical fix", never push a known-red tree,
   CONTRACTS.md is not renegotiated by the hotfix work (any needed contract
   change is ADDITIVE and needs its own ruling), the D-46/D-53 Tier C rail is
   UNAFFECTED (`nmp.onnx` stays study/sideload-only, never called "clean",
   X-401 stays open), and the D-51 §5 no-fabrication rail is UNAFFECTED
   (nothing is device-verified; no device number may be invented).
2. **THE PER-VOICE SPLIT IS A WIRING OF PROVEN ENGINE CODE, NOT A NEW
   MODEL.** The salience posterior (P-302) and the assignment (P-303) already
   exist on `main`, are already measured on committed SATB fixtures, and the
   assignment's configuration is already pinned against the Python mirror by
   `VoiceAssignmentTests`. What is new is the PATH: the bridge's posterior is
   read (today it is discarded), the voice set is the USER's choice (the
   engine never guesses a voicing from the mix), and the per-part tracks reach
   the bundle.
3. **THE VOICE SET IS A CHOICE, NEVER A DETECTION.** The number of voices
   cannot be read reliably off a mix (a unison looks like one voice), and a
   WRONG voice is worse than no voice — so the import setup sheet asks what
   the song is. The mixed set keeps today's one-track shape; the barbershop
   sets ask for four (T1, T2, Baritone, Bass) or five (T1, T2, Baritenor,
   Baritone, Bass) parts.
4. **THE STEMS ARE THE OPEN DESIGN QUESTION, AND THE HONESTY RULE FOR THEM
   IS SET HERE.** A manifest part REQUIRES a stem file (C-1/V-rules), so a
   per-voice part needs per-voice audio. Any per-voice stem this work
   produces MUST be labelled for what it is: a pitch-tracked isolation is a
   BEST-EFFORT separation with audible bleed, never an "isolated voice"; and
   a guide stem (the mix gated to one voice's notes) is a GUIDE, not a
   separation. The UI says which one the human is hearing. **NO per-voice
   stem is ever presented as a clean voice, and NO per-voice result is
   device-verified until a human has listened to it.**
5. **THE NO-FABRICATION RAIL EXTENDS TO THE ASSIGNMENT'S ACCURACY.** The
   measured numbers are RUNNER numbers on committed fixtures (0.989–1.000
   macro part accuracy). A real song's split is a heuristic the human checks
   on the piano roll and corrects — the copy says so where the choice is
   made.

**Affects:** AGENTS §1/§3/§12 (deviation, bounded), QUEUE.md rows L-620,
L-621, L-622, `Engine/Sources/EngineCore/Transcription/VoiceTrackAssembly.swift`
(new), `Engine/Sources/EngineCore/Bundle/ImportOrchestrator.swift`,
`Engine/Transcription/BasicPitchTranscriber.swift`,
`App/Sources/Features/Learn/LearnView.swift`,
`App/Sources/Features/Library/BundleInspectorView.swift`,
`App/Sources/Shell/RootTabView.swift`,
`Docs/VERIFICATION-CHECKLIST.md`.

## D-62 | 2026-12-01 UTC | Leto | RULED (**THE HUMAN'S TEN-ITEM HOTFIX LIST — LETO EXECUTES ALL TEN, IN PAUL'S AND JESS'S FILES, ON `main`. The human's own words are the written authorization: "THE OTHER TWO PAUL AND JESS ARE DONE… SO DO EVERYTHING YOURSELF" and "Solve these issues yourself before we continue with m5". This DEVIATES from AGENTS §1/§12's lane ownership and from §3's "work happens ONLY on your own branch", and it is BOUNDED to those ten items (L-601, L-611…L-619, plus the mixer rows L-614/L-615/L-616). It is NOT a renewal of D-48 (which was bounded to M3 and ended at the `m3` tag) and it does NOT touch the M5 lane rows (J-5xx/P-5xx/L-5xx), whose normal ownership stands.**)

**Context:** The human filed a ten-item issue list against the shipped app (a
false "storage full" refusal on import, the instrument-remover having no
bypass, the thermal regulator not being optional, a note-tracker pipeline that
nothing calls, a drifting mixer seeker, the S/M buttons not doing what they
say, a misleading default dB, demo rows everywhere, missing progress
indicators, and a graded-session screen that is not Smule/Simply-Sing shaped),
then ordered that Paul and Jess are done and that Leto must fix all ten
himself before M5 continues. Several of the ten touch Paul-lane files
(`Engine/**`) and Jess-lane files (`App/**`, `Tests/Logic/**`); doing them
under the normal lane rules would require two other chats to act, which the
human has explicitly closed. AGENTS §1's "never act as another agent" rule
and §12's file-ownership map therefore conflict with a direct human order,
and the human order wins for this bounded set. The standing rule against
subagents (AGENTS §1) is UNAFFECTED: every read, search and line of code for
these ten items is Leto's own work, in Leto's own tools.

**Ruling:**
1. **AUTHORIZED SCOPE — exactly the ten items and their queue rows:** L-601
   (the false "storage full"), L-611 (the instrument-removal bypass), L-612
   (the optional thermal regulator), L-613 (the note-tracker pipeline),
   L-614/L-615/L-616 (the mixer three), L-617 (the demo rows), L-618 (the
   progress indicators), L-619 (the graded-session interface), plus the
   human's explicitly requested master verification checklist
   (`Docs/VERIFICATION-CHECKLIST.md`). Leto may edit Paul-lane and Jess-lane
   files **for these items only**.
2. **THE BRANCH RULE IS SUSPENDED FOR THIS SCOPE:** the work lands directly on
   `main` in the dedicated main worktree (`/home/sagestation/code/pitchnotes-ios-main-wt`),
   **never** in Paul's worktree (`/home/sagestation/code/pitchnotes-ios`) nor
   Jess's (`/home/sagestation/code/pitchnotes-ios-jess-wt`), and the stale
   `leto` worktree (`pitchnotes-ios-leto-wt`, at 7b74368) is NOT to be
   touched — it is far behind `main`. The "one main push per gate attempt"
   rule survives as one push per LOGICAL FIX, and each push is its own CI
   attempt; a known-red tree is never pushed.
3. **EVERYTHING ELSE STAYS:** CONTRACTS.md is not renegotiated by the hotfix
   work; no raw value, no `Part` case and no file-naming rule changes. If a
   hotfix needs a contract change, it is ADDITIVE and needs a separate ruling
   (and a DECISIONS entry) before it lands. The M5 lane rows stay with their
   owners. The D-46/D-53 Tier C rail is UNAFFECTED: the basic-pitch `nmp.onnx`
   weights remain study-only/sideload-only, never called "clean", and a
   commercial build must exclude or replace them (X-401). The D-51 §5
   no-fabrication rail is UNAFFECTED: M2/M3/M4 are NOT device-verified and no
   device number may be invented.
4. **HONESTY RAIL FOR THIS SCOPE:** each of the ten is either FIXED AND
   CI-GREEN or recorded as still open with the reason stated. A hotfix that
   cannot honestly be completed lands as a tested seam plus a written
   statement of exactly what remains — never as a silent no-op.

**Affects:** AGENTS §1/§3/§12 (deviation, bounded), QUEUE.md rows L-601,
L-611, L-612, L-613, L-614, L-615, L-616, L-617, L-618, L-619,
`Docs/VERIFICATION-CHECKLIST.md`, `Docs/HANDOFF-2026-12-01-HUMAN-10-ITEMS.md`.

## D-61 | 2026-11-29 UTC | Leto | RULED (**PLAN D11 — THE BEAT ESTIMATOR + THE CONTENT POLICY. madmom is BANNED (GPL-2.0 — never linked, never reimplemented-and-shipped as its output); `beat_this`'s license is UNKNOWN (probed its default branch: no LICENSE / LICENSE.md / license.md / License.txt; GitHub reports no license metadata) ⇒ NOT SHIPPED; the M5 beat hint is P-503's PLAIN SWIFT flux/autocorrelation estimator, and when a score exists P-304's real metre is preferred; BarbershopTags is LINK-OUT, NOT INTAKE, until its terms are verified.**)

## D-60 | 2026-11-29 UTC | Leto | RULED (**PLAN D6 — THE SOUNDFONT. **TinySoundFont = MIT, VERIFIED 2026-11-29 ⇒ TIER A, SHIP (the CODE).** The SF2 FONT is a separate artifact: the sample bundled in TinySoundFont's examples is UNNAMED/UNLICENSED ⇒ NOT shipped; `FluidR3_GM`, `TimGM6mb`, `A320U`, `GeneralUser GS` and `Sonatina` are UNVERIFIED as font files (X-311's per-file verification is still OPEN; FluidSynth the synth LIBRARY is LGPL and is never linked) ⇒ NOT shipped until a per-file verdict is recorded. **THE M5 REFERENCE-VOICE PATH DOES NOT DEPEND ON THE FONT AT ALL:** J-504 plays the N−1 voices from the bundle's ALAC stems (P-202) and/or an in-app PURE-DSP reference voice (Tier A by construction). Any verified font is HF-HOSTED and SHA256-verified like a model — it NEVER enters git.**)

## D-59 | 2026-11-29 UTC | Leto | RULED (**PLAN D5 — THE THEORY ENGINE. **THE M5 THEORY ENGINE IS A PURE SWIFT CORE (J-501):** pitch-class sets → triad/7th/inversion/roman numeral, Krumhansl-Schmuckler key detection from note histograms, meter from the score's real metre (P-304) or a beat hint. No ML, no network, deterministic, explainable, tiny — UNIT-TESTED on hymn-like fixtures (J-501's AC). **tonal.js = MIT, VERIFIED 2026-11-29 ⇒ an OPTIONAL accelerator via JavaScriptCore, never a dependency:** the Swift core must work alone, the AC is met with zero JS, and the tonal path is a later optimization that may never land without any milestone impact (AGENTS §1's portability rail — the core stays C/C++/Swift-portable).**)

## D-58 | 2026-11-27 UTC | Leto | RULED (**CONTRACTS v1.2 RATIFIED — NEW C-17 (the C-14 adoption-gate amendment: the CORROBORATION branch + the pinned `Agreement` metric, answering Paul's measured C-14 finding), NEW C-18 (`SessionResult`), NEW C-19 (`GradingConfig`), NEW C-20 (transposition/tempo mapping + the latency offset + the `tuningCents` preservation). ADDITIVE ONLY over v1.1.1. L-401 DONE.**)
**Context:** L-401 mandated contract v1.2 for M4 (SessionResult, GradingConfig,
the transposed NoteTrack mapping). Paul's P-304 session landed the v1.1.1
adoption rule implemented EXACTLY as written and MEASURED its consequence: the
committed fixture's raw 96 BPM score already agrees with the detected notes at
the contract metric (`before = after = 1.000000`), so the strict rule REFUSES a
score that is measurably better where grading cares (688/688 vs 672/688 frames
— it fixes exactly the 16 transition frames) with a 7.0 ms bar map. The gate
needed the corroboration branch and the metric pinned. **RECORDING NOTE (honest,
2026-11-28): the RATIFICATION happened 2026-11-27 in commit `5b36be8`
(CONTRACTS.md carries "v1.2 — RATIFIED 2026-11-27 UTC by Leto (D-58)") and
D-55/D-57 cross-reference this ruling — but this append-only ENTRY was omitted
(verified at the 2026-11-28 checkpoint: 57 `## D-` headings, the last
DECISIONS.md commit being `b5946e3`). This block records it late, unbackdated;
the ruling's substance is unchanged from what was ratified and referenced.**
**Ruling:**
1. **C-17 — the C-14 adoption gate (supersedes the v1.1.1 rule-4 consequence BY
   REFERENCE; D-47 stays on file, unedited).** The metric is PINNED in
   CONTRACTS.md: same-`midi` integer match, NO octave fold, one-to-one,
   `tolerance_s` default 0.25 on both-extended overlap, two-sided Dice
   `(matchedScore + matchedDetected) / (scoreCount + detectedCount)`, 0 when
   either side is empty. The gate:
   `used = (confidence >= 0.70) AND (after >= before) AND (after > before OR after >= 0.90)`
   — the IMPROVEMENT branch (`after > before`, D-47 §9) unchanged and still
   sufficient alone; the CORROBORATION branch (`after >= 0.90`, NEW — 0.90 is a
   ruling, not a derivation); **`after >= before` applies to BOTH branches**;
   the zero-agreement refusal preserved; refusal states its reason in the UI.
   The frame-level assignment delta (688/688 vs 672/688) stays REPORTED, never
   a gate input. **D-57 §4's inline predicate is the ABBREVIATION — C-17's text
   (with `after ≥ before` on both branches) is the authoritative form** (the
   P-404 row quotes it in full; D-57 is not edited). Paul implements (P-404,
   M4-gating); Jess reads `used` and MUST NOT re-derive the gate.
2. **C-18 — `SessionResult` (the grading output; C-5's deferred schema).**
   Per-note `{centsDeviation, coverage, sustain, hit}` — C-5's field names
   FROZEN — plus `confidenceBand`/`unison`/`transitional`/`notAssessable{Reason}`
   + `accuracy{overall, steady, transition}` + `gradingReference.source` + the
   C-20 environment + `grade ∈ {A,B,C,D,F}` + `config` BY VALUE. LOCAL-ONLY.
   The D-54 policy fields are pinned here (confidence REPORTED, never a weight;
   UNASSIGNED excluded VISIBLY with reason "unassigned"; steady vs transition
   reported SEPARATELY).
3. **C-19 — `GradingConfig` (the user-tunable grading configuration).** Every
   tunable is BOUNDED (`toleranceCents [10,50]` clamped-and-reported; `weights`
   must sum to 1.0, never silently normalized) — the settings must not be able
   to make the scoring dishonest (AGENTS §11).
4. **C-20 — transposition & tempo mapping + latency + tuning.** The transform
   is a VIEW, never a rewrite; the overlay maps IDENTICALLY to the track it
   corrects; **`tuningCents` is PRESERVED under transposition** (a +32c
   recording shifted +2 grades against +32c); **the latency sign is PINNED:
   ≥ 0 = live is LATE, compare live `t` against reference `t − latencyOffset_ms`**;
   home DEVICE-LOCAL.
5. **ADDITIVE over v1.1.1:** every pre-existing file's on-disk
   `contractVersion` string is UNCHANGED (`"v1.1"` — the schema-FAMILY string;
   the NEW C-18/C-19 files carry `"v1.2"`); the JSON shapes are pinned, NOT the
   Swift type names (D-52's rule); breaking changes still require a new version
   + Leto ruling + a migration task.
6. **ACKS (the L-006 precedent):** if a lane does not ack in its next LOG line,
   the ratification STANDS and the ack is recorded OUTSTANDING; the milestone
   does not stall for it. At the 2026-11-28 checkpoint Jess's ack is
   OUTSTANDING (her lane has not yet acted in M4); Paul's implementation duty
   is P-404.
**Affects:** CONTRACTS.md (v1.2 @5b36be8), C-13.2/C-14, C-17/C-18/C-19/C-20,
L-401 (DONE @5b36be8), L-402/L-403, P-404 (M4-gating), J-401/J-402/J-405/J-406,
QUEUE.md, Docs/BENCHMARKS.md §7.

## D-53 | 2026-11-27 UTC | Leto | RULED (**THE M4 WEIGHTS POLICY — `nmp.onnx` stays TIER C (D-46: no sign-off path exists), M4 proceeds for SIDeload/research, a COMMERCIAL build must EXCLUDE Tier C weights or name a replacement, and X-401 is OPENED for that replacement path (non-gating for M4, GATING for L-602). No new Tier C weights enter M4.**)
**Context:** M4 opens with three weight sets in the tree, at three tiers: **SwiftF0
(Tier A, MIT, no training data)**; **htdemucs (Tier B, D-30 — human sign-off
OUTSTANDING before commercial)**; **basic-pitch `nmp.onnx` (TIER C, D-46 —
MAESTRO + MedleyDB-pitch are CC BY-NC-SA 4.0 and iKala is academic-only, all three
were TRAINING data; NO human sign-off can promote it, because the constraint is the
DATA's license, not our risk appetite)**. M4's learner-mode path grades against
basic-pitch-derived note tracks (P-301/P-302/P-303), so the tier question is live at
the first milestone that could plausibly be mistaken for a distribution milestone.
**Ruling:**
1. **M4 MAY PROCEED in full for SIDeload / research builds** (D-3: v1 is
   sideload-first). The Tier C weights ride in the model manifest, the spikes,
   and the app's optional download path exactly as they do today. **Nothing in
   M4 changes the sideload story.**
2. **A COMMERCIAL (App Store) build MUST EXCLUDE the Tier C weights** — the
   basic-pitch `nmp.onnx` note-transcription weights — **or name a
   replacement**. Concretely at L-602 (the App Store memo): either the
   note-tracking feature ships with a differently-trained model, or it does not
   ship in the commercial build (feature off, honestly labeled — D-46 §4's
   wording). **The exclusion is a BUILD-CONFIGURATION concern, not a code
   concern**: the engine code (basicpitch.cpp, MIT/Apache-2.0) stays shippable;
   only the WEIGHTS are excluded.
3. **X-401 IS OPENED (owner: Leto; non-gating for M4, GATING for L-602):** the
   commercial replacement path for the basic-pitch weights. Three candidates,
   in the order they will be evaluated: (i) **the dettato transcriber port**
   (P-307, Apache-2.0 code AND weights — TIER B, D-45: shippable with the
   recorded risk + the human sign-off); (ii) **a clean retrain on the X-301
   synthetic SATB path** (D-46 §6; produces Tier A weights by construction);
   (iii) **exclusion** (the note-tracking feature does not ship commercially).
   X-401's deliverable is the ruling naming which path ships.
4. **NO NEW TIER C WEIGHTS IN M4.** Any model/dataset entering the M4 window
   (grading fixtures, a vibrato model, anything) goes through AGENTS §9's
   intake ({url, license, purpose, ship/study verdict} + a Leto ruling). The
   standing AGENTS §9 sentence is unchanged; this entry applies it to M4.
5. **The Tier B sign-off (htdemucs D-30 + dettato D-45) remains OUTSTANDING and
   HUMAN-OWNED** — visible in QUEUE's BLOCKED section, surfaced at natural
   checkpoints (L-403, L-602), never blocking a sideload milestone.
**Affects:** L-602, X-401 (NEW), P-307, X-301, D-30, D-45, D-46, the M4 gate,
the J-204 licenses screen (unchanged — already D-46-correct).

## D-54 | 2026-11-27 UTC | Leto | RULED (**THE M4 GRADING CONFIDENCE + HONESTY POLICY — what J-401 does with low-confidence, PROVISIONAL, UNASSIGNED and unison notes; confidence is REPORTED, never a scoring weight; STEADY vs TRANSITION accuracy is reported SEPARATELY on the M3 template; synthetic-only numbers are labelled synthetic.**)
**Context:** C-14/D-41 fixed which notes enter grading (UNASSIGNED excluded by
default; unison grades per-part; absent parts dimmed) but left open how the
SESSION RESULT represents what was excluded, and whether confidence adjusts a
note's grade weight. The M3 close-out produced the honesty template this policy
generalizes: the part-aware macro 1.000 (frozen) / 0.988953 (moving) hid the
STEADY 1.000 vs TRANSITION 0.4074 split until both were reported (BENCHMARKS
§5.3.2 — "read both numbers, the lower one is the honest one").
**Ruling:**
1. **UNASSIGNED notes (confidence < 0.50, C-10's band) are EXCLUDED from
   grading by default (C-14, unchanged) — and the exclusion is VISIBLE, never
   silent.** `SessionResult` (v1.2) carries `notAssessable` counts (per part
   and total), and the UI must show a "not assessable" state — a dimmed count
   with its reason — wherever a grade is shown. A grade computed from a subset
   of the phrase must never look like a grade of the whole phrase.
2. **PROVISIONAL notes (0.50 ≤ c < 0.80) ARE GRADED, at FULL weight.**
   **Confidence is REPORTED per note (`SessionResult` carries the reference
   note's band beside each graded note), NEVER used as a scoring weight.** The
   reason is the same one that keeps salience out of the DTW (C-12/P-304): the
   assignment confidence is an UNCALIBRATED posterior — multiplying a grade by
   it would smuggle an uncalibrated filter into a decision path, make grades
   incomparable across bundles, and double-punish a singer for the ENGINE's
   uncertainty. If the engine is unsure, that is the engine's honesty to show,
   not the singer's penalty to carry.
3. **UNISON notes keep C-14's rule unchanged: grading stays PER-PART** — a
   unison never merges two singers' frames into one grade and never
   double-counts one singer. The unison flag is reportable per note but
   changes NO math in v1.2.
4. **STEADY vs TRANSITION accuracy is reported SEPARATELY wherever an accuracy
   number is published** — in `SessionResult` (v1.2's optional split fields)
   and in every M4 benchmark row. The template is M3's: BOTH numbers always,
   the lower one quoted first, a macro number alone is NOT an honest report.
   The transition window for grading is NOTE-level: a graded note is
   TRANSITION-class when it starts within **50 ms** after the preceding note of
   the same part ends (the M3 note-event tolerance; legato transitions are the
   hazard), else STEADY; the first note of a part is STEADY. Where no
   consecutive-note boundary exists in a part, that part has no transition
   class and the split says so.
5. **EVERY M4 ACCURACY NUMBER IS SYNTHETIC UNTIL REAL FIXTURES LAND, and is
   labelled synthetic where it appears** — same rule as BENCHMARKS §5.3.3. No
   real-acapella grading accuracy exists in this repo (no real fixture is
   committed; licensing), so no such claim may be made.
6. **The grading reference pipeline is UNCHANGED:** correction overlay (C-11)
   → score-informed (C-14's gate — see D-58 for the v1.2 amendment) → heuristic
   (C-10), and the UI must still state which reference graded the session.
**Affects:** J-401, J-402, J-405, CONTRACTS v1.2 (D-58), Docs/BENCHMARKS.md §7
(M4), AGENTS §11 (restated, not amended).

## D-55 | 2026-11-27 UTC | Leto | RULED (**THE GRDB DEPENDENCY — J-404's session history uses GRDB.swift, pinned `exactVersion 7.6.1` (MIT, verified upstream), wired by LETO in project.yml only; the schema owner is JESS's lane; the static-link story is proven by the build-ipa patch + verify pair.**)
**Context:** D-4 (M0) ruled "session history = GRDB (MIT) in M4 (J-404)". M4 is
open; the pin must exist BEFORE Jess adds code against it, and per the lane
rules Jess must not add dependencies herself (AGENTS §12: `project.yml` is
Leto's; the new-dependency rule is AGENTS §9's intake + a Leto ruling).
**Facts verified this session (primary sources, upstream repo):**
- **License: MIT** (`gh api repos/groue/GRDB.swift/license` → `spdx_id: MIT`).
- **v7.6.1** (2025-07-23, the newest release whose package manifest declares
  **swift-tools-version 6.0**). The reason this matters: the repo's local fast
  loop is the **`swift:6.0` docker image** (Paul's and Jess's documented loop),
  and v7.7.0+ manifests declare tools **6.1** — a manifest a Swift 6.0
  toolchain cannot parse. Pinning 7.6.1 keeps BOTH the macOS runner (CI) and
  the docker loop able to resolve the same version. (Live docker probe:
  `swift package resolve` + `swift build` + run of a GRDB-dependent executable
  under `swift:6.0` — passed; `libsqlite3-dev` is present in the image.)
- **Platforms:** iOS 13+ / macOS 10.15+ — under our iOS 16.0 floor (D-3).
- **Static linkage:** the `GRDB` product is a plain `.library` (static by
  default in SPM); the dynamic variant is a SEPARATE product (`GRDB-dynamic`,
  `type: .dynamic`) that nothing references. The build-ipa patch step strips
  `type: .dynamic` lines from every checkout manifest — for GRDB that deletes
  only the unused `GRDB-dynamic` product line, and the verify step (otool -L
  must show /usr/lib and /System deps only) still guards the outcome. SQLite
  links the SYSTEM libsqlite3 on Apple platforms (no bundled .framework, no
  new @rpath surface).
**Ruling:**
1. **Pin: `exactVersion: "7.6.1"`** — the XcodeGen spelling in `project.yml`
   (the OnnxRuntime precedent), `.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.6.1")`
   in any SwiftPM manifest (the manifest spelling differs from XcodeGen's —
   measured, see the probe). **A version bump is a Leto ruling** (D-13
   precedent), with the docker-loop tools-version consequence re-checked.
2. **WIRING IS LETO'S:** `project.yml` gains the package entry + the app-target
   dependency (this session). **JESS adds GRDB to her own PitchLogic
   `Package.swift` when J-404 starts** (that file is her lane) and must NOT
   invent a second version pin — one resolved version across the graph, or SPM
   fails resolution. Jess's local docker loop needs `libsqlite3-dev` (present
   in `swift:6.0`, verified by the probe).
3. **Schema owner: JESS's lane** — the sessions table schema, migrations, and
   the store code are J-404 (Tests/Logic for the pure logic, App/ for the
   views). **Migration discipline: additive-only** (new columns = new versions;
   ALTER TABLE ADD COLUMN), mirroring the CONTRACTS absence rule: an old
   database must open and behave as it did.
4. **The history is LOCAL-ONLY** (AGENTS §0's offline rail): no network, no
   sync, no export beyond the J-404 session-JSON export the user triggers.
5. **D4 stands unchanged** (JSON index = M2 library; GRDB = M4 history; no
   third persistence layer without a ruling).
**Affects:** `project.yml` (this session), J-404, D-4, build-ipa's patch/verify
pair, the docker loop docs.

## D-56 | 2026-11-27 UTC | Leto | RULED (**THE M4 DEVICE-DEMO GATE POLICY — the M4 code gate does NOT require the device trip, but the device leg must be RUN or EXPLICITLY WAIVED at gate time; the human ask is for ONE trip covering the M2+M3+M4 legs together; D-51's no-fabrication rule stands.**)
**Context:** D-51 waived the M2+M3 device demo explicitly (NOT RUN). AGENTS §8's
device RTF / peak RSS / thermal are still UNMEASURED; M2 and M3 are NOT
device-verified. M4's own demo (PLAN.md) adds the learn-a-part loop (pick Bass →
focus mix → count-in → sing → live hits → grade + heatmap → retry weak phrase →
history trend → shift key +2 → re-sing → still aligned; log the latency
compensation result). The dispatch asks: does the M4 gate require the human trip?
**Ruling:**
1. **The M4 CODE gate closes on the same evidence class as M3's:** every
   blocking CI job green on `main` at the gate sha + contracts v1.2 ratified +
   every gate row DONE or explicitly waived. **The device trip is NOT a code
   gate blocker.**
2. **The device leg at gate time must be in exactly one of two states: RUN
   (logged in the rows, verbatim) or EXPLICITLY WAIVED with the human ask
   outstanding.** A waiver is visible (D-48 §5/D-51 §5 posture), names the
   ask, and never claims device verification. **NO DEVICE NUMBER MAY EVER BE
   FABRICATED** (D-51 §5 — unchanged). §6 of BENCHMARKS stays empty until a
   human fills it.
3. **THE HUMAN ASK IS FOR ONE TRIP covering M2+M3+M4 legs together** — the
   device work is cumulative (import → separation → roll → corrections →
   scores → NOW the learn-a-part loop), so one iPhone 12 Pro Max session with
   the 84 MB htdemucs weights walks all three checklists (J-210 + L-205 + the
   M4 loop) and logs the device RTF / peak RSS / thermal ONCE. Splitting the
   ask per milestone triples the human cost for no extra evidence.
4. **J-206, J-207, L-205, J-210 stay OPEN** and gain the M4 loop as their
   riding checklist at L-403. **Push for the trip** — surface it at natural
   checkpoints (L-403's close-out, the handoff), never every turn.
5. **The latency-compensation number (PLAN M4 demo) is device evidence when
   measured on device, and a runner/dev-box number otherwise — labelled as
   such wherever it appears.**
**Affects:** L-403, J-206, J-207, L-205, J-210, Docs/BENCHMARKS.md §6, D-51
(stands unchanged).

## D-57 | 2026-11-27 UTC | Leto | RULED (**THE M4 SEQUENCING — P-304 is merged INTO M4 (paul→main #23 @f159290, evidence run 46063008723@a65d0f8); J-406 lands EARLY in Jess's M4 sequence (before her first UI row that would touch score types); PAUL takes main's P-304 row on rebase (he already did — the branch was re-pointed per D-52 §2); both lanes are told in LOG.**)
**Context:** D-52 ruled P-304 an M4 row claimed by Paul. Paul has since LANDED
it: `origin/paul` @`a65d0f8`, run 46063008723 GREEN (9/9), EngineCore 316/316
locally, with the measured numbers (bar-map max error 7.0 ms ≤ 50 ms AC;
alignment confidence 0.990145; score-informed 688/688 vs heuristic 672/688 —
the score fixes exactly the 16 transition frames; the 60 BPM variant
demonstrates the TRUE adoption branch). D-50's M3 waiver stands — **P-304 ships
INTO M4, not M3** (D-52 §1/§2). His session also surfaced a real C-14 contract
question (the adoption gate refuses a perfectly-corroborating score) — ruled in
D-58, and the resulting one-predicate code change is filed as P-404.
**Ruling (the ordering, for both lanes):**
1. **P-304 IS MERGED INTO M4 NOW** — `leto: merge paul→main #23 @f159290` (the
   snapshot-merge convention; main had not moved since Paul branched, so the
   content is exactly run 46063008723's tree).
2. **J-406 (Jess) LANDS EARLY — before Jess's first M4 UI row that would
   reference the score types** (J-401's grading consumes the score-informed
   reference only through C-14, so J-401's pure-Swift core is NOT blocked; the
   ordering binds UI work). Until J-406 lands, the two type sets agree BY JSON
   (pinned byte-exact by Paul's tests, with the macOS-vs-Linux double-repr
   hazard handled at the binary-exact 0.75 value — his a65d0f8 fix). **Jess
   must NOT re-derive or re-pin the JSON; she consumes.**
3. **PAUL: `main` carries your accepted claim — on your next rebase TAKE
   `main`'s P-304 row** (flip it to "DONE (merged to main @f159290)") and do
   not re-land any queue hunk. His score fixture is NOT yet a bench-v2 input —
   extending `bench_v2.py` is a one-file change he may claim when he wants it
   (the file lives in his Tests/Spikes lane; it was authored under D-48 but
   ownership of the directory is his).
4. **P-404 (filed by this ruling, M4-gating): the aligner's `used` predicate
   gains D-58's corroboration branch** — `used = confidence ≥ 0.70 AND
   (after > before OR after ≥ 0.90)` — with tests pinning BOTH branches and
   the refusal case (no improvement AND after < 0.90). Until it lands, the
   shipped predicate (strict improvement only) is the M3-era rule and must not
   be described as the v1.2 rule.
5. **No lane may claim another lane's row** (AGENTS §1/§12 — D-48's deviation
   is ENDED; it is not renewed for M4).
**Affects:** QUEUE.md (P-404 NEW), D-52, D-58, J-406, P-304, P-404, the LOG.

## D-52 | 2026-11-27 UTC | Leto | RULED (**THE P-304 CLAIM IS ACCEPTED — AS AN M4 ROW, NOT AN M3 ONE. D-50's M3 BOUNDARY STANDS; D-50 §3's RATIONALE IS CORRECTED by Paul's new evidence (the local Docker Swift loop EXISTS). The score-contract type collision is RULED: the same-name option is DEAD, the namespaced `ScoreContract.*` option is ADOPTED, and the one-line Jess-lane typealias migration is filed as J-406.**)
**Context:** Paul is running the last M3 session on the human's explicit order
(*"conclude the M3 lane … P-304 → P-306 … DO NOT stop halfway"*) and has **claimed
P-304** (`origin/paul` @`e1bd6bb`, *"queue: claim P-304"*). His claim states that it
**supersedes the D-48 §5 waiver** of that row and gives the reason: **the waiver's
stated rationale does not hold** — D-50 §3 said a parser + DTW aligner would "land
blind (no local Swift toolchain, CI-only verification)", but **the local Docker Swift
loop (`docker run --rm -v "$PWD":/src -w /src/Engine swift:6.0 swift test`) runs the
whole EngineCore suite locally**, so P-304 can be **verified BEFORE it is pushed**.
That is **new evidence** about a ruling I made minutes ago, so AGENTS §1's procedure
applies: **append a new entry and rule again** (D-50 is NOT edited — append-only).
A second, cross-lane question came with the claim: **Paul's score-contract types
would collide by NAME with Jess's existing `ScoreNote` / `ScoreNoteList` /
`BarMapEntry` / `ScoreAlignment` / `ScoreAlignmentFile` / `ScoreAlignmentResult` /
`ScoreAlignedNote` / `ScoreAgreement` + the `ScoreImportService` seam**, which live
in `Tests/Logic/**` — **JESS's lane**, which Paul may not edit. He measured that two
imported modules exporting the same public type name make an unqualified reference
**"'X' is ambiguous for type lookup in this context"**, and that
`Tests/Logic/Tests/PitchLogicTests/ScoreReviewTests.swift` and
`App/Sources/Features/Notes/ScoreReviewView.swift` both use those names
unqualified ⇒ the same-name option ALONE would turn **`logic-tests` AND
`build-ipa` RED in files he may not touch**. He chose **option (b)**: EngineCore
defines its OWN **namespaced** `ScoreContract.*` types with the **IDENTICAL JSON
shape** (C-13.1/C-13.2), pinned by a unit test asserting the exact JSON, with the
end-state migration being a **one-line-per-type Jess-lane typealias**.

**Ruling:**
1. **P-304 DOES NOT SHIP IN M3 — D-50 §1/§2 STAND.** `m3` is tagged at `b24ce9a`,
   the M3 gate run is green, and the M3 claim is unchanged: **"per-part note tracks
   + the salience + the correction overlay"** — **NOT** "score alignment works". The
   waiver stays visible in the M3 milestone header, in PLAN.md, and on the board,
   because **it is what the M3 milestone's claim boundary was**. Re-opening a
   tagged milestone is not how a conflict is resolved (AGENTS §3).
2. **P-304 IS CLAIMED AND `DOING` — AS AN M4 ROW.** Paul's claim (`e1bd6bb`) is
   **ACCEPTED**. The row was carried into M4 by D-50 and is now an **active M4
   row** in Paul's lane. **The board is updated so that Paul does NOT need to
   re-land his claim hunk after rebasing onto `main`** (his queue edit and Leto's
   M4 seed touch the same line; `main` already carries the accepted claim, so on
   rebase **take `main`'s version of the P-304 row** — the claim is already
   recorded there).
3. **D-50 §3's RATIONALE IS CORRECTED; D-50 IS NOT EDITED.** Paul is right about
   the verification mechanism: **the local Docker Swift loop exists**, so "no local
   Swift toolchain, CI-only verification" was **overstated**. The waiver's *real*
   and narrower reason was the **M3 close-out window**: the human's D-48 order
   closed the milestone, and shipping a parser + DTW aligner into a milestone being
   closed under that order was the risk that was actually being managed. **That
   reason now applies to M4, where the row is being built with local verification
   available.** The M3 boundary (§1) is unaffected; only the stated reason is
   corrected, and the correction is on the record.
4. **THE SCORE-CONTRACT TYPE COLLISION IS RULED — option (a) is REJECTED, option
   (b) is ADOPTED.** **The same public type names in EngineCore and PitchLogic are
   DEAD**: Paul's measurement (same name in two imported modules ⇒ *"ambiguous for
   type lookup"* ⇒ `logic-tests` and `build-ipa` red in files outside his lane) is
   the deciding evidence, and it is the same failure D-33's "one semantic, never
   two" principle exists to prevent. **EngineCore defines its OWN engine-side
   types under `ScoreContract`** (`.Note`, `.NoteList`, `.Alignment`,
   `.BarMapEntry`, `.AlignmentResult`, `.AlignedNote`, `.Agreement`,
   `.CorrectionOperation`) with the **IDENTICAL JSON shape** (C-13.1/C-13.2),
   **pinned by a unit test that asserts the exact JSON**. Until the end-state
   migration lands, the two type sets agree **BY JSON** — the wire format that is
   what actually crosses the lane boundary.
5. **THE END-STATE MIGRATION IS A JESS-LANE ROW: J-406.** One line per type in
   PitchLogic — `public typealias ScoreNote = ScoreContract.Note` etc. — after
   which the app's call sites need **NO** change and the D-33 residue collapses to
   **zero** (literally one semantic type). Paul does **NOT** make that edit (it is
   Jess's lane); **Leto files it as J-406** and the human may run it under D-48 if
   Jess's lane is closed. **J-406's AC:** the EngineCore suite + `logic-tests` +
   `build-ipa` are green with the namespaced types in place, and
   `ScoreReviewTests.swift` + `ScoreReviewView.swift` compile **unchanged**.
6. **NO CONTRACT VERSION CHANGE.** `CONTRACTS.md` is **untouched**: it pins the
   **JSON shape** (C-13.1/C-13.2) and the **optionality** of the score, and it
   names **no Swift type**, so the namespacing is an **implementation detail**, not
   a wire change. Leto owns `CONTRACTS.md` and rules that **v1.1.1 stands**.
7. **THE MERGE PATH IS UNCHANGED AND IS AN M4 MERGE.** The work lands on
   `origin/paul`; **Leto merges it like any other lane snapshot — INTO M4, not
   into M3.** Paul touches neither `main` nor `CONTRACTS.md` / `DECISIONS.md` /
   `PLAN.md` / `.github/**` nor Jess's `Tests/Logic/**` + `App/**`.

**Affects:** `QUEUE.md` (the P-304 row → `DOING` with Paul's claim; the new
J-406 row; the M4 header's carried-in bullet; the LOG) · `DECISIONS.md` (this
entry; **D-50 is NOT edited**) · `CONTRACTS.md` (**unchanged** — v1.1.1 stands) ·
PLAN.md (the M4 section's carried-in line). Task IDs: P-304, J-406, L-304.

---

## D-51 | 2026-11-27 UTC | Leto | RULED (**THE M2+M3 DEVICE DEMO IS EXPLICITLY WAIVED — IT WAS NOT RUN.** The human-owned legs of the M2 and M3 gates (L-205 + J-210) are **NOT RUN**: they need an iPhone 12 Pro Max, the 84 MB `htdemucs` weights and a human, and no such run has happened. D-48 §4 allows the gate to close with a **recorded human waiver** of the device demo and **forbids a fabricated device result** (AGENTS §11). This entry is that waiver — made **visible**, never a silent omission.)
**Context:** The M2 demo (L-205, carried from M2 by D-38) and the M3 demo (J-210)
were always planned as **ONE trip** on one device: a real SDA FLAC import → staged
progress → cancel leaves NO partial bundle → re-import → VOCALS/INSTRUMENTAL → the
mixer (solo / focus mix / mute / fader glide) → seek + region loop → a detuned
recording shows the tuning offset AND the ribbon reference adjusts → the 5-part
roll with confidence shading → correct a note → import a hymn MusicXML → alignment
improves → export UltraStar `.txt` → **play it in an external UltraStar-family
player** → storage + delete → airplane mode AFTER the one-time model download.
**No human has performed this run.** The M3 gate is otherwise complete (the code
gate is green), and the human owner has ordered the milestone closed now and M4
opened (D-48). Stalling M3 on a human leg is exactly what D-38's precedent
(§2's "carried, NOT claimed as done") already established for M2.

**Ruling:**
1. **THE DEVICE DEMO IS WAIVED — EXPLICITLY, FOR BOTH MILESTONES.** L-205 and
   J-210 are **NOT RUN** and are **NOT claimed as done**. They **stay open on the
   board** (they are rows, not history) so the next human who has the device can
   still run them and log the result; but **neither M2 nor M3 is
   device-verified**, and neither may ever be described as such.
2. **AGENTS §8's DEVICE NUMBERS REMAIN UNMEASURED.** The **device RTF**, the
   **peak RSS** (`Darwin task_info phys_footprint`) and the **thermal state**
   are the ONLY source of the A14 budgets, and they are **absent**. Therefore
   **every separation and note-tracking number in `Docs/BENCHMARKS.md` is a
   RUNNER / DEV-BOX number**, and the device-budget columns stay empty. The
   rows that depend on a device reading — **J-206** (the separation wall-time →
   RTF / peak-RSS / thermal readout), **J-207** (the runtime model download +
   the offline path), **L-205** and **J-210** — **stay OPEN**.
3. **THE IN-APP COPY MUST NOT IMPLY A DEVICE-VERIFIED QUALITY.** No screen may
   claim a separation or assignment accuracy that was only measured on runner /
   dev-box / synthetic fixtures. The honesty rail of AGENTS §11 applies to the
   UI copy as much as to the docs: **do not promise perfect 5-way separation** —
   the app is designed for bleed (focus mixes, per-note confidence, note-track
   grading, score alignment).
4. **THE M2/M3 SEPARATION NUMBERS REMAIN RUNNER NUMBERS.** §4 and §4.1/§4.2 of
   `Docs/BENCHMARKS.md` (the htdemucs RTF 36.32 / peak RSS 1805 MB rows) are
   **Linux dev-box** measurements and are already env-labelled as such; this
   ruling does not change them, it fixes what they may be **called**.
5. **NO FABRICATION.** No device RTF, no peak RSS, no thermal reading and no
   "the demo passed" claim may be written anywhere — not in `Docs/BENCHMARKS.md`,
   not in `QUEUE.md`, not in the app. If the human runs the demo later, the
   numbers are logged **on the rows that are still open**, as they are measured.

**Affects:** `PLAN.md` (the M3 milestone header's device-demo waiver block) ·
`QUEUE.md` (the M3 header, the BLOCKED section, L-205, J-210, J-206, J-207) ·
`Docs/BENCHMARKS.md` §6 (still empty — the device report is P-603's job at M6) ·
AGENTS §8 (the device budgets remain UNMEASURED). Task IDs: L-205, J-210, J-206,
J-207, L-304.

---

## D-50 | 2026-11-27 UTC | Leto | RULED (**P-304 IS WAIVED FOR M3 AND CARRIED INTO M4 — the MusicXML parser + the DTW aligner (the ENGINE side of score alignment) does NOT ship in M3.** D-48 §5 requires that any gate row dropped inside the close-out order be a **VISIBLE** decision in `PLAN.md` / `QUEUE.md` and in the milestone header — not a quiet omission. This entry is that visible decision, so the waiver is a ruling and not a chat note.)
**Context:** P-304 is *"Score-informed alignment hook: MusicXML import (D10: minimal
Swift parser for note events), DTW align score→audio salience/note track, snap
NoteTrack when confidence high; `score.musicxml` in bundle; manual-correction API"*
— an **L**-sized engine row with an AC of *"synthetic score+audio aligns ≤50 ms;
alignment improves assignment on synthetic"*. It was one of the M3 gate rows
(PLAN M3's merge gate: P-301…P-306). Its **consumer** side (J-304 — the score
import + the alignment review UI) is **already merged and green** on `main`
(`c944d79`, run 45893306197). D-40 already ruled that the MusicXML parser is
**optional** for M3 and that score alignment is **optional-not-required for
grading**; the consumer therefore already had to survive the parser's absence,
and it ships the honest `ScoreImportError.parserUnavailable` state.

**Ruling:**
1. **P-304 IS WAIVED FOR M3 AND CARRIED INTO M4 — IT IS NOT DROPPED.** The row
   **stays OPEN**, moves into the **M4** section of the board, and keeps its
   original acceptance criteria intact (≤50 ms alignment on synthetic +
   alignment improves assignment on synthetic).
2. **THE ENGINE SIDE OF SCORE ALIGNMENT DOES NOT SHIP IN M3.** What ships is
   Jess's **consumer** side, which **ships the honest `parserUnavailable`
   state**; the **no-score path is unaffected**, and **nothing claims that
   score alignment works**.
3. **WHY.** The M3 window is the human's D-48 close-out. A MusicXML parser + a
   DTW aligner landed **blind** — no local Swift toolchain, CI-only verification,
   no human able to look at a rendered alignment — would put an **unverified
   feature** into the milestone instead of an honest gap. A visible gap that
   M4 closes is strictly better than a shipped-but-unvalidated aligner. (D-40's
   "the score is OPTIONAL" ruling already makes this the consistent reading:
   no-score is a supported, first-class mode.)
4. **THE M3 CLAIM IS PRECISELY THIS.** M3's claim is **"per-part note tracks +
   the salience + the correction overlay"** — **NOT** "score alignment works";
   **NOT** "voice assignment works on real acapella" (the numbers are
   **synthetic**: macro part accuracy **1.000** on the frozen chord and
   **0.988953** on the moving progression, whose **STEADY** frames are **1.000**
   and whose **TRANSITION** frames are **0.4074074074074074** — **both** are
   reported, and the lower one is the honest one); and **NOT** "perfect 5-way
   separation" (AGENTS §11 — the app is designed for bleed).
5. **THE WAIVER IS VISIBLE IN THREE PLACES,** as D-48 §5 requires: the **M3
   milestone header in `PLAN.md`** (a dedicated waiver block), the **M3 merge
   gate line and the P-304 row in `PLAN.md`**, and the **board** (the M3
   milestone header's waiver block, the P-304 row itself, and the BLOCKED
   section). It is also recorded **here**, so it is a ruling.
6. **NO CONTRACT CHANGE.** `CONTRACTS.md` is untouched — the bundle's optional
   `score.musicxml` and the score-alignment metadata were already additive and
   optional under v1.1.1, and a consumer that reports `parserUnavailable` is
   exactly the state the contract already allows.

**Affects:** `PLAN.md` (the M3 header's P-304 waiver block, the M3 merge-gate
line, the P-304 table row, the M4 "carried in" line) · `QUEUE.md` (the M3
header's waiver block, the P-304 row — which moves to M4, and the BLOCKED
section) · `DECISIONS.md` (this entry). No contract version change. Task IDs:
P-304, J-304, L-304.

---

## D-49 | 2026-11-27 UTC | Leto | RULED (**THE BOARD ROTATION — the human owner's request for a FRESH `QUEUE.md`**: *"the old one seems to be filled"*. The old board was **983 lines / 598 KB** and the closed M0/M1/M2 history dominated it. The closed history is archived **VERBATIM** into **`Docs/QUEUE-ARCHIVE.md`**; `QUEUE.md` is rewritten on the AGENTS §2 skeleton and now carries the **LIVE work only**. The rotation happens BEFORE M4 is seeded, so M4 lands on a clean board.)
**Context:** The board is the repo's only shared brain (AGENTS §1) and it had
grown past the point where a new chat could read its own section plus the LOG
without dragging 600 KB of closed M0/M1/M2 history through the context window
every time. The human owner (thesagezm) asked for a fresh board on 2026-11-26.
**Leto owns the board's structure** (AGENTS §2: Leto maintains the milestone
headers and the queue's structure), so the rotation is Leto's call, not a
lane's. The risk a rotation creates — history that silently disappears — is
exactly what AGENTS §1 warns about, so the archive is the mitigation and it is
**verbatim, not summarised**.

**Ruling:**
1. **THE ARCHIVE IS VERBATIM, IN TWO PARTS.** `Docs/QUEUE-ARCHIVE.md` holds:
   **Part A** — the old board exactly as it stood on `main` @`c944d79` (the M2/M3
   milestone headers, the Paul/Jess/Leto sections, the BLOCKED section and the full
   LOG), byte for byte; **Part B** — the `jess` branch's board delta verbatim
   (`git diff c502255 origin/jess -- QUEUE.md`), because the merge into `main` did
   **not** apply Jess's `QUEUE.md` hunk (the board is Leto's; the precedent from
   merge #18 stands) and that appendix is therefore the only place her board edits
   survive.
2. **THE FRESH `QUEUE.md` CARRIES THE LIVE WORK ONLY**, on the AGENTS §2 skeleton:
   the milestone header, `## Paul` / `## Jess` / `## Leto`, `## BLOCKED /
   DECISIONS PENDING`, `## LOG` (newest at TOP). **Every row that still has open
   work is carried over with its current status, its evidence (the build URL, the
   run ID, the sha) and its handoff note.** The closed M0/M1/M2 rows are NOT
   re-listed — they are one search away in the archive.
3. **NO ROW, STATUS, NOTE OR LOG ENTRY IS LOST.** If a closed row is needed, it is
   found by its task ID in the archive. The archive is history; the fresh board is
   the work.
4. **AGENTS §2 IS AMENDED** to name the archive and to say that a rotation is a
   Leto action that must be recorded in DECISIONS.md.
5. **THE ROTATION DOES NOT TOUCH ANY LANE'S WORK.** No code, no contract, no CI
   and no `DECISIONS.md` ruling is changed by the rotation itself; it is a
   documentation-only commit. (The M3 code moves that accompany it — Jess's
   compile fix, Paul's fixture — are separate commits, each prefixed `leto:` and
   each stating that it was made under D-48 and in whose lane.)

**Affects:** `QUEUE.md`, `Docs/QUEUE-ARCHIVE.md` (new), `AGENTS.md` §2. No
contract version change (CONTRACTS.md is untouched). Task IDs: L-304, L-211.

---

## D-48 | 2026-11-25 UTC | Leto | RULED (**THE M3 LANE-DEVIATION ORDER — the human owner closed the Jess lane for M3 and ordered Leto to finish M3 itself**: "there will be no more jess sessions for m3… if something needs doing do it yourself — the last paul session is also currently running — we have to move to m4 soon." This is a BOUNDED, RECORDED exception to AGENTS §1/§12's lane ownership, for the M3 close ONLY. Precedent: D-38's M2 deviation, which is now closed.)
**Context:** Three chats, three lanes, no shared memory — the repo is the shared brain
(AGENTS §1). The M3 lane split is uneven: Jess finished her four M3 rows (J-301…J-304,
all at REVIEW, with a green run `45517343019@a2c93c7`) but **will not run another M3
session**, so the work she left at REVIEW — and the two small changes D-47 asks of her —
would otherwise sit unlanded while the milestone stalls. Paul has ONE session left and it
is **running right now** (his branch `paul` is live in the shared primary checkout).
**The human owner (thesagezm) has ruled on the scope question**, which is theirs to rule
(AGENTS §1: "Leto-vs-principle or scope/product questions → the human owner").

**Ruling:**
1. **LETO MAY COMPLETE THE REMAINING M3 WORK IN ANY LANE** — `App/**`, `Features/**`,
   `Tests/Logic/**`, `Engine/**`, `Models/**`, `Tests/Spikes/**`, `scripts/**` — for the
   M3 close. This is an **exception to AGENTS §1's and §12's lane ownership, bounded to
   M3, authorised by the human owner, and recorded here so the deviation is auditable
   rather than silent.** It ENDS with `m3`; the M4 board is seeded with normal ownership
   restored.
2. **THE SHARED-TREE RULE IS NOT RELAXED — IT IS HARDER WHILE PAUL IS LIVE.** Paul has a
   session running in the primary checkout on branch `paul`. **Leto MUST NOT write into
   that tree** (two writers in one tree is the exact risk AGENTS §1 warns about). Leto
   works in **dedicated worktrees** (`…-leto-wt`, `…-main-wt`, `…-jess-wt`,
   `…-uti-probe`) and merges **only from `origin/<branch>` snapshots**, never from a lane
   agent's live working tree. When Paul's session ends, his branch is merged like any
   other snapshot.
3. **WHAT DOES NOT CHANGE.** The license and honesty rails (AGENTS §9/§11), the contract
   freeze, the absence rule, the D-30 tier policy and the D-43 no-subagents rule are all
   unchanged. Leto still owns `CONTRACTS.md`, `DECISIONS.md`, `QUEUE.md`, `PLAN.md`,
   `project.yml`, `.github/**` and `vendor/**` and writes them as Leto. **Leto does not
   re-file another agent's rows under their name**: a task row keeps its lane's ID, and
   Leto's work on it is recorded as a Leto handoff note (the M2 precedent). **Every
   commit made under this order is prefixed `leto:` and says in its body that it was made
   under D-48 and in whose lane** — the history must show who actually typed it.
4. **THE M3 DEVICE DEMO (L-205 / J-210) MAY BE WAIVED, BUT ONLY EXPLICITLY.** The gate
   may close with a **recorded human waiver** of the device demo. **A fabricated device
   result is forbidden** (AGENTS §11). If the human does not run the demo, the milestone
   closes with the demo explicitly NOT RUN and the §8 device numbers (RTF / peak RSS /
   thermal) explicitly absent — M2's and M3's separation numbers remain **runner numbers,
   never device numbers**, and the app must not claim otherwise.
5. **NO SILENT SCOPE CHANGE.** If finishing M3 inside this order would require dropping a
   gate row (P-303/P-304/P-305/P-306, or the bench-v2 harness), that is a **visible**
   decision in `PLAN.md`/`QUEUE.md` and in the milestone header — not a quiet omission.

**Affects:** AGENTS §1/§12 (a recorded, M3-bounded exception) · `QUEUE.md` (the M3 rows
Leto finishes carry a Leto handoff note) · `PLAN.md` (the M3 gate checklist) · L-304 (the
M3 merge + tag + M4 opening) · L-205 / J-210 (the device demo, waivable only explicitly).

---

## D-47 | 2026-11-25 UTC | Leto | RULED (the M3 contract gaps — **the MusicXML UTI (X-216 item 3), the calibration home + the preset vocabulary (X-216 item 1), the `split` semantics + the op order (X-216 item 2), the score-nudge home (X-221 i), the score-part→C-1-part mapping home (X-221 ii), and the C-14 "improved agreement" reading (X-221 iii)**. CONTRACTS moves **v1.1 → v1.1.1, ADDITIVE ONLY** (NEW C-15, NEW C-16, one optional C-13.2 field, one optional C-11 key). X-216 and X-221 are CLOSED.)
**Context:** Jess filed X-216 (2026-11-24T19:40Z) and X-221 (2026-11-25T00:0xZ) — both
owner LETO, both with exact specs. She did not edit `CONTRACTS.md` (my lane) and did not
self-ratify. One fact blocked the URI/UTI half of X-216 and I could not verify it from
Apple's docs (Apple publishes no extension→type table), so I **probed it on a macOS
runner** — a throwaway branch (`leto-x-uti-probe`, NOT a work branch, NOT to be merged),
one job, run **45575220286** (macOS 26.7.2, build 25G332):

```
UTType(filenameExtension: "musicxml")           → identifier=dyn.ah62d4rv4ge8047pxrfv1u5pq  (a DYNAMIC placeholder)
UTType(filenameExtension: "mxl")                → identifier=dyn.ah62d4rv4ge8048dq          (a DYNAMIC placeholder)
UTType("com.recordare.musicxml")                → NIL  (NOT declared in the system database)
UTType("com.recordare.musicxml.compressed")      → NIL  (NOT declared in the system database)
UTType("public.xml")                             → DECLARED (ext=xml, mimes=application/xml,text/xml)
UTType("public.zip-archive")                     → DECLARED (ext=zip)
```

**⇒ `com.recordare.musicxml` IS NOT A SYSTEM-DECLARED UTI.** Corroborated by Apple's own
published list ("System-declared Uniform Type Identifiers", 201 `UTType` static
properties) which contains generic XML, ZIP and MIDI but **no MusicXML** — a dynamic
identifier is what the OS synthesises for an extension **no** declaration claims. The
concern that hung this ruling (that an app must not re-export a system UTI) therefore
**does not apply**: our app must DEFINE the type, or the picker cannot filter it. The
UTI database is CoreServices' and is shared by macOS and iOS; Apple's public list agrees,
so the conclusion holds for iOS. (Consequence if the OS ever adds it: an export of an
already-system type is harmless at runtime, and this ruling can be revisited then.)

**Ruling:**

1. **THE MUSICXML DOCUMENT TYPE (X-216 item 3) — Jess's proposal is ADOPTED WITH THREE
   CORRECTIONS, and `project.yml` is amended in the same commit.**
   (a) **EXPORT both identifiers** (`UTExportedTypeDeclarations` for
   `com.recordare.musicxml` and `com.recordare.musicxml.compressed`) — they are not
   system-declared, so nothing else will define them.
   (b) **DO NOT CLAIM THE `xml` EXTENSION.** Jess's draft listed
   `public.filename-extension: [musicxml, xml]` on the MusicXML type. **`.xml` belongs to
   `public.xml` and claiming it would hijack every XML file on the device.** The exported
   MusicXML type claims **`musicxml` only**; the compressed one claims **`mxl` only**. The
   app still OPENS plain `.xml` MusicXML scores — by listing **`public.xml` as an extra
   `LSItemContentTypes` entry** in the document type (importing a system type is always
   allowed; claiming its extension is not).
   (c) **`LSHandlerRank: Alternate`, `CFBundleTypeRole: Viewer`** — not `Owner`. We open
   and display scores; we do not claim to be the primary MusicXML app on the device, and
   `Owner` would fight other score apps for the type. This matches the existing MP3/FLAC
   entries in `project.yml`, which are already `Alternate`.
   The MIME tags stand as Jess proposed them (they are the MusicXML spec's):
   `application/vnd.recordare.musicxml+xml` (uncompressed) and `application/vnd.recordare.musicxml`
   (compressed). **`UISupportsDocumentBrowser` is NOT required** — J-304 imports through the
   document picker and copies the file into the bundle; the document-browser UI is a
   different product surface. The existing `UIFileSharingEnabled` +
   `LSSupportsOpeningDocumentsInPlace` already cover the Files-container fallback.
   **JESS: the in-app picker may now use the static UTI instead of the dynamic one.**

2. **THE CALIBRATION HOME (X-216 item 1) — `corrections/song.json` IS ADOPTED (Jess's
   proposal A), as NEW CONTRACT CLAUSE C-15.** It lives in the bundle directory, beside
   C-11's `corrections/<PART>.json`, with the same lifetime and the same binding absence
   rule: **absent ⇒ no renames and no range overrides ⇒ the consumer behaves EXACTLY as it
   does today.** It never writes to `notes/<PART>.json` (C-11 rule 1) and never writes to
   `song.json`'s frozen v1.0 fields (C-2.1). The file is **per-song**, which is why it
   cannot live in a per-part file (a rename would be duplicated five times).

3. **THE PRESET VOCABULARY (X-216 item 1, Jess's explicit ask) — THERE IS NO `TENOR_1`.
   The stored `preset` string is C-6.1's own RANGE LABEL (`"G3–E5"`, `"E2–G3"`, …), and
   it is DISPLAY-ONLY.** **The authoritative bounds always come from C-6.1's row for that
   PART, looked up by the C-1 rawValue key** — never from the stored string. C-6.1 is the
   single source of truth and exists to prevent a second vocabulary; inventing stable
   identifiers like `TENOR_1` would fork it. **⇒ Jess's implementation is CORRECT as
   written** (she stores the label and derives the bounds from the table BY PART) and
   **needs no change**. A file whose `preset` string is unknown, stale or a different
   spelling (e.g. `"TENOR_1"`) is **NOT a contract violation and NOT an error** — it is
   informational, the bounds still come from the table, and the consumer MUST NOT reject
   the file over it.

4. **THE ±2 NUDGE STAYS DEVICE-LOCAL (X-216 item 1) — C-6.1 IS NOT CHANGED, AND
   `nudgeSemitones` IS NOT PART OF THE PER-SONG FILE.** C-6.1 says, verbatim: *"Calibration
   (user-local, never in the bundle): per-part integer semitone nudge −2…+2 (default 0) …
   Stored per device (Jess lane, UX §3.6); presets themselves are fixed contract data —
   per-song custom ranges arrive with the M3 calibration task (J-302) and extend this table
   additively."* **The two things are different things:** the nudge is the SINGER'S/MIC'S
   calibration and belongs to the device; the per-song range is a property of the SONG.
   If the nudge rode in the bundle, opening the same song on another device would apply a
   device-specific offset — precisely what C-6.1 forbids. **⇒ C-15's range override has
   exactly two shapes, and neither carries the nudge:**
   `{ "preset": "<C-6.1 label>" }` **or** `{ "custom": { "minMidi": n, "maxMidi": n } }`
   (both ints, `minMidi <= maxMidi`, both clamped into V9's 24…96; the two shapes are
   mutually exclusive within one part's entry). **A `nudgeSemitones` key inside
   `corrections/song.json` is NOT part of v1.1.1: a WRITER MUST NOT write it, and a
   READER that meets it MUST ignore it** (it is not a validation error and must not
   quarantine the file). **JESS: the nudge control stays; its value goes to the
   device-local store (UX §3.6), and the per-song file carries the range only.** The
   device-local nudge is applied **on top of** whatever the bundle says, exactly as C-6.1
   describes ("applied to the preset before use").

5. **THE `split` SEMANTICS (X-216 item 2) — CONFIRMED, EXACTLY AS JESS READS THEM, AND
   C-11 GAINS ONE OPTIONAL KEY.** (a) `toParts` names **exactly two** C-1 parts and is
   **ordered: the FIRST half goes to `toParts[0]`, the second to `toParts[1]`**. (b)
   `splitAt_s` MUST be **strictly inside** the note (`start_s < splitAt_s < end_s`); a
   split outside the note is a **CONTRACT VIOLATION and is REPORTED — never silently
   clamped**. (c) **C-11's `split` MAY carry an OPTIONAL `confidence` (float, [0,1]) that
   overrides BOTH halves' confidence** — this makes C-11's existing words ("unless the
   operation overrides it") concrete. ABSENT ⇒ both halves keep the original note's
   confidence. Per-half confidences are NOT added (one key, one meaning; a future
   additive change may add them).

6. **THE OP ORDER — DELETE-THEN-REASSIGN IS RULED: DELETE WINS.** C-11 says the
   operations are applied **in order** and that an op targets **the engine's original
   note** and acts on **whatever that note has become**. A `delete` removes the note, so a
   LATER op naming that note has no target: it is **SKIPPED and REPORTED**, never applied
   and never silently dropped. **⇒ Jess's implementation and her test
   (`testTheReverseOrderDeletesFirstAndTheReassignIsReported`) are CORRECT and are
   CONFIRMED as the contract's semantics.** The reverse order (reassign then delete) is
   the well-defined one: the reassign moves the note, then the delete removes it.

7. **THE SCORE-NUDGE HOME (X-221 i) — OPTION (A) IS ADOPTED: `corrections/score.json`,
   as NEW CONTRACT CLAUSE C-16.** Jess's own reasoning is the ruling's rationale: the
   score and the engine's notes are **two artifacts in two coordinate spaces**, so mixing
   a score-index op into C-11's engine-index ops would make the two index spaces
   ambiguous. **A new C-11 op (her rejected option B) is therefore ruled OUT.** The file
   is OPTIONAL, lives in the bundle directory beside the other correction files, and
   carries `{ "contractVersion": "v1.1", "scoreEdits": [ { "scoreIndex": 12,
   "offset_s": -0.025 } ] }` — `scoreIndex` indexes C-13.1's `scoreNotes` array,
   `offset_s` is an additive offset in seconds (may be negative). **It shifts the SCORE's
   times, never the engine's notes**; the score-informed track stays derived and is never
   written to disk (C-13 rule 3).

8. **THE SCORE-PART → C-1-PART MAPPING HOME (X-221 ii) — ONE OPTIONAL FIELD IN THE
   C-13.2 ALIGNMENT OBJECT: `partMapping`.** Jess's proposal is adopted: the alignment
   object gains `partMapping` (an object mapping **score `part_id` → C-1 `Part`
   rawValue**, e.g. `{"P1":"T1","P2":"T2","P5":"BASS"}`). **The VALUES are C-1 rawValues,
   which are stable forever (§C-1).** Rules: **ABSENT ⇒ no score note is placed into any
   part** — the honest "unmapped" state, never a guess; an unmapped part's notes are
   placed **in time** but enter **no** part's track; a consumer **MUST NOT invent a
   mapping** (guessing a part is exactly what C-13/D-41 forbid); the mapping is carried
   **in the contract JSON** so it survives persistence, and it stays OPTIONAL so nothing
   about the current behaviour changes when it is absent.

9. **THE C-14 "IT IMPROVED NOTE AGREEMENT" READING (X-221 iii) — STRICTLY BETTER
   (`after > before`) IS RULED, AND C-14's TEXT IS NOT CHANGED.** The contract's own word
   is "improved", and the strict reading is also the **protective** one: the agreement
   metric is the score's agreement with the DETECTED notes, and "not worse" (`after >=
   before`) would let a score with **zero** agreement (`before = after = 0`) be adopted
   whenever the alignment reports confidence ≥ 0.70 — grading against a score that does
   not match the recording. **The strict reading can never do that.** The consequence is
   stated plainly rather than hidden: **a score that ALREADY matches the recording exactly
   is NOT adopted as the grading reference** (the alignment improved nothing ⇒ the
   heuristic track stays) — and in that case the UI **MUST say so** ("the alignment did
   not improve the match, so the heuristic track is the reference"), which is the
   conservative, honest behaviour AGENTS §11 asks for. **⇒ Jess's implementation and her
   tests are CORRECT as written (`after > before`, `ScoreReview.agreementImproved`) and
   need NO change.** If the product later wants the "not worse" reading, that is a NEW
   ruling with a new number, not a silent edit.

10. **THE VERSION: CONTRACTS v1.1.1 (ADDITIVE ONLY).** v1.1 was ratified on 2026-11-24 and
    is NOT re-opened: **every v1.1 clause, every v1.0.3 field and every V-rule (V1–V18)
    stays exactly as it is.** v1.1.1 adds C-15, C-16, C-13.2's optional `partMapping` and
    C-11's optional split `confidence`. **The on-disk `contractVersion` string stays
    `"v1.1"`** in every file — the string identifies the v1.1 schema FAMILY, and an
    additive clause inside that family does not change it (this keeps every existing
    decoder, including Jess's own "newer schema ⇒ refuse" check, working unchanged). The
    v1.1.1 document version lives in this repository's CONTRACTS.md status header and
    change log, not on disk. **Nothing is a breaking change; no migration task is owed;
    the ABSENCE RULE (D-44 §2) still governs every new field.**

**Affects:** `CONTRACTS.md` (C-11 clarification, C-13.2 `partMapping`, NEW C-15, NEW C-16,
status header + change log → v1.1.1) · `project.yml` (the MusicXML document type + the
two exported UTIs) · `QUEUE.md` (X-216, X-221, X-218/X-223) · Jess: J-302 (`SongCalibrationOverlay`
— drop the persisted nudge, keep the range), J-304 (the picker UTI, the persisted nudge,
the `partMapping` decode) · Paul: **NOTHING** (no engine-side change; P-305's C-10
metadata is untouched by this ruling).

---

## D-46 | 2026-11-25 UTC | Leto | RULED (executes D-42 §4 — **THE BASIC-PITCH ICASSP-2022 WEIGHTS ARE TIER C (STUDY-ONLY)**: MAESTRO and MedleyDB-pitch are CC BY-NC-SA 4.0 and were TRAINING data ⇒ the shipped `nmp.onnx` may not be commercially distributed. **This SUPERSEDES D-42's "Tier B" classification by reference — D-42 is NOT edited (append-only).**)
**Context:** D-42 §4 set a real gate on the basic-pitch weights and named this
verification as its precondition: *"If any of them prohibits commercial use of derived
weights, the weights become Tier C and basicpitch.cpp becomes STUDY-ONLY."* This entry
executes that test. **Every license string below was read by me, from a PRIMARY source,
in this session (D-43: a ruling must carry the lane owner's own reading of the evidence —
nothing here is delegated, recalled, or taken from a secondary summary).**
**The pinned license strings, VERBATIM, with their sources:**

| dataset | in TRAINING? | license (verbatim) | source I read |
|---|---|---|---|
| **MAESTRO** | **YES** (train 1154 / test 128) | *"The dataset is made available by Google LLC under a Creative Commons Attribution Non-Commercial Share-Alike 4.0 (CC BY-NC-SA 4.0) license."* | the official Magenta dataset page (`magenta.tensorflow.org/datasets/maestro`) |
| **MedleyDB-pitch** | **YES** (train 103) | *"MedleyDB is offered free of charge for non-commercial research use only under the terms of the Creative Commons Attribution Noncommercial License"* (⇒ by-nc-sa/4.0) | Zenodo record **2620624**'s page access-conditions box. **THE API RECORD HAS NO `license` FIELD** — I checked `zenodo.org/api/records/2620624` and it carries `access_right: "restricted"` only; the terms live in the page's access-conditions box, and that is where I read them. |
| **iKala** | **YES** (train 252) | **A CUSTOM EULA — NOT NC-as-CC, and STRICTLY NON-COMMERCIAL.** *"The WORK can be used in academic purpose only."* · *"The WORK cannot be spread or displayed in public."* · *"The LICENSEE cannot resell, trade, or exploit the WORK for profit."* · *"The LICENSEE cannot make money through the WORK."* · *"This AGREEMENT shall be in effect for a period of one year from the date of signing."* | **THE EULA PDF ITSELF**, read in full (2 pages). Fetched via `https://web.archive.org/web/2022id_/http://mac.citi.sinica.edu.tw/ikala/EULA.pdf` (233,527 B, PDF 1.4) and extracted with `pdftotext -layout` in an isolated directory. The document is *"IKALA DATASET END USER LICENSE AGREEMENT"*, *"a non-exclusive license agreement … between … the copyright owner iKala Interactive Media Inc. … and … in regards to the 252 musical excerpts (hereafter referred to as the 'WORK')"*. |
| **Slakh2100** | **YES** (train 1590 / test 120) | `license.id = "cc-by-4.0"`, `access_right: "open"` — **PERMISSIVE** | Zenodo API record **4599666** (`slakh2100_flac_redux.tar.gz`) |
| **GuitarSet** | **YES** (train 648 / test 72) | `license.id = "cc-by-4.0"`, `access_right: "open"` — **PERMISSIVE** | Zenodo API record **3371780** |

**The iKala count is a CLOSED LOOP, not an inference.** The EULA's own subject matter is
*"the 252 musical excerpts"* — and the ICASSP-2022 paper's Table 1 lists **iKala train =
252**. The EULA on file is therefore *the license for the very corpus that was trained on*,
not a same-named neighbour of it. (This also resolves D-42's open item differently from the
dossier's guess: iKala is not merely "a custom EULA that was not published" — the EULA IS
published, I read it, and its terms are **more restrictive** than CC BY-NC-SA, because they
bar academic-only, public display, profit, and redistribution outright.)

**Corroboration from the loader artifacts (the exact bytes used):** upstream's training
scripts `basic_pitch/data/datasets/{maestro,ikala,slakh,medleydb_pitch,guitarset}.py` all
`import mirdata` and call `mirdata.initialize(<name>)` (I read all five files). Their
`LICENSE_INFO` constants agree with the registries: MAESTRO and medleydb_pitch ⇒ *"Creative
Commons Attribution Non-Commercial Share-Alike 4.0 (CC BY-NC-SA 4.0)."*; slakh ⇒ *"Creative
Commons Attribution 4.0 International"*; ikala ⇒ *"When it was distributed, Ikala used to have
a custom license. Visit http://mac.citi.sinica.edu.tw/ikala/ for more details."* — the URL in
that string is exactly the EULA I read.

**The training/evaluation split (arXiv:2203.09893, §4 Table 1, read via ar5iv):** MAESTRO
(train 1154, test 128), Slakh (train 1590, test 120), GuitarSet (train 648, test 72),
**iKala (train 252, test "–")**, **MedleyDB (train 103, test "–")**, Molina (train "–", test
38), Phenicx (train "–", test 42). ⇒ **THREE of the five TRAINING datasets are NC or
custom-restricted (MAESTRO, MedleyDB-pitch, iKala); TWO of them are explicitly NC
(MAESTRO, MedleyDB-pitch) and the third (iKala) is stricter still.**

**Ruling:**
1. **THE BASIC-PITCH ICASSP-2022 WEIGHTS ARE TIER C (D-30).** D-30's Tier C test is met on
   its own terms: *"no explicit license, explicitly NC-licensed weights, or weights WE train
   on NC data."* The shipped `nmp.onnx` is the **product of training on NC-licensed data**
   (MAESTRO CC BY-NC-SA 4.0 + MedleyDB-pitch CC BY-NC-SA 4.0) — so the derived weights
   inherit the NC restriction. **D-42's "Tier B" classification is SUPERSEDED BY THIS ENTRY**
   (D-42 is not edited; append-only). Note the direction of the change: **Tier B → Tier C is
   a TIGHTENING**, and D-42 §4 predicted exactly this outcome.
2. **`basicpitch.cpp` IS STUDY-ONLY FOR COMMERCIAL DISTRIBUTION.** The **CODE** is
   unaffected and stays ship-safe (MIT, sevagh; Apache-2.0, Spotify — D-42 §1); the
   **WEIGHTS** may not be shipped in a commercially-distributed build. The App Store path
   (L-602) must therefore either **exclude the basic-pitch note-transcription weights
   entirely**, or ship a **differently-trained** model.
3. **WHAT THIS DOES *NOT* BLOCK (stated plainly so the milestone is not stalled):** the M3
   code path, `m3`, the merge cycle, and **sideloading / SideStore / LiveContainer are all
   UNAFFECTED** — the same posture D-42/D-45 already established for the other weight sets.
   The human's D-30 sign-off requirement for Tier B no longer covers basic-pitch at all:
   **no sign-off can promote a Tier C weight set**, because the constraint is the DATA's
   license, not our risk appetite. **The Tier B sign-off still covers htdemucs + dettato
   transcriber/evidence (D-45).**
4. **THE IN-APP LICENSES SCREEN (J-204's catalog row) MUST NEVER SAY "clean"** — and must
   now state the **NC-trained** provenance of the basic-pitch weights explicitly, with the
   MAESTRO / MedleyDB-pitch / iKala sources named. For a **commercial** build the honest
   entry is: the basic-pitch note-transcription weights are **not included** (and the
   feature is off / the alternative path is used). For a **study/non-commercial** build the
   entry states the NC provenance plainly.
5. **`Models/manifest.json`'s `basic-pitch` entry MUST BE CORRECTED FROM `tier: B` TO
   `tier: C`** — the entry currently on `origin/paul` carries `tier: B` and the role text
   *"TIER B per D-30/D-42 … license strings are UNVERIFIED"*. That wording is now **factually
   wrong**: the strings are verified and two of them are NC. **`Models/**` is Paul's lane
   (AGENTS §12) ⇒ this is a FIX ROW FOR PAUL, not an edit by me.** Same for the
   `Models/manifest.json` `license` field, which must stop saying "UNVERIFIED".
6. **WHAT WE MAY DO (the METHOD is not the problem):** the basic-pitch **technique** and
   its **code** are fine to study and to reimplement. Our own commercially-safe path is
   unchanged and is already ruled: **X-301 synthetic SATB** (hymn MIDI + permissive
   voicebanks + church IRs) + CC-BY corpora (VocalSet, SingStyle111) + PD hymn scores
   (AGENTS §9). **The only difference from before is that we may no longer ship Spotify's
   `nmp.onnx` in a commercially-distributed build.**
7. **WHAT WOULD RE-OPEN THIS:** a differently-trained transcription model whose training
   data is verifiably commercial-safe (our own X-301 path, or a model trained on
   permissive-only corpora) ⇒ then re-rule under the D-30 lens. **There is no promotion
   path for the ICASSP-2022 `nmp.onnx` itself** — its training data is a historical fact.
8. **THE VERIFICATION IS CLOSED, NOT PENDING.** X-217's `ac:` is met: every one of the four
   datasets named in D-42 §4 (MAESTRO, MedleyDB-pitch, iKala, Slakh) now has its license
   text pinned from a primary source, each is classified against D-30, and the consequence
   for the shipped weights is stated. **iKala's EULA is NOT an unreadable artifact** — it is
   read, in full, and its terms are recorded above.
**Affects:** AGENTS §9 (amended in the same commit), Docs/RESEARCH.md (amended in the same
commit), D-30, D-42 (**superseded by reference**), D-45 (unchanged), X-217 (CLOSED),
`Models/manifest.json` (Paul's lane — FIX ROW), J-204 (the in-app licenses screen row),
L-602 (the App Store memo — now needs an exclusion or a replacement model), P-301/P-302
(the code path is unaffected; the shipped-weight story is not), X-301 (the clean training
path), the M3 gate (unaffected).

## D-45 | 2026-11-24 UTC | Leto | RULED (executes the X-310(a) residual — **the dettato transcriber + evidence weights are TIER B, explicitly NOT "commercially clean"**: the ~20 source soundfonts' file licenses are NOT VERIFIABLE, because upstream publishes neither the file list nor the rendered audio)
**Context:** X-310(a)'s residual asked one question: the file licenses of the ~20
soundfonts that dettato's training audio is rendered from ("soundfont babies"). AGENTS §9
and Docs/RESEARCH.md asserted the transcriber/evidence weights had "clean training
data" / were "COMMERCIALLY CLEAN". **This entry corrects that assertion** — it was
never verified, and one primary source (the published technique's own README) shows the
sample lineage runs through a *sampling* license, not a plain permissive software
license. I verified this myself from primary sources; I did not re-read the dossier.
**Verified today, from primary sources:**
1. **dettato's repo README, the transcriber model card and the evidence model card all
   say the same thing:** the code AND the weights are Apache-2.0 ("The code and the
   weights are under Apache-2.0, so commercial use is fine"); the training audio was
   "made in-house" and **"I will not be releasing it"**; and **"The rest of the
   instruments morph together around 20 soundfonts"** — **the ~20 soundfonts are NEVER
   NAMED** in any of the three sources. The upstream **NOTICE** attributes only
   "software and model weights developed by KobiMusic" — **no third-party sample
   attribution at all.**
   ⇒ **THE RESIDUAL IS NOT "PENDING" — IT IS NOT VERIFIABLE FROM PUBLISHED SOURCES.**
   No further upstream searching can produce a list, because none is published. We can
   only verify what IS published, and what is published is a CLAIM, not a list.
2. **The published technique's reference implementation (`kobimusic/babymaker`) names
   its sample lineage:** the demo's six instruments are **Sonatina Symphonic Orchestra**
   samples by Mattias Westlund, **"CC Sampling Plus 1.0"** (its README's own
   attribution line); the repo's sf2 test fonts are **FluidR3_GM** and **TimGM6mb**, and
   its headline demo morphs the **FluidR3** and **A320U** pianos. *(I did NOT verify
   FluidR3 / TimGM6mb / A320U's own license terms in this session, so I assert NOTHING
   about them — the point is that the ecosystem the technique draws from is exactly where
   the residual risk lives, and our own pipeline must therefore verify each font it
   uses, one by one.)*
3. The "CC solo instruments from the URMP dataset" and "CC vocals" portions are
   upstream-described as CC; the grouper/drums models' NC datasets stay NC and are never
   shipped (already ruled).
**Ruling:**
1. **The dettato transcriber + evidence weights are TIER B (D-30) — SHIP WITH RECORDED
   RISK, explicitly NOT Tier A, and NEVER described by US as "clean" or "commercially
   clean".** We may repeat upstream's own claim (Apache-2.0 code+weights; upstream says
   commercial use is fine), but **our verification stops at the published record**, and
   the published record does not let us clear the ~20 soundfonts.
2. **AGENTS §9 IS AMENDED** (same commit): the ship-safe list said "dettato transcriber +
   evidence weights (Apache-2.0, **clean training data** …)". That phrase was **not
   verified** and is now corrected to the Tier B statement. **The NOTICE-attribution
   obligation is UNCHANGED and still binding**: any dettato-derived port or weights MUST
   carry the upstream NOTICE attribution in our NOTICE file + the in-app licenses screen.
3. **THE HUMAN'S D-30 TIER B SIGN-OFF NOW COVERS THREE WEIGHT SETS: htdemucs,
   basic-pitch, AND dettato transcriber/evidence.** Required before commercial/App Store
   distribution; sideloading needs nothing; it blocks neither `m2`, `m3`, nor the merge
   cycle. It surfaces again at L-602.
4. **WHAT WE MAY DO WITH THE TECHNIQUE (the METHOD is not the problem):** the
   soundfont-babies TECHNIQUE is a published method with Apache-2.0 code; we may
   implement and use it, and we may use the dettato code/weights for INTERNAL
   benchmarking and evaluation (P-306, X-301). **The DATA is the problem:** our own
   synthetic pipeline (X-301) must use **only soundfonts whose file license we verify
   one by one** — the SSO route (CC Sampling Plus 1.0) is usable for RENDERING local
   training audio, and **we never redistribute the fonts or the rendered samples in the
   app**; every additional font must clear the same bar before it enters our pipeline.
5. **X-310 IS CLOSED** — all six items are now ruled: (a) RULED HERE as Tier B (the
   residual is resolved as *not verifiable*, which is a VERDICT, not a pending item);
   (b) NC grouper; (c) BS-Roformer-SW = Tier C; (d) MVSep-53 = Tier C; (e) drums NC;
   plus the htdemucs/basic-pitch tiers already in D-30/D-42. **X-311 (Paul) IS
   UNBLOCKED** — its precondition ("no integration before X-310 soundfont verdicts") is
   now met: the verdict is "use the method; verify every font yourself".
6. **WHAT WOULD RE-OPEN THIS:** upstream publishing the soundfont list (or the training
   material) with licenses ⇒ then re-rule under the D-30 lens. Until then there is no
   promotion path and no claim of cleanliness.
**Affects:** AGENTS §9 (amended in the same commit), Docs/RESEARCH.md (amended in the
same commit), D-21, D-30, X-310 (closed), X-311 (unblocked), X-301, P-307, P-309, P-605,
L-602 (the Tier B sign-off ask), the in-app licenses screen, NOTICE.

## D-44 | 2026-11-24 UTC | Leto | RULED (L-301 — **CONTRACTS v1.1 RATIFIED**: the M3 additive delta — NoteTrack metadata, correction overlay, optional salience, score-note list + alignment metadata, grading input order. v1.0.3 semantics UNCHANGED)
**Context:** PLAN M3 names v1.1 as the M3 contract target and L-301 as the freeze.
D-41 (thresholds + grading order), D-40 (the score-note list + the score's
OPTIONAL status) and D-42/D-39 (engine + weights) gave the CONTENT; this entry
records the FREEZE. **Two things were checked before writing:** (a) **Paul's
P-301 has already landed a schema** (`origin/paul` @ `87bf602`: `TranscribedNote`
+ `NoteTrackBuilder`) — so the contract had to RATIFY his shape, not fight it;
and (b) **Jess's J-301 mock** (`MockNoteTracks` / `PianoRollModel`) already
encodes the D-41 bands, the 4.0 s phrases, the presence rule and the unison
rule — so the contract had to name the same things she already builds against.
**Ruling:**
1. **v1.1 IS RATIFIED** — NEW **C-10** (NoteTrack v1.1 metadata), **C-11**
   (correction overlay), **C-12** (optional salience), **C-13** (score-note list
   + alignment metadata), **C-14** (grading input order), and NEW **V-rules
   V16/V17/V18**. The **v1.0.3 manifest semantics are UNCHANGED**: every
   v1.0.3 field and validator (V1–V15) stays valid, and the manifest schema is
   untouched.
2. **THE ABSENCE RULE IS BINDING AND IS THE POINT.** *Every new field is
   OPTIONAL, and a consumer MUST behave exactly as it did before v1.1 when the
   field is absent.* Absent metadata is never a validation error, never a reason
   to reject a bundle, never a reason to fail an import. **A consumer written
   before v1.1 MUST work unchanged on a file that carries v1.1 fields.**
3. **C-2.3's `confidence` IS NOT REDEFINED.** v1.1 **ADDS** `assignmentBand`
   (D-41's three exact strings) BESIDE it. The note's `confidence` keeps its
   v0.0 meaning; the band is a derived/adjacent label. **This is deliberate** —
   redefining a frozen field's meaning would be a BREAKING change (AGENTS §7),
   and Paul already maps the engine amplitude onto `confidence` (P-301's
   `NoteTrackBuilder.confidence(for:)`).
4. **Paul's P-301 shape is the ratified base.** His `NoteTrackBuilder` produces
   a C-2.3-shaped `NoteTrack` with `confidence` per note; C-10 adds the
   metadata he owns as P-305 (per-note `unison`, per-phrase `partPresence`, the
   band, the per-track `engineVersion`). **His builder stays valid as-is** — the
   v1.1 fields are additive on top of what he already emits.
5. **THE CORRECTION OVERLAY IS A SEPARATE FILE AND THE HEURISTIC TRACK IS NEVER
   MUTATED IN PLACE** (C-11, D-41 §4). `notes/<PART>.json` stays exactly what
   the engine wrote — it is the reproducible truth about what the engine heard.
   The user's corrections live in `corrections/<PART>.json` as ordered
   `reassign`/`delete`/`split` operations against the engine's immutable note
   indices, and they WIN at grading time.
6. **SALIENCE IS OPTIONAL AND IS NEVER A SILENT FILTER** (C-12). Absent ⇒ the
   consumer behaves exactly as today. Present ⇒ it may inform display and
   analysis, but it MUST NOT change which notes are graded (D-41's bands govern
   that) and MUST NOT hide a note on its own.
7. **THE SCORE IS OPTIONAL END-TO-END** (C-13, D-40 §3). Every score artifact
   is optional; missing/malformed ⇒ heuristic-only, the import still succeeds,
   and the UI states why. **The parser NEVER aligns by itself** (D-40 §5) — only
   alignment produces the C-13.2 metadata.
8. **THE GRADING INPUT ORDER IS FIXED** (C-14, D-41 §4): correction overlay →
   else score-informed (alignment confidence ≥ **0.70** AND it improved note
   agreement) → else the heuristic track. In the last case the UI MUST say the
   assignment is heuristic and report the CONFIRMED/PROVISIONAL/UNASSIGNED
   split. UNASSIGNED notes are excluded from grading by default (force-assign
   in J-302, then they grade); unison grades per-part; absent parts are
   DIMMED, never hidden.
9. **ACKS.** Paul + Jess are asked to ack C-10…C-14 in their next LOG line.
   **If a lane does not answer, this is RATIFIED by the arbiter** (the L-006
   precedent) and the ack is recorded as OUTSTANDING — **the milestone does not
   stall for it.**
**Affects:** CONTRACTS.md v1.1 (C-10…C-14, V16–V18), P-301, P-303, P-304, P-305,
P-306, J-301, J-302, J-304, J-401 (M4 grading), BENCHMARKS v2 (P-306's
reliability table), L-301, L-304.

## D-43 | 2026-11-24 UTC | Leto | RULED (the HUMAN's order: **NO SUBAGENTS** — every agent works its own lane in its own chat, directly; the rule is now written into AGENTS.md §1 + §11 so all three lanes see it)
**Context:** mid-session, on the Leto branch, the human owner (thesagezm) said
verbatim: *"no subagents.... put this so everyone know in agents md"*. Leto had
launched one background explorer agent to read `CONTRACTS.md` for the v1.1
delta; **that agent was stopped immediately and its output discarded — nothing
it produced was read, used, or committed.** Leto's own reading of the file
follows instead. The order is not merely a preference for this session: it is
a statement about how this repo is built, so it is **written into `AGENTS.md`**
(§1 "Rules of identity" — the rule and its rationale; §10 — the bootstrap
reminder; §11 "Hard rails" — so it is an instant-veto item, not a style note).
**Ruling:**
1. **NO SUBAGENTS, NO DELEGATED HELPER CHATS — for Paul, Jess and Leto alike,
   for every kind of task** (research, reading a file, contracts, CI, vendor
   intake, benchmarks, planning). Every agent does its own work in its own chat
   with its own tools.
2. **Why it is a hard rule here and not a style preference:** (a) this repo is
   three agents in three chats and the repo is the only shared brain (§1) — a
   subagent has no session context, no lane history and no lane ownership, so
   its output must be re-read, re-verified and re-written by the lane owner
   anyway; (b) **the working directory is ONE shared tree** — two writers at
   once is a real hazard (a `git add -A` from either side can sweep up the
   other's work), and the M3 session has already hit this: Leto's uncommitted
   `vendor/**` intake was found sitting on the `jess` branch checkout while
   Jess's J-301 work was live in the same tree; (c) **a ruling must carry the
   lane owner's own reading of the evidence** — D-39…D-42 were written by Leto
   reading the sources, and that is exactly the property a subagent would
   remove.
3. **The remedy for a too-big task is QUEUEING, not delegation:** split it into
   rows, claim one, keep moving (§2). If a chat genuinely cannot finish a row,
   it stops with an honest handoff note on the row — it does not fork the work.
4. **Exception:** a **human** explicitly asking an agent to run a subagent.
   That exception is recorded here first, by Leto, before it is used.
**Affects:** `AGENTS.md` §1 + §10 + §11, all three lanes' working practice,
D-39…D-42 (unchanged by this ruling; their authorship is exactly what this
rule preserves).

## D-42 | 2026-11-24 UTC | Leto | RULED (executes D-30 for the basic-pitch weights — **TIER B**, explicitly NOT Tier A)
**Context:** P-301 needs a note-event model. Where its weights come from — and what
their upstream training data is — decides the tier, and therefore what the app may say
about itself and what the human must sign off on. **Verified today (2026-11-24), not
recalled:**
- `spotify/basic-pitch` = **Apache-2.0** (LICENSE at the repo root; README §"Copyright
  and License": *"basic-pitch is Copyright 2022 Spotify AB … licensed under the Apache
  License, Version 2.0"*). The model ships **inside** that repo at
  `basic_pitch/saved_models/icassp_2022/nmp.onnx`.
- `sevagh/basicpitch.cpp` = **MIT** (LICENSE at the repo root, *"MIT License / Copyright
  (c) 2024 Sevag H"*), HEAD `e0cf072d59fc87846e5be6ee7841bf726552ce9b`, default branch
  `main`, last upstream push 2024-10-31. Its in-tree `ort-model/model.onnx` is
  **BYTE-IDENTICAL** to Spotify's `nmp.onnx` — both 230,444 B, both
  sha256 `2c3c1d144bfa61ad236e92e169c13535c880469a12a047d4e73451f2c059a0ec` (hashes
  computed today). So the wrapper repo does not change the provenance: it is Spotify's
  ICASSP-2022 model either way.
- **Training data (primary source: the ICASSP 2022 paper, arXiv:2203.09893, §4 Table 1,
  read via ar5iv):** the model is trained on a mixture including **MAESTRO (1154 train
  tracks), Slakh (1590), GuitarSet (648), iKala (252), MedleyDB (103)** (Molina and
  Phenicx appear in evaluation). The upstream repo's own `basic_pitch/data/datasets/`
  ships exactly these download scripts: `guitarset.py`, `ikala.py`, `maestro.py`,
  `medleydb_pitch.py`, `slakh.py`.
- **Verified license:** GuitarSet = `cc-by-4.0` (Zenodo API, record 3371780).
- **NOT VERIFIED TODAY — recorded as UNVERIFIED, not asserted:** the exact license
  strings for **MAESTRO**, **MedleyDB** (pitch-tracking subset, Zenodo 2620624 — the
  record the paper itself cites), **iKala** (Zenodo 3532214) and **Slakh**. The Zenodo
  API returns no license field for 2620624 / 3532214, `maestro.moz.de` does not resolve,
  and `medleydb.weebly.com/download.html` returns 404. MAESTRO and MedleyDB are widely
  documented as **CC BY-NC-SA (NonCommercial)**, but I did not verify the registry text
  today, so this entry records them as *unverified — not clean*, which is the safe side.
**Ruling:**
1. **The basic-pitch ICASSP-2022 weights are TIER B (D-30).** The weights carry an
   explicit permissive license (Apache-2.0 from Spotify; MIT in the mirror repo), **but
   their upstream training data includes datasets with NC terms or with terms I could
   not verify today** ⇒ D-30's Tier B definition applies exactly: *ship with the
   provenance and the risk recorded; **never** describe them as "clean"; HUMAN SIGN-OFF
   before any commercial / App Store distribution.* They are **NOT Tier A** (the training
   data is not clean) and **NOT Tier C** (the weights themselves are permissively
   licensed and we are not training on NC data).
2. **This does NOT block the M3 code path.** Sideloading / SideStore / LiveContainer
   needs nothing. The posture is identical to the htdemucs weights (also Tier B): **the
   human's Tier B sign-off now covers TWO weight sets — htdemucs AND basic-pitch — and
   both must be named in it.**
3. **The app ships ONE model file for the note engine:** `nmp.onnx`, 230,444 B,
   sha256 `2c3c1d144bfa61ad236e92e169c13535c880469a12a047d4e73451f2c059a0ec`, downloaded
   once from the project HF model repo with SHA256 verification (AGENTS §6: **weights
   never enter git**). Its `Models/manifest.json` entry carries `license: Apache-2.0`,
   `tier: B`, and `provenance: spotify/basic-pitch @ fa5997af0a8210982619003269994a1be25eddf3
   (ICASSP 2022 nmp.onnx)`.
4. **A verification task is REQUIRED before the App Store memo (L-602):** pin the exact
   license text of MAESTRO, MedleyDB-pitch, iKala and Slakh from their registries and
   record it here. **If any of them prohibits commercial use of derived weights, the
   weights become Tier C and basicpitch.cpp becomes STUDY-ONLY.** That is a real gate on
   commercial distribution, not paperwork.
5. **NC weights we train ourselves remain Tier C (D-30).** Nothing here licenses
   training on MAESTRO / MedleyDB / iKala: the X-301 synthetic-SATB path stays the only
   training path we may use.
6. **The in-app licenses screen must state Tier B with the provenance, never "clean"**
   (Jess's lane — J-204's `LicensesCatalog` gains the basic-pitch row).
**Affects:** P-301, P-302, P-307, `Models/manifest.json`, DECISIONS D-30, L-602, J-204
(licenses screen), the CI model-download verification.

## D-41 | 2026-11-24 UTC | Leto | RULED (executes D-12 — the assignment confidence thresholds, WITH THE NUMBERS, so P-303/P-304/J-302/J-304 build against ONE target)
**Context:** D-12 (M0) ruled the *principle* — thresholds tuned on synthetic fixtures,
score alignment optional — but published **no numbers**, so M3's long pole (P-303) and
the UI lanes (J-302/J-304) were building against nothing. This entry publishes the
initial contract values. **These are INITIAL values to be tuned on the synthetic
fixtures** (P-303's AC: ≥70 % of frames on clean synthetic 5-voice); the tuned numbers
land in BENCHMARKS v2 with their fixture results (P-306). **If the tuned numbers move,
that is a NEW appended decision (D-43+) recorded in CONTRACTS v1.1 — these thresholds
are contract-visible, not a silent tune.**
**Ruling — the numbers:**
1. **Per-note assignment confidence `c`** = the normalized posterior of the assigned part
   over the candidate part set produced by P-303's Viterbi/HMM. Three bands:
   - `c ≥ 0.80` → **CONFIRMED** (rendered solid; auto-accepted; graded).
   - `0.50 ≤ c < 0.80` → **PROVISIONAL** (rendered shaded; editable; graded, but the
     song reports a provisional assignment and the UI invites a correction).
   - `c < 0.50` → **UNASSIGNED** (**excluded from grading by default**; the user can
     force-assign it in J-302, and then it grades).
2. **Part presence per phrase.** A *phrase* is a contiguous **4.0 s** span of the note
   track (bar-aligned spans when a score is present — P-304's alignment defines the bar
   map). A part is **PRESENT** in a phrase iff it has ≥ 1 note there **and** the mean
   assignment confidence of its notes in that phrase is ≥ **0.60**; otherwise **ABSENT**.
   **ABSENT parts are DIMMED, never hidden**: the user must be able to see that we did
   not find that part (AGENTS §11 honesty rail; the same pattern as the existing D-9/D-12
   chip rules).
3. **Unison flag.** Two or more parts assigned the **same MIDI pitch within ±25 cents**
   in the same phrase ⇒ every one of those notes carries `unison: true`. Unison notes
   keep their own per-part confidence. **Grading stays per-part** (a live pitch frame is
   matched to the best-scoring part), so a unison never double-counts one singer.
4. **Which track grading uses, in order:** (a) the **correction overlay** (J-302) if
   present — the overlay is authoritative; (b) else the **score-informed / corrected
   track** if an alignment succeeded with confidence ≥ **0.70** *and* it improved note
   agreement; (c) else the **heuristic track**. In case (c) the UI must say the
   assignment is heuristic and report the CONFIRMED / PROVISIONAL / UNASSIGNED split.
5. **Tuning is a gate, not a preference:** P-306's BENCHMARKS v2 must publish a
   **reliability table** (confidence band → precision) so that a band which does not
   hold its promise is *visible* rather than assumed. A band whose measured precision is
   worse than the band below it is a tuning defect to fix before the M3 gate.
6. **Degradation, restated so nobody can misread it:** a missing score ⇒ heuristic-only;
   a failed or low-confidence assignment ⇒ heuristic-only; **neither may fail the
   import** (D-10/D-12).
**Affects:** P-303, P-304, P-305, P-306, J-301, J-302, J-304, J-401 (M4 grading),
CONTRACTS v1.1 (C-5 grading inputs + the NoteTrack metadata fields), BENCHMARKS v2.

## D-40 | 2026-11-24 UTC | Leto | RULED (executes D-10 — the MusicXML parser scope for M3, and the score's OPTIONAL status)
**Context:** D-10 ruled the principle (minimal Swift parser, note events only, no
external XML dependency) but not the *shape* of it. **P-304 (Paul) and J-304 (Jess)
both need the same parser**, and AGENTS §0 requires the core to stay portable (no
UIKit/SwiftUI in engine code) so `pitchnotes-android` / `-linux` can reuse it. Two
parsers would be two truths; a UI-layer parser would not be portable.
**Ruling:**
1. **ONE parser, in the portable engine core (Paul's lane, `Engine/**`), Foundation
   `XMLParser` only. NO new dependency** (no libxml, no MusicXML library). Jess's
   J-304 consumes the parsed result through the contract — **she does not write a
   parser.**
2. **Scope — NOTE EVENTS ONLY.** Input: `<score-partwise>`. Per `<part>`: `<measure>`
   index, and per `<note>`: `<pitch>` (step + alter + octave → MIDI), `<duration>`
   (in `<divisions>` units), `<voice>`; `<rest>` is skipped but its duration advances the
   timeline; `<part-list>/<score-part>/<part-name>` supplies the part label. A
   `<divisions>` change mid-part is honoured (the timeline stays honest). **Explicitly
   OUT of scope:** `<score-timewise>` (rejected with an honest error), engraving and
   layout (`<print>`, `<defaults>`, fonts), `<direction>`/lyrics text, harmony and chord
   symbols, `<backup>` handling beyond a linear timeline, and MusicXML 4.0 extensions.
   **A file that uses only excluded features yields an EMPTY score plus an honest
   "no note events parsed" notice — never a crash, never a failed import.**
3. **The score is OPTIONAL end-to-end.** A missing `score.musicxml`, an unreadable file,
   or a malformed score ⇒ **heuristic-only** note tracking; the import still succeeds and
   the UI states why the score was not used (D-12: score alignment is an accuracy boost,
   **never** a requirement for grading).
4. **Output shape = the contract's score-note list (CONTRACTS v1.1):**
   `{midi, start_s, end_s, measure, part_id, voice}` — times in seconds at the score's
   own tempo, **before** any alignment to audio. P-304's DTW hook consumes exactly this.
5. **Alignment is a separate step** (P-304) and is gated by D-41 §4's 0.70 confidence
   threshold. **The parser never aligns by itself.**
**Affects:** P-304, J-304, CONTRACTS v1.1 (the score-note list + `score.musicxml`
optionality), D-12.

## D-39 | 2026-11-24 UTC | Leto | RULED (the ORT runtime + the vendor scope for basicpitch.cpp — the ONE-runtime decision P-301 needs; the trimmed-ORT route is REJECTED and libremidi is DROPPED)
**Context:** PLAN P-301 and L-008's reference table assume *"basicpitch.cpp + ort-builder
minimal ORT (weights→.c/.h)"*. basicpitch.cpp's own build uses a **trimmed** ONNX
Runtime produced by ort-builder, with the model compiled into `model.ort.c/.h` (1.84 MB
of C source). **We already link ONNX Runtime 1.24.2 via SPM** (D-13; mirror
`thesagezm/onnxruntime-swift-package-manager`, tag 1.24.2, revision b7fb7f7). Linking a
second ORT inside one static IPA is a symbol/static-link hazard, and the CI gate's
no-@rpath + static-patch checks (§6) are exactly where that breaks. **Verified today:**
`olilarkin/ort-builder` = **MIT**, HEAD `61201bf3b9f4af0df6214d35609e7d18488be602`;
`celtera/libremidi` license reads **NOASSERTION** on GitHub (**unknown ⇒ not shipped**,
AGENTS §9); `sevagh/basicpitch.cpp` = **MIT**, HEAD
`e0cf072d59fc87846e5be6ee7841bf726552ce9b`.
**Ruling:**
1. **(a) IS RULED — basic-pitch runs under the EXISTING SPM ORT 1.24.2. ONE runtime.**
   P-301 loads `nmp.onnx` (D-42) through the ORT session we already link. **No second
   ORT, no duplicate ORT symbols, no second NOTICE obligation, no ORT version skew
   against 1.24.2.**
2. **(b) IS REJECTED for M3 — the ort-builder trimmed-ORT route** (second ORT +
   `model.ort.c/.h`). It stays a **documented** fallback, not a fallback we build: if
   L-302's IPA size check shows ORT's footprint is the blocker, that is a **NEW ruling**
   with its own no-@rpath + symbol proof — never a quiet switch.
3. **libremidi IS NOT NEEDED ⇒ EXCLUDED from the intake.** Paul emits NoteTrack JSON
   (C-2); Jess owns UltraStar text (J-303); a MIDI export, if ever needed, is Swift.
   (libremidi's own license also reads NOASSERTION.) The vendored `src/midi_notes.cpp`
   is patched to drop the MIDI writer and to **export** the note-event function
   (`output_to_notes_polyphonic`) that the bridge needs.
4. **The intake scope is EXACTLY:** `LICENSE` (MIT, verbatim), `README.md` (the L-008
   intake record), `patches.log`, `src/basicpitch.hpp`, `src/midi_notes.cpp`,
   `src/ort_inference.cpp` — all from the pinned SHA above. **NOT vendored:** `src_cli/`,
   `src_wasm/`, `web/`, `scripts/` (reference only), `ort-model/model.ort*` and
   `model.ort.c/.h` (**the compiled weights — weights never enter git**, AGENTS §6), and
   every submodule: `vendor/onnxruntime` (we use SPM ORT), `vendor/libremidi` (ruling 3),
   `vendor/libnyquist` (CLI-only audio loading; our decoder is AVFoundation/EngineCore),
   `vendor/oboe-resampler` (Android-only, not a current target), `vendor/ort-builder`
   (**reference only — MIT, HEAD 61201bf…, NO CODE COPIED**), `vendor/eigen` (ruling 5 —
   **we reuse the Eigen already vendored at `vendor/demucs.cpp/third_party/eigen`; no
   second copy is taken**).
5. **Eigen — REUSE THE COPY THAT IS ALREADY VENDORED. Do NOT vendor a second copy,
   and X-313 is NOT needed.** The core needs it (`Dense` +
   `unsupported/Eigen/CXX11/Tensor`). Eigen is MPL-2.0, header-only ⇒ shippable
   unmodified under D-32.5 **with attribution**. **Eigen is ALREADY in this repo** at
   `vendor/demucs.cpp/third_party/eigen` (upstream pin
   `dd8c71e62852b2fe429edb6682ac91fd1c578a26`, MPL-2.0, vendored unmodified under
   D-32.5), and that drop **already includes `unsupported/` — i.e. the exact
   `unsupported/Eigen/CXX11/Tensor` header this core needs.** So basicpitch.cpp
   compiles against `-Ivendor/demucs.cpp/third_party/eigen` — the **same headers,
   the same pin** — with **no new intake, no second copy in the repo, and no second
   attribution obligation**. The earlier text in this §5 (which recommended a
   minimal-tensor shim and told Paul to queue an intake X-313) was **STALE and is
   CORRECTED HERE**; it was written before the existing Eigen drop was checked
   against this requirement. **The minimal-tensor-shim route is withdrawn** — it
   would hand-reimplement an API the repo already ships, for no gain.
   *(Corrected 2026-11-24 UTC, before this ruling reached `main`; the correction is
   a factual fix to a same-session draft, not a re-litigation.)*
6. **The model-load patch is the only behavioural change upstream:** the session is
   created from a **file path** (`Ort::Session(env, model_path, options)`) instead of
   the embedded `model_ort_start` blob, and `ort_inference()` gains a model-path
   parameter. Everything else stays upstream-identical so a future re-drop is a small
   diff (patches.log).
7. **Compile proof is P-301's job, and a failure there is a FIX task on the LETO side**
   (`vendor/**` is mine per AGENTS §12): if the drop does not compile under the SPM ORT,
   Paul files the FIX and Leto re-applies the patch — **Paul does not edit `vendor/**`.**
**Affects:** P-301, P-302, P-307, L-302 (basicpitch-spike + IPA size check), L-303,
X-312, `vendor/README.md` (its reference table is amended by this ruling),
`Models/manifest.json`.

## D-38 | 2026-11-24 UTC | Leto | RULED (M2 gate session 11 — the HUMAN's close-out order: Leto finishes M2 alone; the gate closes on the CI + contract evidence; the two human legs are carried into M3, NOT claimed as done)
**Context:** The human owner (thesagezm) closed the M2 lane chats: *"no more Jess and Paul
sessions for M2… finish everything yourself… I want us to move to M3."* M2 had run for
days with the gate one step from closing: the whole engine lane was merged, the app lane
was merged, the swap seam was un-executed, and step 5(c) was blocked on Jess's binding
being on `main`. The handoff asked for a merge order that needed two other agents to
show up. The human's instruction removes that dependency. **AGENTS §1 sends
Leto-vs-principle and scope questions to the human owner; the human has now answered
one.** This entry records that answer openly rather than letting a lane-rule bend
happen silently.
**Ruling:**
1. **THE HUMAN'S ORDER IS THE RULING, AND IT IS RECORDED HERE.** Leto executes the
   remaining M2 work in this session, alone, and drives M2 to a tagged close so M3 can
   open. The order is not "skip the gate" — it is "do the gate yourself".
2. **LANE DISCIPLINE — ONE RECORDED, HUMAN-AUTHORIZED DEVIATION (AGENTS §12).** Leto
   executes the **J-lane swap seam #1** and the **J-lane conflict resolution** in the
   jess→main merge. Both are taken from **Jess's own work** (her probe
   `jess-swap-probe-v6`), not newly designed: the seam is her recipe, and the ONE
   change beyond it is the migration of the app's single reference to the deleted
   lane-local decoder — the line the probe proved was missing. **THE DEVIATION ENDS
   WITH M2.** From M3 the three-lane discipline resumes: Paul owns `Engine/**`, Jess
   owns `App/**`/`Features/**`, Leto owns the integration lane.
3. **THE M2 GATE CLOSES ON THE CI + CONTRACT EVIDENCE.** Specifically: the whole M2
   stack merged to `main`; the M2 gate run on `main` is green with **ALL 8 jobs**
   (including `build-ipa`, which compiles the REAL binding + the REAL ALAC writer with
   `SEPARATION_IMPORT_ENGINE` ON, and `logic-tests`, which runs the swapped suite);
   `separation-spike` REAL green; contracts at **v1.0.3**; D-22/D-25/D-30/D-31/D-32
   ruled; `m2` tagged.
4. **THE UX §10.2 DEVICE DEMO WAS NOT RUN — AND IS NOT CLAIMED.** It needs an iPhone
   12 Pro Max, the 84 MB htdemucs weights, and a human. **Leto does not fabricate a
   device result.** The demo's steps are preserved **verbatim** as a seeded M3 row
   (**L-205**), which also carries the **device RTF / peak RSS / thermal** numbers —
   the P-603 standing ask and the only source of §8's device numbers. **The M2 device
   demo rides along with the M3 demo: same device, same weights, one trip, both
   results.** Rows **J-206 / J-207 / J-208 are REVIEW, not DONE** — their code is
   complete and green, and each carries a device leg only a human can run.
5. **THE D-30 TIER B SIGN-OFF IS OUTSTANDING — AND IT DOES NOT BLOCK `m2`.** htdemucs
   weights are MIT-licensed but their training data carries NC terms ⇒ **Tier B with a
   recorded risk** ⇒ **human sign-off before any COMMERCIAL / App Store distribution**.
   Sideloading (SideStore/LiveContainer) needs nothing. The sign-off is a human action
   **by definition** — Leto cannot sign it and does not pretend to. It is tracked in
   this entry and surfaces again with the App Store readiness memo (L-602).
6. **WHAT DOES NOT CHANGE.** **D-37 STANDS:** no separation arm meets §8's device
   budgets (RTF ≤ 2×, RSS < 1.5 GB) on ANY measured environment, so **M2 separation is
   an OFFLINE / QUALITY-MODE job** and closing the RTF gap belongs to **M6** (CoreML
   EP). The miss is **RECORDED, NOT PAPERED OVER**. D-30…D-37 are not re-litigated.
   The honesty rail (AGENTS §11 — never promise perfect 5-way separation) carries into
   M3 unchanged, and the M3 milestone header repeats it.
7. **M3 OPENS IMMEDIATELY, SEEDED AND READY.** `m2` is tagged, the M3 milestone header
   is live, and the board carries P-301…P-306, X-301, J-301…J-304, L-205, L-301…L-304,
   X-302 (plus the pre-seeded P-307…P-309, X-311, P-605). **L-303's D10 (MusicXML
   parser) and D12 (assignment confidence thresholds) must be ruled EARLY** — they
   block P-303/P-304, the M3 long pole.
**Affects:** AGENTS §12 (one recorded deviation, M2 only), QUEUE.md (L-204 DONE; J-206/
J-207/J-208 REVIEW; L-205 seeded; the M3 seed), PLAN.md (the M2 gate row + the M3 open
condition), DECISIONS.md (this entry), `project.yml` (step 5(c) @dcdfbff), the M2 gate
run on `main` (ALL 8 GREEN), and the M2 tag.

## D-37 | 2026-11-23 UTC | Leto | RULED (M2 gate session 10 — the D-25 chunk-policy arm is decided BY MEASUREMENT; Rule 3 escalation answered)
**Context:** The D-25 protocol was fixed at QUEUE 2026-11-22T21:00Z §6 (Rules 1–4) so the gate could
never stall on a judgement call. Paul has now landed both measurement legs and escalated the
outcome with the numbers, as Rule 3 requires:
- **L3** (BENCHMARKS §4.1, v1.6): 30.0 s synthetic mix, **3 paired repeats × 3 arms**, same fixture,
  same weights (htdemucs fp16 ggml, sha256 `72b17c42…df0064`), same runner class, 1 vendor thread,
  **Linux dev box — ENV-LABELED, NOT A14**.
- **L4(a)** (BENCHMARKS §4.2, v1.7): 240.0 s synthetic mix (8× the L3 fixture), `planDefault` arm,
  1 repeat, same env.
The numbers below are quoted from Paul's own tables in `Docs/BENCHMARKS.md` §4.1/§4.2; they are not
re-derived here. I am answering the Rule-3 escalation.

| arm | all-sources SDR | instrumental SDR | vocals SDR | NSDR (all-src) | wall | RTF | peak RSS |
|---|---|---|---|---|---|---|---|
| reference (whole song) | n/m (it IS the baseline) | n/m | n/m | n/m | 692.2 s | **23.07** (22.17–27.50) | 1829 MB (1781–1885) |
| muskeyRecipe (4.5 s / 1.0 s) | **1.63 dB** | 8.07 dB | 1.11 dB ⚠ | −21.28 dB | 1048.2 s | **34.94** (33.19–36.72) | 1767 MB (1738–1785) |
| **planDefault (8.0 s / 2.0 s)** | **6.39 dB** | **12.11 dB** | 5.06 dB ⚠ | **−16.51 dB** | 1298.5 s | **43.28** (40.53–43.73) | 1778 MB (1740–1788) |
| planDefault @ 240 s (L4(a)) | n/a (paired comparison lives in the 30 s rows) | n/a | n/a | n/a | 8717.6 s | 36.32 | **1805 MB** |

**Ruling:**
1. **RULE 1 FAILS — `muskeyRecipe` IS REJECTED.** Its SDR gate is decisive: 1.63 dB vs 6.39 dB
   all-sources = **4.76 dB behind** (instrumental 8.07 vs 12.11 = 4.04 dB behind). Its other two
   gates pass (RTF 34.94 ≤ 1.25 × 43.28 = 54.10 ✓; peak RSS 1767 ≤ 1778 MB ✓), but Rule 1 requires
   ALL of them. **⇒ No §8 window deviation is recorded, and none is needed: the shipped arm keeps a
   §8-native 5–10 s window.**
2. **RULE 2's PRECONDITION FAILS ⇒ RULE 3 TRIGGERED ⇒ ESCALATED TO ME ⇒ RULED HERE.** Rule 2 would
   have selected `planDefault` had both arms been in budget; neither is (see §4). The Rule-3
   reversible option was designated "the better-quality arm at `planDefault`, flagged".
   **THE SHIPPED DEFAULT IS `planDefault` — 8.0 s window / 2.0 s overlap / linear crossfade.**
3. **THE REQUIRED LANDING SITE IS ALREADY SATISFIED — PAUL OWES ZERO CODE FOR D-25.**
   D-36 §6 made the arm land as `DemucsEngine.init(modelPath:threads:policy:)`'s default `policy`.
   Verified on `origin/paul` @599b441, `Engine/Separation/DemucsEngine.swift:80–81`:
   `policy: ChunkPolicy = .planDefault` — **already the default.** Nothing to change, no new ruling
   to implement. **P-202's only open item (this ruling) is now closed; the row is gate-closable.**
4. **THE BUDGET MISS IS RECORDED, NOT PAPERED OVER.** No arm meets §8's device budgets on any
   measured environment: dev-box RTF 34.94 / 43.28 against the ≤ 2.0 target, and peak RSS 1767 /
   1778 MB against the < 1.5 GB target. **The miss is NOT caused by chunking** — the whole-song
   REFERENCE itself is RTF 23.07. The derived macOS-runner factor (≈3.7×, from the §4 CI row) puts
   the long-form arms at ≈ 9.4 (muskey) / ≈ 11.7 (plan) — still ≫ 2.0. **§8's RTF ≤ 2× and
   RSS < 1.5 GB are NOT amended by this ruling; they remain the targets** — but they are **NOT MET**
   by M2's CPU path. The honest product consequence: **M2 separation is an OFFLINE / QUALITY-MODE
   job** (foreground progress, or `BGProcessingTask` while charging, per §8) — not a
   "≤ 2× song length" interactive path. **Closing the RTF gap belongs to the M6 acceleration phase
   (CoreML EP, same ONNX models — AGENTS §0 hard rail 2), not to M2.** The A14 numbers arrive from
   the §10.2 device demo (P-603 / Jess's J-206 readout) and go into BENCHMARKS §6 — **runner
   numbers are never presented as device numbers, and these are not.**
5. **THE MEMORY CLAIM IS THE ONE THAT HOLDS.** L4(a): 8× the audio cost grew peak RSS by **+27 MB
   (+1.5 %)** — the peak is the vendor's per-segment working set (~1.7–1.8 GB), not whole-song
   accumulation — and 1805 MB is under the Linux 2.0 GB spike sanity bound. **P-202's "4-minute
   synthetic processes without OOM" ac leg is MET on this path.** But the measurement comes from the
   **C++ MIRROR**, which accumulates MORE than the Swift shipping path (four source stems vs the
   Swift driver's two blended output stems) — and the Swift driver's own whole-song accumulation
   term DOES scale with length. **A streaming stem writer (write each window's blended stems to
   disk instead of accumulating them) is therefore a REAL follow-up, filed as X-214 (owner: paul,
   M3-prep, NON-GATING for `m2`)** — recorded, not smuggled into this gate.
6. **CHUNKING LOSES ON RTF BY CONSTRUCTION — a standing fact, not a re-litigation.** The vendor pads
   every external window to full 7.8 s internal segments (an 8 s window costs 15.6 s of vendor
   compute; a 4.5 s window costs 7.8 s), and the measured ordering matches that cost model exactly
   (reference 23.07 < muskey 34.94 < plan 43.28). **Any future window-policy change must beat this
   cost model with measurement, not with opinion.** (Paul's honest cost model from the vendor source
   is what predicted the outcome before the run — it was right.)
7. **TWO SMALL POINTS ACCEPTED (no new row, no contract change):** (a) the D-9 near-silent
   instrumental threshold (**−50 dBFS RMS**) is **ACCEPTED** as the M2 heuristic constant — it lives
   in EngineCore, it is **not** a contract item, and it is revisited only with evidence; (b) the
   engine-side cache index is **not** D-4's library index (that is Jess's J-202) — the distinction is
   correct and stands as stated.
8. **THE VOCALS-SDR COLUMN IS NOT A QUALITY CLAIM.** On the L3 fixture the tone energy routes to
   other stems, so the vocals stem sits at ≈ −70 dB and the SDR of two near-silent signals is noise
   (1.11 dB vs 5.06 dB — a 3.95 dB spread that is meaningless in itself). **The primary quality
   numbers are all-sources + instrumental.** Any real vocal-separation quality claim needs a
   truth-bearing fixture (known stems) — that is M3's eval-harness job (X-301/X-311), not M2's.
9. **NOTHING HERE RE-OPENS ANYTHING.** Rules 1–4 were applied as written; D-22..D-36 stand; the
   next decision letter is **D-38**.
**Affects:** P-202 (REVIEW → gate-closable; the D-25 arm is ruled), P-201/P-203/P-204/P-205 (gate
rows), P-206 (M6/D-31, non-gating), P-603 + J-206 (the A14 device numbers → BENCHMARKS §6),
`Docs/BENCHMARKS.md` §4.1/§4.2/§6, `Docs/ENGINE.md`, **X-214 (new: streaming stem writer,
owner paul, M3-prep, non-gating)**, L-204 (M2 gate).

## D-36 | 2026-11-23 UTC | Leto | RULED (M2 gate session 9, same session — SUPERSEDES D-35 §1/§2 after Jess's in-flight work was read and PROVEN; the FINDING stands, the SHAPE changed)
**Context:** D-35 (committed earlier this session, `029408c`) ruled that the M2 app-facing engine
would be a NEW app-target facade (`SeparationImportEngine`, `init(modelPath:libraryRoot:)`) whose
`separate` would publish the bundle, and that Jess's factory would change by ONE LINE. **Two
things that happened after D-35 was written changed the ruling — and I am recording the
correction openly rather than letting two shapes exist:**
(1) **JESS'S OWN WORK moved while I was ruling.** Her branch (`origin/jess` @9074653) now carries
a rewritten binding: the app builds `DemucsEngine(modelPath:)` (Paul's app-target bridge),
injects `demucs.separationRun()` into `SongBundleImportEngine(libraryRoot:separator:)`, and drives
the engine's EXISTING whole-import call `importSong(source:title:) -> ImportOutcome` — one call
that owns decode → separate → assemble → atomic publish. The app-side seam hides the difference
behind ONE closure (`ImportEngineHandle.runImport` → an app-owned `PublishedImport`), so the C-3
pair is still what the MOCK runs and the UI is untouched. **CI-proven: probe `jess-swap-probe-v5`
run `45098520720` = `build-ipa` SUCCESS with `SEPARATION_IMPORT_ENGINE` ON, `canImport(ImportKit)`
TRUE and the REAL classes in place** — her binding compiles against Paul's actual API
(`DemucsEngine.init(modelPath:threads:policy:)`, `separationRun()`, `SongBundleImportEngine.init(libraryRoot:separator:)`,
`importSong`, `ImportOutcome` — all verified present in `origin/paul`).
(2) **MY OWN SHAPE WAS TECHNICALLY INFERIOR, and the reason is the manifest, not the taste.** The
bundle's `song.json` needs facts that only the DECODE stage produces (the source hash, the decoded
duration, the normalised mix). Splitting the flow into `importAudio` → `separate` forces a SECOND
decode/hash to build the manifest, and splits the all-or-nothing guarantee (C-8: no partial bundle,
NO residue) across two calls with the APP in between — exactly the atomicity C-2.2/C-8 exist to
provide. Jess's shape keeps the whole import inside ONE atomic, already-tested, already-written
engine call (`ImportOrchestrator.run(source:…)`, with staging discipline + pre-publish validation +
the C-9 publish + the global monotonic progress bands).
**Ruling:**
1. **D-35 §1 (the facade) and §2 (the one-line factory change) are SUPERSEDED. D-35's FINDING —
   the C-3 pair as it stood could not publish, and the real-engine import would have failed the
   app's own C-2.2 completeness check — STANDS and is the reason for this ruling. The contract
   clause D-35 added is RESTATED in v1.0.3 to be shape-agnostic.**
2. **The M2 real path is the ATOMIC whole-import call (Jess's shape), and it is RATIFIED.**
   The app drives ONE call that owns decode → separate → assemble → atomic publish; the app
   translates the outcome at ONE seam point (`PublishedImport`); the mock keeps the frozen C-3
   pair; the UI changes not at all. The app owns the weights path (J-207) and constructs the
   engine behind its factory (D-34 §3) — that is the app's job and it is lane-correct.
3. **C-9.1 IS ADDED (CONTRACTS v1.0.3):** the M2 bundle-producing engine exposes a whole-import
   entry point — `importSong(source: URL, title: String) async throws -> ImportOutcome` — and the
   app drives an engine that has it through that call (an engine without it is driven with the
   frozen C-3 pair, as the mock is). **NO NEW SWIFT PROTOCOL IS REQUIRED** — the app-side
   `runImport` closure IS the interface, and the app binds the concrete engine at its factory
   (which is exactly what compiles today). Paul MAY publish an `AtomicBundleImporting` protocol
   in EngineCore as an additive nicety; it is **NOT a gate item**. Naming the entry point in the
   contract is what protects Jess's binding from a rename.
4. **C-9 RULE 5 IS RESTATED (shape-agnostic):** what the contract requires is the OUTCOME — the
   import flow the app drives ENDS with a COMPLETE published bundle (`song.json` present) and
   `importedBundleID` set. HOW the engine gets there (the atomic call, or a C-3 pair whose
   `separate` publishes) is the engine's business. My v1.0.2 wording ("by the time `separate`
   returns…") was over-specified and is withdrawn.
5. **PAUL'S REMAINING WORK SHRINKS — X-211 (the facade) IS CANCELLED.** Paul owes: X-213 (the
   `ALACStemWriter` compile fix — now also a `build-ipa` red once step 5(a) lands), P-202 L3 (the
   D-25 numbers) + L4(a) (the 4-minute no-OOM run), P-204/P-205 close (bundle sizes logged), and
   the D-25 arm as `DemucsEngine`'s default `policy` (see §6). **No new facade, no new orchestrator
   entry point, no change to `separate`.** Jess's session-7 finding and her probe already reported
   the two ALAC facts Paul needs (`AVAssetWriterInput.sourceFormatHint` is GET-ONLY ⇒ delete the
   assignment; `AVAudioFile.read(into:frameCount:)` returns Void ⇒ the count is
   `buffer.frameLength` after the read); the remaining work is the `CMSampleBuffer` conversion.
6. **THE D-25 PICK MAPS ONTO `DemucsEngine.init(modelPath:threads:policy:)` — the `policy:`
   DEFAULT (currently `.planDefault`).** The app constructs `DemucsEngine` and does NOT know about
   `ChunkPolicy`, so the arm chosen under the D-25 protocol MUST land as that default (or the app
   must be taught the arm — worse). Paul: the D-25 ruling therefore has a REQUIRED landing site.
   Rules 1–4 (QUEUE 21:00Z §6) are unchanged, the tie goes to `planDefault`, and runner numbers
   are never device numbers.
7. **STEP 5 IS RESHAPED (X-209 updated):** (a) project.yml `packages:` += `ImportKit: {path:
   Engine/ImportKit}` + app `dependencies:` += `- package: ImportKit` / `product: ImportKit`
   (PROVEN by BOTH probes — mine `45097390536` and Jess's `45098520720` wired it the same way);
   (b) app `sources:` += `Models/manifest.json` (X-207) — AFTER paul→main lands the manifest that
   carries the `htdemucs` entry; (c) **the `SEPARATION_IMPORT_ENGINE` compilation condition ALONE**
   — **NO `Engine/Separation/SeparationImportEngine.swift` source path (the class does not exist and
   is no longer needed)** — LAST and as its own commit, after (a)+(b) and after Jess's binding is
   on main. Plus, at step 5: drop `optional: true` from the two `Engine/Separation` entries, remove
   the X-201 branch-state adapter from build.yml, and add the Info.plist Files-container keys.
8. **THE ORDER IS UNCHANGED** (D-34 §5): paul→main → Jess rebase + swap seam #1 → jess→main →
   leto→main step 5(a)+(b) then (c) → main gate run ALL 8 → human device demo → Tier B ask → tag m2
   → open M3. The merge order is CONTRACTUAL and is not re-opened.
**Affects:** CONTRACTS.md (v1.0.3 — C-9 rule 5 restated + NEW C-9.1 + changelog), QUEUE (X-209
reshaped, X-211 CANCELLED, X-212 SUPERSEDED by Jess's rewrite, L-204), `Engine/ImportKit`
(`SongBundleImportEngine.importSong` — unchanged, now the ratified entry point),
`App/Sources/Features/Import/{ImportEngineSeam,RealImportEngineFactory,ImportModel}.swift`
(Jess's rewrite, as built), `project.yml` (step 5(a)+(b)+(c) — no facade path).

## D-35 | 2026-11-23 UTC | Leto | RULED (M2 gate session 9; the M2 real-engine seam surface is FIXED + the C-3 import flow must END in a PUBLISHED bundle) — **§1/§2 SUPERSEDED BY D-36 (same session); the FINDING and the spirit stand**
**Context:** Session-9 gate review, after both lanes moved past the session-8 checkpoint
(paul @2d9f7f8, jess @772c112). Three facts, all found by reading code — not by trusting a row:
(1) **The X-208 surface does not exist.** Paul landed P-204's Apple side as
`SongBundleImportEngine` inside the `Engine/ImportKit` SPM package — `init(libraryRoot:separator:)`,
NON-throwing, separator injected — and Jess's committed binding expects an APP-TARGET
`SeparationImportEngine` with a THROWING `init(modelPath:)`. Session-8 Finding 1 stands
(`Engine/Separation/SeparationImportEngine.swift` is still absent from origin/paul); the two
lanes have now built to two different surfaces, and D-34 §2/X-208 were written before either
implementation existed.
(2) **NEW, GATE-BREAKING — the C-3 import flow cannot publish a bundle as it stands.**
Jess's flow (J-201 `ImportModel`) drives the FROZEN C-3 API — `importAudio(url:)` then
`separate(audio, mode:)` — and then REQUIRES a complete published bundle: she resolves the id
via C-9 and throws `EngineError.importFailed("completed bundle failed the completeness check")`
unless `<libraryRoot>/<id>/song.json` exists. Paul's ONLY publish path is `importSong(source:title:)`
(the whole-path orchestrator: decode → separate → assemble → publish); `SongBundleImportEngine.separate()`
returns the separator's RAW stem URLs, never assembles, never publishes, and leaves
`importedBundleID` nil. ⇒ With the real engine compiled in, the M2 demo would import, separate,
and then FAIL THE APP'S OWN COMPLETENESS CHECK: no bundle in the library, no stems in the mixer.
This would have surfaced only at the human demo, after the entire gate.
(3) **Session-8 Finding 2 is RESOLVED** — the C-9 `BundleProducingEngine` protocol now exists in
EngineCore (Paul @5258632, `Engine/Sources/EngineCore/ImportProgress.swift`), verbatim per §C-9.
**Ruling:**
1. **The M2 real-engine seam is ONE app-target facade — `Engine/Separation/SeparationImportEngine.swift`
   (Paul's lane; X-211). Exact surface, frozen for both lanes:**
   ```swift
   public final class SeparationImportEngine: ProgressReportingEngine, BundleProducingEngine, @unchecked Sendable {
       public init(modelPath: URL, libraryRoot: URL) throws
   }
   ```
   - `init` THROWS when the htdemucs ggml weights cannot be loaded. Jess's factory catches it
     and surfaces an actionable error; it must NOT fall back to the mock (D-34 §3, D-12 honesty).
   - `importAudio(url:)` → decode + normalize to the 44.1 kHz mix (staged; NO publish).
   - `separate(audio, mode: .twoStem)` → separate + assemble (ALAC stems + `song.json` v1.0) +
     ATOMIC PUBLISH under `libraryRoot`; set `importedBundleID` to the published DIRECTORY name;
     return the PUBLISHED stem URLs. On failure/cancellation: throw, `importedBundleID` stays
     nil, NO partial bundle (C-2.2).
   - C-8 progress stays monotonic across the whole flow; 1.0 only AFTER the publish rename.
   - The facade is the ONLY place that knows the vendor bridge: it constructs `DemucsEngine`
     (app target) and injects it into the ImportKit `SongBundleImportEngine` (SPM package).
     ImportKit stays free of the C++ bridge; EngineCore stays portable (Linux loop clean).
   - The source MUST be decoded ONCE per import. The C-3 flow already decoded in `importAudio`;
     the facade must not decode the source a second time.
   - **The APP MUST NOT CONSTRUCT THE ASSEMBLER OR THE BRIDGE ITSELF.** The app target does
     not import `ImportKit` for the import path and does not build a `DemucsEngine`; the facade
     owns that wiring. (This SUPERSEDES the app-side-construction sketch Jess recorded in her
     session-7 LOG — "both call shapes … the app injects `DemucsEngine.separationRun()`" — which
     would have put the vendor-bridge wiring in the APP lane and created a second import path.
     Her independent FINDING is the same one this ruling encodes; her proposed SHAPE is not.)
2. **Jess's `RealImportEngineFactory` changes by ONE LINE** (X-212, Jess's lane):
   `try SeparationImportEngine(modelPath: modelURL, libraryRoot: bundleRoot)` — she already
   receives `bundleRoot` in `makeEngine(bundleRoot:)`. No other app change, no view change, no
   UI/UX change (the J-105 precedent). **The app's import path stays the frozen C-3 pair**
   (`importAudio` → `separate`) — there is ONE import path in the app, not two, and the app
   does not need to know whether the engine conforms to anything beyond C-8 + C-9.
3. **C-3/C-9 semantics CLARIFIED (CONTRACTS v1.0.2 — additive clarification, NO signature
   changed):** the C-3 import flow IS `importAudio` → `separate`, so the publish happens INSIDE
   that flow. By the time `separate` returns, a conforming M2 engine MUST have published a
   COMPLETE bundle under the library root (C-2.2 completion marker `song.json` present) and MUST
   have set `importedBundleID`. An engine that returns stems without publishing satisfies C-3 but
   NOT C-9 for M2, and the consumer rejects it with the C-2.2 completeness check. This pins down
   WHEN the publish happens; it changes no signature and re-opens nothing (C-9 rule 1 already
   implied it, and C-9 rule 3's derivation fallback presupposes it — a published stem's parent
   IS the bundle directory).
4. **Paul's `SongBundleImportEngine` (ImportKit) is the ASSEMBLER, not the app-facing engine.**
   It stays — the facade delegates to it — and the orchestrator gains the entry point that takes
   an ALREADY-DECODED mix (the C-3 flow decodes first, then separates). Implementation is Paul's;
   the REQUIREMENTS are: decode once, publish once, no partial bundle, no residue.
5. **X-210 is CLOSED** (the C-9 protocol landed) and **session-8 Finding 1 is RE-STATED, NOT
   REVERSED**: the app-target facade must EXIST before gate step 5(c) lands the compilation
   condition + the source path (the X-201-r1 missing-file red). Step 5(c) stays LAST and stays
   ONE COMMIT (X-209).
6. **The D-25 decision is NOT pre-empted and NOT re-litigated.** Paul owns the 30 s paired run;
   the protocol (QUEUE 21:00Z §6 Rules 1–4) stands. Preliminary numbers are not a ruling, and
   runner numbers are never presented as device numbers.
7. **Merge order is UNCHANGED** (D-34 §5): paul→main → Jess swap seam #1 → jess→main → leto→main
   step 5(a)+(b) then (c) → main gate run ALL 8 → human device demo → Tier B ask → tag m2 → open M3.
**Affects:** CONTRACTS.md (v1.0.2 — C-3 note + C-9 rule 5 + changelog), QUEUE (X-211 Paul,
X-212 Jess, X-209 dependency updated, X-210 closed), `Engine/Separation/SeparationImportEngine.swift`
(NEW — Paul), `App/Sources/Features/Import/RealImportEngineFactory.swift` (one line — Jess),
`project.yml` (gate step 5c: condition + source path, unchanged in shape).

## D-34 | 2026-11-22 UTC | Leto | RULED (M2 gate session 7; the bundle-identity seam + two demo-blocking gaps closed by ruling)
**Context:** Gate review for L-204 surfaced two facts that would have failed the M2 device
demo on the day, both found by reading the code rather than the rows:
(1) The app's import flow (J-201 `ImportModel`) hard-wires `ScriptedImportEngine` — there
is NO app-side path to the real engine, so "import a real SDA FLAC → stems → mixer" is
impossible as the code stands; and the fact the app needs from a real engine
(`importedBundleID`) is NOT in the frozen C-3 `EngineAPI` (`separate` returns raw stem
URLs). (2) `DemucsEngine.init(modelPath:threads:)` needs the 84 MB htdemucs ggml weights
on device, and **no runtime model downloader exists anywhere in the app** — the manifest
cache scheme (`SwiftF0ModelStore.modelURL`) is only a LOCATOR; the actual fetch lives in
`scripts/models/download.py` (Python, CI-only). The M1 demo passed because the live ribbon
(MPM/YIN) needs no weights — so this gap was never exercised. Meanwhile AGENTS §0/§6 make
runtime model download a HARD rail ("models download once, then never needed again";
"App and CI download once, cache locally, verify SHA256, then run fully offline").
**Ruling:**
1. **C-9 `BundleProducingEngine` ADDED (CONTRACTS v1.0.1, no signature changed).** The
   bundle-identity fact travels in a NEW additive protocol over C-8, not in a changed
   `EngineAPI`. `importedBundleID` is set ONLY after the atomic publish (C-2.2 rename;
   `song.json` = completion marker) and is nil on cancel/failure. The consumer MAY derive
   the bundle dir from a stem URL's parent when an engine does not conform (C-9 rule 3) —
   so C-9 can never become a new blocker; it exists to make an existing dependency explicit.
   Both lanes ack C-9 in their next LOG line (L-006/L-102 precedent).
2. **The M2 device demo REQUIRES a runtime model-download path — assigned, gate-relevant.**
   No weights in git, no weights in the IPA (the 8 MB/21 MB size guard stays), no network
   at runtime beyond the one-time model download (that IS the rail). Download = URLSession +
   SHA256 verify + the EXISTING cache filename scheme (`<name>-<sha256[:16]>`, so
   `SwiftF0ModelStore.modelURL` keeps working) + a Models-screen action + on-demand/first-run
   trigger. Fallback so the demo cannot stall: the human may place the ggml file into the
   app's Files container — SHA256 is still verified before use; I add the two Info.plist keys
   (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`) at gate step 5.
3. **The app-side real-engine swap is a named deliverable, not an implicit hope.** The app
   must construct the real engine behind a factory/seam (mock retained for previews and
   tests), with ZERO UI change — the J-105 precedent applied to the import flow.
4. **P-204's contract surface (Paul's lane, gate row):** the assembled engine must publish
   `importedBundleID` (C-9), decode MP3/FLAC through ImportKit (his own scope note says
   `importAudio` is WAV-only today), write ALAC stems + `song.json` v1.0 atomically, and
   accept the htdemucs cache path from the manifest entry (`name: "htdemucs"`).
5. **This ruling does NOT re-open D-30..D-33 and does not change the merge order.** The
   runbook stands: paul→main → Jess swap seam #1 (+ the two new J-rows) → jess→main →
   leto→main (adapter removal + ImportKit package/dep entries + Info.plist fallback keys) →
   main gate run ALL 8 → human device demo → Tier B ask → tag m2 → open M3.
**Affects:** CONTRACTS.md (C-9 + changelog v1.0.1), QUEUE (J-206/J-207/J-208 to be filed by
Jess in her section; P-204 addenda), L-204 gate runbook step 5, project.yml (Info.plist
keys), Docs/UX.md §10.2 (demo script gains the one-time download step), AGENTS §0 (rail now
has an owner).

## D-33 | 2026-11-22 UTC | Leto | RULED (M2 session; OPTIONAL notesFile semantics — resolves the Paul/Jess round-2 counter-check dispute)
**Context:** Paul's round-2 lane exception (@7df00ba, fixing the 5 C-2.1 `notesFile → String?`
compile-fallout sites) chose `p.notesFile ?? ""` in LibraryCatalog — appendingPathComponent("")
→ directory read fails → renders as a V1 "notes file missing" row. Jess counter-checked the
explicitly-flagged semantic and VETOED it (LOG 12:58Z + BLOCKED merge-guidance entry), with two
evidence pieces. This is a Paul/Jess disagreement → Leto ruling (AGENTS §1).
**Ruling:**
1. **Jess's engine-consistent semantic ADOPTED: `nil` notesFile ⇒ no violation, no report row.**
   Decisive evidence: Paul's OWN EngineCore `BundleValidator.validate(bundleDirectory:)` treats
   `nil` as no-violation (`if let notesRel = p.notesFile { … }`) — one semantic source of truth;
   the app-side renderer must mirror the engine-side validator. Paul's `?? ""` variant would
   false-flag EVERY INSTRUMENTAL part on EVERY real M2 two-stem bundle (V15-consistent:
   INSTRUMENTAL carries no notes) with an empty filename — J-202 inspector FAIL rows on healthy
   bundles + device-demo §10.2 step 5 misleading.
2. **Merge guidance ADOPTED for L-204 (Jess's BLOCKED entry, verified):** at the
   paul↔main/jess↔main conflicts take Jess @21d3beb for LibraryCatalog (nil⇒skip) AND the
   both-worlds integration test (Paul's variant works post-merge but breaks any main-base branch
   and needs re-editing per future C-1 addition); BundleInspectorView equivalent either way.
   Jess's both-worlds fixes CI-proven: 45022908849@13bb874 ALL 8 GREEN. The compile-fix part of
   Paul's exception stands RATIFIED (both lanes agree); only the semantic is overridden.
3. **Going forward:** optional manifest fields are ABSENT-means-clean unless a validator says
   otherwise; any new optional field lands with an explicit nil-semantics note in CONTRACTS.
**Affects:** App/Sources/Features/Library/LibraryCatalog.swift, Tests/Logic (both-worlds test),
CONTRACTS C-2.1/V15 consumers, L-204 merge set, J-202 inspector semantics.

## D-30 | 2026-11-22 UTC | Leto | RULED (M2 session; uniform WEIGHTS PROVENANCE policy — resolves the D-17/D-21 vs demucs inconsistency)
**Context:** D-17 banned NanoPitch's GTSinger-trained weights and D-21.3 banned
grouper/drums outright, while M2 ships htdemucs weights that are trained on MUSDB18 —
under the same "NC training data" logic M2's own model would be banned. Per-model
improvisation is not a policy. Ruling needed BEFORE P-201 lands weights in the HF
repo. All facts below verified against primary sources this session (never the
dossier), D-19.1 precedent.
**Ruling — the three-tier WEIGHTS PROVENANCE POLICY (applies to every model/weights
decision from M2 on):**
1. **TIER A — SHIP (clean):** explicit permissive license on code AND weights +
   commercially clean / CC / permissive training data, or no training data (pure
   DSP). Examples: SwiftF0, silero-vad, basic-pitch (Apache-2.0 + clean), dettato
   transcriber + evidence (Apache-2.0 + clean synthetic training — NOTICE obligation
   D-26.2 stands), demucs.cpp CODE, sevagh/pitch-detection (no training data).
2. **TIER B — SHIP WITH RECORDED RISK:** weights carry an EXPLICIT permissive
   license, but upstream training data has NC terms or is undocumented.
   Requirements: provenance + risk recorded in DECISIONS; **HUMAN SIGN-OFF before
   any commercial / App Store distribution** (v1 stays sideload-first per D-3, so
   Tier B is shippable for sideload builds); NEVER represented as "clean" — the
   licenses screen states the honest provenance line.
3. **TIER C — REFUSE:** no explicit license, explicitly NC-licensed weights, OR
   weights WE would train ourselves on NC data. The last is why D-7's
   NanoPitch-trained-on-GTSinger fallback stays banned: that is us CREATING
   encumbered weights — a different act from using upstream permissively-licensed
   ones. Unknown license = Tier C (verify-before-use, D-15, unchanged).

**M2 classification (demucs / htdemucs):**
- **demucs.cpp CODE = TIER A.** MIT © 2023 Sevag H verified VERBATIM at pinned
  HEAD `4edae497a114de1ccb17ac9b4a2b8fc0144714d7` (2026-11-06) — standard MIT
  text, no non-standard terms. Vendor intake per L-008 executes in this session
  (Leto lane, D-19.2 M1 precedent; P-201 = Paul's bridge/port/spike).
- **htdemucs WEIGHTS = TIER B.** facebookresearch/demucs @`e976d93ecc3865e5757426930257e200846a520a`
  (2023-11-16): MIT © Meta Platforms Inc. and affiliates — LICENSE read verbatim
  AND the README License section states blanket MIT for the release; the same
  README states htdemucs was "Trained on MUSDB HQ + an extra training dataset of
  800 songs" (lines 30/222) — MUSDB18 audio = CC BY-NC-SA (verified verbatim
  2026-11-21, D-21/X-310 forensics) and the 800-song extra set is undocumented.
  → Ships in M2 under Tier B: provenance + risk recorded HERE; human sign-off
  required before commercial distribution; sideload builds unaffected; licenses
  screen copy: "htdemucs weights © Meta (MIT); trained on MUSDB18 (CC BY-NC-SA)
  + additional data — training-data risk recorded (D-30)."
- **dettato grouper/drums: reclassified banned → TIER B** (weights carry an
  explicit Apache-2.0 license; training data MUSDB18/IRMAS NC — verified
  verbatim). FUNCTIONAL OUTCOME UNCHANGED: still not shipped in v1 (author
  admits weakest stage; 73 GM instrument classes; needs our synthetic-SATB
  retrain per D-21/X-301). D-21's benchmark/retrain plan stands.
- **NanoPitch weights: remain effectively TIER C** until the weights' own license
  is verified explicit-permissive (never done — D-7) AND human sign-off. Moot in
  practice: D-17's outcome (vendored MPM/YIN ribbon) is final for shipped v1.
- **Community RoFormer checkpoints (BS-Roformer-SW, MVSep 53-stem, viperx,
  KimberleyJensen, UVR/MDX): TIER B only if an explicit permissive weight license
  is verified (X-310 pending); TIER C otherwise.** Verify-before-use unchanged.

**Affects:** P-201..P-205, D-15 (baseline list gains the tier lens), D-17.2/D-21.3
(superseded ONLY in phrasing: blanket NC ban → Tier B process for upstream
explicit-permissive weights; self-trained-NC stays banned), AGENTS §9/§11
(amended by this ruling, separate commit), Models/manifest.json `license` fields
(Tier B entries must say so), J-204 licenses screen, L-602/L-603 (commercial
distribution gate = human sign-off checkpoint), X-310.

---

## D-31 | 2026-11-22 UTC | Leto | RULED (P-206 scope move)
**Context:** Paul carries 7 GATING M2 tasks (P-201..P-205, P-207, P-208). P-206
(windowed-roformer ONNX export + benchmark vs demucs.cpp) is an L-size R&D item
with no M2 gate dependency: htdemucs two-stem satisfies the M2 quality bar (§0
SDR ≥ 8 dB synthetic vocals), and a RoFormer swap is only decision-relevant when
the M6 quality-mode question is live (P-605, itself gated on X-310).
**Ruling:**
1. **P-206 MOVES from M2 (stretch) to M6** alongside P-605. PLAN.md tables updated
   by this ruling (M2 row removed; M6 gains it, non-gating stretch, deps:
   P-601 + shipped P-201 engine). AC unchanged: evaluation report in
   BENCHMARKS.md; swap proposal ONLY via a DECISIONS ruling. It can never threaten
   the M2 gate now.
2. **PAUL: do not claim P-206 during M2.** The QUEUE row (Paul's section — lane
   rule) stays where seeded; the M2 milestone header records DEFERRED→M6 (D-31)
   and the M3/M6 pre-seed block already shows it as non-gating. PLAN.md is the
   task source (AGENTS §0/§2) — PLAN is authoritative over the stale row text.
3. Flex note: if demucs.cpp SDR/RSS badly misses §0 targets at P-202, Paul files
   an X-task to pull P-206's EVAL (export-only, no ship) forward — Leto rules on
   the X-task; the default remains M6.
**Affects:** PLAN.md M2/M6 tables, QUEUE M2 header, P-206, P-605, M2/M6 gates.

---

## D-32 | 2026-11-22 UTC | Leto | RULED (M2 consolidation — L-201; confirms carry-overs, rules vendor split + weights source + Eigen)
**Context:** Dispatch asked for rulings labeled "D14" (tuning default), "D17"
(chunking), and confirmation of M0 carry-overs — those letters are taken (D-14
bootstrap exception; D-17 NanoPitch). Mapping: dispatch-D14 = **D-22, ALREADY
RULED** (2026-11-21); dispatch-D17 = **D-25, ALREADY RULED**. Confirmed here as
final for M2; no re-litigation.
**Ruling (consolidation):**
1. **Tuning default = D-22 CONFIRMED, FINAL:** estimate `tuning_cents` at import
   (P-207); grading offsets the REFERENCE (J-401 adds tuning_cents before
   deviation math) and the ribbon's note-name mapping adjusts; **stored
   audio/stems are NEVER resampled/retuned** (fidelity + artifact avoidance);
   retune happens transiently, in memory, ENGINE-SIDE, only for M3 transcription
   (P-308) when |tuning_cents| ≥ 10, times mapped back. UI indicator + user
   override = J-205. Matches the dispatch recommendation verbatim.
2. **Chunking = D-25 CONFIRMED, AUTHORIZED:** P-202 benchmarks Muskey's shipping
   recipe (4.5 s windows / 1 s overlap / crossfade) against our §8 5–10 s plan;
   decide by MEASURED SDR + RTF + RSS logged in BENCHMARKS.md, not preference.
   §8 text stands until the benchmark rules.
3. **M0 carry-overs CONFIRMED holding for M2:** D-2 (HF repo — EXECUTED via D-20,
   `thesagezm/pitchnotes-models` public, no token needed; weights URL swaps never
   change sha256), D-3 (bundle id `com.thesagezm.pitchnotes`, iOS 16.0,
   sideload-first), D-4 (JSON index v0 for M2 J-202; GRDB in M4), D-8 (44.1 kHz;
   voice stems MONO, INSTRUMENTAL STEREO), D-9 (always run two-stem; near-silent
   instrumental ⇒ `hasInstrumental=false`). No gaps found; progress/cancel
   callback shape is CONTRACT work → L-203 (v1.0 freeze), not a ruling.
4. **Vendor-intake split for P-201 (D-19.2 M1 precedent):** LETO performs the
   demucs.cpp vendor intake (license verification, pin, LICENSE + intake README +
   patches.log) — executing this session; PAUL's P-201 = C++17→Swift bridge
   (`Engine/Separation/DemucsEngine`), threading work, spike, benchmarks. Intake
   scope: upstream `src/**` + Eigen headers only; EXCLUDED (logged in
   patches.log): `cli-apps/` + `vendor/libnyquist` (CLI audio I/O — AVFoundation
   replaces it), `vendor/googletest` (tests), `vendor/demucs` (sevagh's Python
   conversion fork — Linux-side tooling, never compiled into the app).
   **Verified fact recorded: demucs.cpp `src/` (8,640 lines) contains ZERO OpenMP
   pragmas** — "OpenMP requirement" is Eigen's optional parallelism (absent
   `-fopenmp` it runs serial); the CLI multithreading already uses std::thread.
   P-201's port = add std::thread/GCD parallelism around Eigen ops + benchmark.
5. **Eigen = SHIP-SAFE (new license class, D-15 procedure):** header-only MPL-2.0
   verified at demucs.cpp's pinned submodule `dd8c71e62852b2fe429edb6682ac91fd1c578a26`
   (COPYING.README: "primarily MPL2"; some files BSD/MPL2-compatible). File-level
   copyleft binds only modified files; we vendor unmodified headers at the pin
   and keep LICENSE notices (licenses screen via intake). MPL-2.0 joins the
   ship-safe list for this and future intakes.
6. **WEIGHTS SOURCE for htdemucs fp16 ggml:** PRIMARY = convert from the OFFICIAL
   Meta .pth (host `https://dl.fbaipublicfiles.com/demucs/`, demucs/pretrained.py:20
   @e976d93e) using demucs.cpp's `convert-pth-to-ggml.py` at the pinned commit —
   authoritative provenance chain (D-26.1 precedent: convert from upstream
   ourselves). FALLBACK = pin `Retrobear/demucs.cpp` HF dataset
   `ggml-model-htdemucs-4s-f16.bin` (84 MB, MIT-tagged repo, linked from the
   demucs.cpp README itself) with the SHA256 trust anchor. Either path: mirror to
   `thesagezm/pitchnotes-models` via `scripts/models/hf_upload.sh` (D-20 flow —
   sha256 pinned at first verification, never changes), `Models/manifest.json`
   `license` field reads "MIT (Tier B per D-30: training-data risk recorded)",
   attribution lands in NOTICE + the J-204 licenses screen. Paul picks the path
   operationally; the trust requirements above are mandatory either way.
7. dettato "±35c → F1 0.81→0.96" remains VERIFICATION PENDING (human-reported;
   not M2-relevant — P-307/P-308 will measure our own number).
**Affects:** L-201, P-201..P-207, P-202 (D-25 execution), P-308/J-205/J-401 (D-22
execution), vendor/demucs.cpp intake, Models/manifest.json, J-204, X-310.

---

## D-29 | 2026-11-22 UTC | Leto | RULED (executes X-014; amends D-13)
**Context:** X-013 forensics (paul, 2026-11-22T04:45Z): the ORT mirror's ObjC
element-type table (`kElementTypeInfos`, ort_enums.mm) lacks `double`, so SwiftF0's
`pitch` output (tensor(double)) throws "unsupported tensor element type" (NSError
Code=9) at session.run. Repo forensics prove the mirror is BYTE-IDENTICAL to the
pre-pull upstream (fork-wave diff = zero) — the gap is upstream's own, faithfully
preserved by the re-host; not a mirror defect. SwiftF0 model I/O verified via
Python: inputs audio tensor(float) [1,samples] + fmin/fmax tensor(float) [];
outputs pitch tensor(double) [1,frames] + confidence tensor(float).
**Ruling:**
1. **X-014 EXECUTED by Leto (mirror lane):** thesagezm/onnxruntime-swift-package-manager
   main @837832e adds `ORTTensorElementDataTypeDouble` (ort_enums.h, appended LAST —
   implicit enum values stable) + the kElementTypeInfos row
   `{ORTTensorElementDataTypeDouble, ONNX_TENSOR_ELEMENT_DATA_TYPE_DOUBLE,
   sizeof(double)}` (ort_enums.mm) — upstream-faithful 1-line-equivalent fix,
   matching microsoft/onnxruntime's own objectivec wrapper (which supports Double).
2. **Tag 1.24.2 re-pointed 7dbd851 → 837832e** per the D-18.2 re-host precedent
   (same version, new rev): pod archives BYTE-IDENTICAL (untouched — the C core
   binaries are unaffected); only the objectivec wrapper source changes (it builds
   from source). project.yml pin unchanged (tag 1.24.2); **D-13's recorded rev is
   now 837832e** (was b7fb7f7 → 7dbd851 → 837832e). No Package.swift bump needed
   anywhere — Paul's planned 1-line `.exact()` bump is a NO-OP (do nothing).
3. **Verified end-to-end (leto run 44989794347 ALL 8 GREEN; main re-proofs
   44990383509/44992437628):** all 4 swiftf0 real-model tests pass — ±20c steady
   tone, silence gate, streaming==batch parity, 44.1k resample — executing the
   double path through the fixed table.
**Affects:** D-13/D-18.2, X-014 (CLOSED), Engine/PitchORT, project.yml comment,
X-013 closure.

---

## D-27 | 2026-11-21 UTC | Leto | RULED (human-confirmed)
**Context:** GitHub Actions quota wall: the free plan's 2,000 included minutes/month are
shared by all private repos on the account and bill macOS runners at 10×; pitchnotes-ios
(~40 runs) + speechnotes-ios (~71 runs) since Nov 1 exhausted them, so all 7 jobs fail at
0 s with the misleading "recent account payments have failed" boilerplate (no card on
file, nothing owed — verified via check-run annotations + run billing data). Jess filed
X-007 PROPOSED (CI minute diet) @c6aeb59. The human ruled: "solve this — I don't mind
public repo."
**Ruling:**
1. **`pitchnotes-ios` is now PUBLIC** (flipped via API 2026-11-21 by Leto on the human's
   explicit instruction). This SUPERSEDES the L-001 "private" call. Consequences: Actions
   minutes free/unlimited (quota wall gone — proven: run 44881046959@cf9561e ALL 7 JOBS
   GREEN incl. the D-2 HF-model download verification steps); source visible (no secrets
   in git — HF token lives only in the human's ~/.bashrc, never committed; weights stay
   in HF, never git).
2. **Branch protection on `main` ENABLED** (possible on public repos — resolves the L-001
   BLOCKED(human) residue): force-push and deletions blocked, admins not enforced,
   NO required status checks — deliberate: our merge model is direct green-verified
   pushes (milestone merges), and required-check protection would deadlock that flow.
   Procedural rails (AGENTS §3/§11) + this soft protection now both apply.
3. **X-007 (Jess, quota diet) SUPERSEDED by this ruling** — moot under free unlimited
   minutes; macOS runners STAY (they validate the Apple toolchain). If the repo ever
   goes private again, re-propose the diet.
4. **X-007 (Paul's duplicate filing — build.yml YAML line-148 colon fix) ALREADY
   RESOLVED** by f5d2a96 (on main since 953e105). Paul's red pushes were pre-rebase
   artifacts; his rebase onto current origin/main resolves his branch CI. ID collision
   noted: renumber any FUTURE quota-related proposal (not needed — superseded).
5. **X-008 (Paul, PitchORT wiring) ACCEPTED — executes at L-103 gate time**, one commit
   immediately after the paul→main merge and BEFORE tagging m1: (a) project.yml packages
   += `PitchORT: {path: Engine/PitchORT}`; (b) app target deps += package PitchORT
   (static); (c) logic-tests job += `cd Engine/PitchORT && swift test` after the swiftf0
   download step (model cache warm; XCTSkip-safe locally); (d) spike venvs += onnxruntime
   and, at the same commit, L-101 flips the real-spike env (`PITCHNOTES_SPIKE_REAL:
   required`) and removes continue-on-error. Rationale for gate-time execution: PitchORT
   exists only on paul's branch — landing (a)/(b) on main earlier would break
   xcodegen/build-ipa.
6. **speechnotes-ios flag (human's other private repo, same shared quota):** it will keep
   draining until reset unless made public or dieted. Human's call; not this repo's lane.
**Affects:** L-001 residue, X-007 (both), X-008, L-101/L-103 sequence, QUEUE BLOCKED,
RESEARCH none.---

## D-20 | 2026-11-21 UTC | Leto | RULED (executes D-2)
**Context:** The human authorized Leto to create the HF model repo ("you can create the
repo: when the HF repo lands, swap URLs only — SHAs must not change"). No HF credential
existed in the environment; the human created a fine-grained Write token and made it
available via `~/.bashrc` (`HF_TOKEN`).
**Ruling:**
1. **D-2 is EXECUTED.** `thesagezm/pitchnotes-models` created **public** (id
   `6b013fbf71c703296dc90e79`, 2026-11-21). Uploaded via `scripts/models/hf_upload.sh`
   (runbook committed @4c23177, fixed @05af094) and verified **byte-identical**:
   `swiftf0/model.onnx` (135090 B, sha256 6385e8c2…b0a22), `silero-vad/silero_vad.onnx`
   (2327524 B, sha256 1a153a22…88e3), `test-blob/test-blob.bin` (1024 B, sha256
   785b0751…c26c9) — each re-downloaded from HF and hashed back to the manifest values.
2. **`Models/manifest.json` URLs swapped to the HF re-hosts @543cc4f; `sha256`/`size`
   fields UNCHANGED** (byte-identity is the trust anchor). `http-probe` retained as the
   independent generic network check; the CI `file://` test-blob override is retained to
   exercise the override path. Local download+verify proven for all three entries; CI
   proves it on the next run.
3. Public repo ⇒ CI and devices download WITHOUT a token. Future model uploads (M2+)
   use `hf_upload.sh`; URL swaps never change sha256.
**Affects:** D-2, D-19.4, `Models/manifest.json`, `scripts/models/hf_upload.sh`,
L-005/L-101 follow-ups, all future model tasks.

## D-21 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D13"; M3 note engine)
**Context:** RESEARCH Addendum A (dettato). The transcriber's DCS choral row (onset
55.9/frame 82.0/offset 44.4 vs MuScriptor 14.4/80.7/11.5) dwarfs the polyphonic-note
status quo; code+weights Apache-2.0, transcriber/evidence training data commercially
clean. But it is a 15.3M-param PyTorch model with no ONNX export; CPU cost on A14
unknown; scores are PART-AGNOSTIC and author-self-reported (reproducible via
`kobimusic/dettato-benchmark`).
**Ruling:** dettato transcriber becomes a CANDIDATE to replace `basicpitch.cpp` as the
M3 primary note engine.
1. **Benchmark head-to-head** (P-307): dettato port vs basicpitch.cpp on Dagstuhl
   ChoirSet / CSD + synthetic SATB + local real SDA songs; parity-tested per D-24.
2. **Adoption threshold: A14 import RTF ≤ ~3× song length** → dettato PRIMARY; else
   basicpitch.cpp stays the fast path and dettato ships as an OPTIONAL quality-mode
   download (user-selectable, P-604 pattern). Levers to hit the threshold:
   transcriber-only (no grouper), fp16, hop 2 s → 4 s.
3. **NEVER ship grouper or drums weights** (NC training data: MUSDB18/IRMAS — Addendum
   A.1; confirmed verbatim on the grouper card). Grouper ARCHITECTURE + distinct-tracks
   decode heuristics MAY be reimplemented and retrained on our clean synthetic SATB
   (X-301) — the algorithm is not encumbered, the weights are.
4. Evidence-repairer weights are clean (verified) but optional — see P-309 (gated on
   X-310 completing the license bundle).
5. Any dettato-derived port/weights carry the Apache-2.0 NOTICE attribution (D-26).
**Affects:** P-301/P-303/P-306/P-307/P-308/P-309, X-301/X-310, M3 gate, AGENTS §9 (D-26),
RESEARCH Addendum A.1.

## D-22 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D14" + insight C; tuning reference)
**Context:** Grading assumes A440 equal temperament. Old SDA recordings often sit
systematically sharp/flat (tape, varispeed, group tuning by ear) — a singer reproducing
the RECORDING faithfully would be marked ~tens-of-cents off on every note. Invisible,
systematic grading failure. dettato already solves the detection side (`retune.py`,
`MIN_CENTS = 10.0`, estimate ±50c via circular mean of refined spectral maxima).
**Ruling:** ADOPT.
1. **Estimate `tuning_cents` at IMPORT (M2, P-207)** — same estimator family as dettato
   (circular-mean of spectral-peak deviations, ±50c clamp), stored in `song.json`
   (CONTRACTS v0.1.1, optional now / required at the v1.0 freeze per L-203 pre-staging).
   Default 0 when the estimate is weak (low salience or <10c).
2. **Default behavior = OFFSET THE REFERENCE, never mutate stored audio.** Grading adds
   `tuning_cents` to the reference pitch before deviation math (J-401); the UI shows an
   indicator ("this recording is +32c sharp — reference adjusted") with a user override
   (J-205). Audio/stems stay byte-true — no resample of the user's library.
3. **Transcription consumes it as an ENGINE-SIDE retune** (P-308, dettato approach):
   when |tuning_cents| ≥ 10, retune IN MEMORY before transcription and map times back —
   never touching the stored files.
4. Live ribbon unaffected in M1 (mic path is relative to the selected part's reference;
   tuning_cents enters at grading, M4).
**Affects:** P-207/P-308/J-205/J-401, CONTRACTS v0.1.1 + v1.0 pre-stage (L-203),
RESEARCH Addendum A.3.

## D-23 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D15"; M6 CoreML strategy)
**Context:** Muskey's shipping Swift port found Core ML runs dettato's GRUs far slower
than Accelerate, and ships the transcriber as FOUR models cut at the three GRUs with
Accelerate between them (Addendum A.2.1).
**Ruling:** ADOPT for the M6 CoreML phase: split the graph at GRUs — conv/attention
blocks on CoreML (ANE), GRUs via Accelerate/BNNS. **IMPORTANT NUANCE recorded
explicitly: this is CoreML-SPECIFIC. ONNX Runtime's CPU GRU is fine, so the M1–M5 CPU
path stays a SINGLE ONNX graph** (D-13: no second runtime; CoreML EP remains a later
acceleration on the same models). P-601's AC amended accordingly.
**Affects:** P-601, M6 gate, D-13, RESEARCH Addendum A.2.

## D-24 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D16"; spike methodology)
**Context:** Muskey's `--dettato-check DIR` pattern: port-vs-Python numerical PARITY
against saved reference tensors — strictly stronger than our current shape/range spike
assertions.
**Ruling:** ADOPT. Spike harness gains numerical-parity assertions (Python reference
tensors vs Swift/ORT outputs, tolerance-based) — effective M2 via P-208. **M1 exports
(SwiftF0/silero) should CAPTURE reference tensors NOW** (cheap, avoids rework): the
non-gating ask to Paul folded into P-101/P-103 or deferred to P-208 — never blocking
the M1 merge.
**Affects:** P-208, Tests/Spikes harness, P-101/P-103 note, CONTRACTS v0.1.1 (C-7).

## D-25 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D17"; M2 chunking)
**Context:** Muskey ships separation in 4.5 s windows / 1 s overlap / crossfade; our M2
plan says 5–10 s windows (§8).
**Ruling:** Benchmark BOTH at P-202 (measured SDR + RTF + RSS on the CI runner, logged
in BENCHMARKS.md); pick by measurement, not preference. The §8 5–10 s text stays until
the benchmark rules.
**Affects:** P-202 AC (amended), Docs/BENCHMARKS.md, RESEARCH Addendum A.2.3.

## D-26 | 2026-11-21 UTC | Leto | RULED (adopted from amendment proposal "D18"; sourcing boundary + AGENTS §9 amendment)
**Context:** Muskey is an excellent engineering reference with a toxic-for-us license
stack; dettato's license requires NOTICE attribution; two third-party checkpoints are
unverified.
**Ruling:**
1. **Muskey = STUDY-ONLY, forever:** never link or copy code; never hotlink
   lowtechguys.com models; convert from upstream weights ourselves. Techniques
   reimplemented AGPL-clean (ideas only, per AGENTS §9 study-only discipline).
2. **Apache-2.0 NOTICE obligation:** any dettato-derived port or weights MUST carry the
   upstream NOTICE text ("Dettato, Copyright 2026 KobiMusic. This product includes
   software and model weights developed by KobiMusic.") in our repo NOTICE file and the
   in-app licenses screen (J-204 reads vendor/ + NOTICE).
3. **Verify-before-use additions:** dettato-evidence model card terms (now verified
   clean — see X-310 residual), BS-Roformer-SW checkpoint, MVSep 53-stem checkpoint.
4. **AGENTS.md §9 amendment (via this ruling, per AGENTS' change rule):** ship-safe list
   += dettato transcriber (Apache-2.0, clean training data) with the NOTICE note;
   verify-before-use += dettato-evidence (verification largely done — record verdict),
   BS-Roformer-SW, MVSep 53-stem; study-only += FuzzyIdeas/Muskey (AGPL + static
   GPL/Essentia deps); NC list += dettato-grouper and dettato-drums weights
   (MUSDB18/IRMAS). File map: Docs/RESEARCH.md owner = Leto. Edits committed separately.
**Affects:** AGENTS.md §9/§12, P-309/P-605, X-310, NOTICE file (M6), J-204 licenses screen.

## X-310 | 2026-11-21 UTC | Leto | OPEN (Leto owns) — UPDATED 2026-11-22: (c)+(d) RULED
**Question:** LICENSE VERIFICATION BUNDLE (verify-before-use, per D-15/D-26): (a) confirm
dettato transcriber + evidence Apache-2.0 + exact NOTICE text — **transcriber DONE
(verified 2026-11-21), evidence DONE (card verified: Apache-2.0, synthetic-only training)
— residual: the ~20 "soundfont babies" soundfonts' file licenses**; (b) confirm grouper
NC terms — **DONE (MUSDB18 academic/CC BY-NC-SA + IRMAS CC BY-NC-SA 3.0 confirmed verbatim;
weights NEVER ship)**; (c) BS-Roformer-SW checkpoint license — **RULED 2026-11-22 (below)**;
(d) MVSep 53-stem checkpoint license — **RULED 2026-11-22 (below)**; (e) drums NC —
**DONE (README confirms)**. Record each verdict here.
**2026-11-22 verdicts (Leto, primary sources, D-30 tier lens):**
- **(c) BS-Roformer-SW = TIER C (REFUSE) as of today.** HF mirrors
  (FractalSurfer/BS-RoFormer-SW-6stem — byte-for-byte mirror of
  enerjazzer/BS-ROFO-SW-Fixed) carry license tag "unknown" with the card stating
  verbatim: "Upstream declares no license (license: unknown). This mirror grants no
  additional rights." Original author jarredou's HF account is DELETED; no
  authoritative license statement exists anywhere in the chain; training data
  undocumented. P-605's BS-RoFormer-SW path CANNOT ship. Re-classification path: only
  if an authoritative author statement (surfacing author or rights holder) grants an
  explicit permissive license → then Tier B at best (training data still undocumented).
  P-605's live path: windowed-roformer (Smule MIT — weight-availability/license
  verified when P-605 opens) and/or demucs.cpp Tier B baseline.
- **(d) MVSep Mega 53-stem (ZFTurbo MSST) = TIER C (REFUSE) as of today.** MSST CODE
  repo is MIT (verified) — but that covers CODE; the 53-stem CHECKPOINT carries NO
  author license declaration (canonical repo shares checkpoints via releases/issues
  "with no license terms attached"; docs/pretrained_models.md has no license column).
  Third-party mirrors (e.g. Audante int8) tag MIT "as the source" while stating
  "All rights to the model remain with its authors" — derivative tags, not
  authoritative. Training data undocumented. Re-classification path: an explicit
  license statement by ZFTurbo (active, contactable) in the repo/release → Tier B at
  best (training data still undocumented). Muskey's MVSep-53-stem woodwind route
  (RESEARCH A.2.2) is unusable for us.
- **Residual (a) soundfont-babies file licenses: still PENDING** — gates X-301 (M3
  prep) and P-309/P-605 indirectly; not an M2 gate item.
**Affects:** D-21.4, D-30 (tier lens), P-309, P-605, M6, X-301.

## X-311 | 2026-11-21 UTC | Leto | OPEN (Paul owns; M3 prep, NON-GATING)
**Question:** Read dettato's published "soundfont babies" soundfont-morphing technique
(kobi.music/research/making-soundfont-babies) and the `kobimusic/dettato-benchmark` HF
dataset; apply both to X-301 synthetic SATB generation and to our M3 evaluation harness
(per-set mir_eval reporting). No integration before X-310 soundfont verdicts.
**Affects:** X-301, P-106/P-306, X-310(a-residual).

---

## D-19 | 2026-11-21 UTC | Leto | RULED (executes D-7/D-17; closes M0 X-task residue)
**Context:** M1 open. The session plan orders three Leto actions before lane work:
(a) execute D-17 — independently verify the `sevagh/pitch-detection` license (do not
trust the dossier), perform the vendor intake per L-008, and resolve the spike-job
naming; (b) close the leftover M0 X-task accounting (part presets, MockEngine
scenario surface, logic-tests wiring, portable Foundation-only test package, HF repo
status); (c) ratify CONTRACTS v0.1 early so P-105 is unblocked (separate commit, L-102).
**Ruling:**
1. **`sevagh/pitch-detection` LICENSE VERIFIED by Leto, independent of the dossier:**
   upstream `LICENSE` read verbatim at pinned tag **v2023.12 = `faa04bb262476bdc0490f4bb3ffd7c6cdeeb3052`**
   — standard MIT text (© 2018 Sevag Hanssian), no non-standard terms. SHIP-SAFE.
2. **VENDOR INTAKE COMPLETE per L-008** (@47410e6): `vendor/pitch-detection/` —
   LICENSE verbatim, intake-record README, patches.log, and a SUBSET of upstream:
   `include/pitch_detection.h` + `src/{mpm,yin,autocorrelation,parabolic_interpolation}.cpp`
   (deterministic MPM/YIN only). Two deliberate exclusions, logged in patches.log:
   (a) the mlpack-backed probabilistic HMM variants (`pmpm`/`pyin`/`hmm.cpp`) —
   mlpack is Apache-2.0 (permissive) but a huge dependency we do not need; re-intake
   + new ruling required before any probabilistic use; (b) upstream FFTS hard
   dependency replaced by a PitchNotes-local C-ABI seam (`include/pd_fft.h` +
   `src/pd_fft_backend.cpp`) backed by **kissfft v131 (`0bfa4d5…`, BSD-3-Clause —
   per-file SPDX headers verified)** vendored under `third_party/kissfft/`. FFTS
   itself was ALSO verified BSD-3-Clause (upstream COPYRIGHT read at HEAD `b22d839`)
   but is NOT vendored — the seam keeps the third-party surface minimal and lets
   P-102 bind vDSP/Accelerate on iOS later. Intake verification: **13/13 checks**
   (mpm/yin recover integer-period sines < 0.01 Hz, E2 82.4 Hz + 440 Hz on the
   complex path, silence → −1, float+double, allocation reuse; `kiss_fftri`
   natural-order output probed vs a complex-IDFT reference, rms 2.5e-05). The
   upstream CIRCULAR-autocorrelation leakage artifact (non-integer periods bias
   the estimate) is documented in the intake README as an engineering note for
   P-102 — it is upstream-faithful behavior, not an intake defect.
3. **SPIKE JOB RENAME: `nanopitch-spike` → `ribbon-spike`.** Rationale: D-17 bans
   NanoPitch pretrained weights (GTSinger NC data); the M1 gate spike now tests the
   D-17 ribbon default (vendored MPM/YIN), so the frozen name would misreport WHAT
   was tested at the merge gate. Leto updates `.github/workflows/build.yml`,
   PLAN.md (M1 CI jobs + gate + P-102 row context via this ruling), AGENTS.md §6 job
   list, and the QUEUE M1 gate text. P-102's deliverable is unchanged (D-17
   fallback-becomes-default ribbon); its spike reference is `ribbon-spike`. The
   ribbon-spike job runs the P-002 mock harness until Paul's P-102 delivers the
   real C++ runner (compiled vendored MPM/YIN against the synthetic fixtures). If a
   clean NanoPitch retrain ever lands (D-17.2), it gets its OWN future job
   (`nanopitch-retrain-spike`) — never the ribbon name.
4. **M0 X-task residue, ruled:**
   - **Part range presets (X-001)** → ratified into CONTRACTS **v0.1** as C-6.1
     (verbatim UX.md §3.6 table, calibratable per UX §3.6 calibration spec).
     Ratified in the L-102 commit of this session; UX §3.6 remains the
     human-facing spec, CONTRACTS C-6.1 the single interface source of truth.
   - **MockEngine scenario surface** → remained STRUCK by D-16.4 (P-001
     `MockScenario` init parameter satisfies it; no frozen surface).
   - **logic-tests wiring to the real test targets** → DONE (D-16.5 wired
     EngineCore into logic-tests at L-009; Jess's X-006 swap adds her
     `Tests/Logic` package dependency on her branch).
   - **Portable Foundation-only test package** → SATISFIED by `EngineCore`
     (Engine/ SPM package is Foundation-only, compiles + tests green on Linux
     swift 6.0.3 and the macOS CI runner). No separate package; no action.
   - **HF repo (D-2)** → still BLOCKED(human). INTERIM RULE for L-101/M1:
     `Models/manifest.json` gains real-model entries pinned to UPSTREAM public
     URLs + Leto-verified SHA256 (swiftf0 from `aaatmy/swift-f0-onnx`, silero-vad
     from the official snakers4 release) so CI exercises the REAL
     download→verify→spike path before the HF repo exists; when the human creates
     `thesagezm/pitchnotes-models`, the URL fields swap to HF re-hosts (SHA256
     values MUST NOT change — byte-identity is the trust anchor). Human
     re-escalated in LOG; M1 does not stall on this.
5. **P-102 AC note:** the ribbon RTF target (< 0.1 native) and spike expectations
   apply to the vendored MPM/YIN path; RTF/RSS numbers logged in
   Docs/BENCHMARKS.md per the honesty rule.
**Affects:** `vendor/pitch-detection/**`, P-102, P-105, L-101, L-102, L-103,
`.github/workflows/build.yml`, `Models/manifest.json`, PLAN.md M1, AGENTS.md §6,
CONTRACTS v0.1, X-001, D-7/D-17/D-15.

## D-18 | 2026-11-21 UTC | Leto | RULED
**Context:** L-009 M0 gate wrap-up. Sub-rulings made while completing the merge.
**Ruling:**
1. **L-009 wrap-up commits on `main` are sanctioned** as part of the milestone-merge
   process (scoped D-14 exception): gate-completion edits (rulings, CONTRACTS v0.0.1,
   .gitignore, X-003 wiring, M1 seed, tag LOG) are executed by Leto on `main` during
   L-009 and logged here. Routine lane work still NEVER touches `main` directly.
2. **ORT mirror re-host RATIFIED (amends D-13).** Microsoft's takedown killed
   download.onnxruntime.ai (parked domain, invalid TLS — root cause of Jess's 2× red
   build-ipa, runs 44848300515/44848572134). Per the HUMAN's instruction, Jess
   re-hosted the pod archives as release `1.24.2-binaries` on
   `thesagezm/onnxruntime-swift-package-manager` and re-pointed tag 1.24.2
   (b7fb7f7 → **7dbd851**). Trust evidence: SHA256 of both zips matches the
   pre-takedown manifest exactly (onnxruntime-c `f7100a99…00b54`, 52,138,597 B;
   extensions `346522d1…6b5`, 19,359,053 B) — byte-identity to genuine Microsoft
   artifacts regardless of re-host path. `project.yml` unchanged (same URL/tag). D-13
   recorded rev is now 7dbd851. Note for the human: speechnotes-ios pins the same
   mirror and will hit the same wall at its next session — apply the same fix.
3. **Paul's OPEN filings renumbered (ID collision with Jess's struck X-002/X-003):**
   his "X-002" (NanoPitch provenance) → **X-004**, ruled in D-17; his "X-003"
   (jaCappella MRDLA/XUMX + SepACap memo) → **X-005, consolidated into PLAN X-302**
   with EARLY START allowed (non-gating; research-only until a DECISIONS verdict;
   verdict due before any M3 per-singer integration).
4. **CONTRACTS C-1 clarification adopted as v0.0.1 (doc-only, no raw-value change):**
   numeric `sortOrder` is the canonical UI/display ordering; the prose "bass <
   baritone < …" is VOICE RANK (lowest→highest singable) = descending sortOrder among
   the seven singable voices; P-303's no-crossing constraint uses voice rank. Paul's
   engine implements the switch verbatim; tests cover both readings (his LOG 00:43Z).
5. **P-002 AC completion wiring:** the five frozen spike-stub jobs now invoke
   `python3 Tests/Spikes/run_spike.py --spike <name>` (mock model, no weights) —
   P-002's "runs on CI" AC completes with the wrap-up run. `continue-on-error` stays
   until L-101 makes the real-model spikes blocking at M1.
6. **Device Demo M0 (human, 2026-11-21):** owner reports the sideloaded IPA **installs
   and the app UI boots** on the iPhone 12 Pro Max. Logged as partial demo evidence;
   full UX.md §10 checklist (5-tab inventory, airplane-mode relaunch, inspector) may
   be completed at leisure.
**Affects:** D-13, D-17, X-004/X-005/X-302, CONTRACTS v0.0.1, project.yml, build.yml,
.gitignore, P-002, QUEUE, m0 tag.

## D-17 | 2026-11-21 UTC | Leto | RULED (extends D-7; resolves X-004)
**Context:** Paul's provenance research (P-003): NanoPitch's PRE-TRAINED weights were
trained on GTSinger (CC BY-NC-SA) and FSDNoisy18k — NC-licensed training data. AGENTS
§9 / D-15 ban NC data from commercial weights, so even a permissive CODE license
cannot make the shipped pretrained weights safe.
**Ruling:** Adopted as the M1 plan of record:
1. **v1 DEFAULT causal ribbon = `sevagh/pitch-detection` (MIT, pure-DSP MPM/YIN,
   zero-lag, no training data).** P-102's fallback becomes the default deliverable.
2. **NanoPitch integration is blocked** until BOTH: (a) code LICENSE verified
   ship-safe (D-7), AND (b) weights provenance clean — either a clean retrain on
   permissive data (the small-model retrain in P-102, contingent on verifying the
   license of `smulelabs/NanoPitch-PreExtract` first) or an explicit human ruling.
   GTSinger-trained weights are NEVER shipped (§9/D-15).
3. SwiftF0 (MIT, no encumbered data) remains the grading-grade pitch source
   (P-101/P-105) — unaffected.
4. P-102's AC is amended accordingly: verdict-first, fallback-first.
**Affects:** P-102, P-105, M1 gate, D-7, X-004, Docs/ENGINE.md.

## D-16 | 2026-11-21 UTC | Leto | RULED
**Context:** Jess (J-001/J-002/J-004 REVIEW) reported a CI reachability gap: `build.yml`
exists only on `leto`, so pushes to `paul`/`jess` trigger nothing (workflow file must
exist on the pushed ref) and `workflow_dispatch --ref <branch>` is refused (file must
exist on the default branch). Result: J-001's AC ("app boots to tabs in CI build") is
unsatisfiable until M0 close — a self-blocking gate. Jess requested an early
`leto→main` merge; P-001 (paul) is DONE and blocked on the same gap for its CI run.
**Ruling:**
1. **CI bring-up merge:** Leto merges `leto→main` NOW. Scope is strictly Leto-owned
   infrastructure (project.yml, .github, Tests/Logic package skeleton, Models/,
   scripts/, vendor/, CONTRACTS, governance docs) — NO paul/jess lane content. This is
   NOT the M0 gate: L-009 still merges `paul`/`jess`, reviews the gate, and tags `m0`.
2. **Merge-announcement sync:** all agents rebase onto `origin/main` immediately
   (AGENTS §3). Thereafter their pushes trigger branch CI, and
   `gh workflow run build.yml --ref <branch>` works. Post-rebase, Jess's 53 logic
   tests and shell build get their first CI evidence.
3. **X-001 (part range presets) → ROUTED TO L-102 (contract v0.1, M1):** accepted as
   an ADDITIVE C-1 block; `Docs/UX.md §3.6` (Jess) is the interim source of truth —
   J-101 may implement against it before L-102 ratifies the same table into
   CONTRACTS. Engine-side calibratable consumption is P-105's deliverable.
4. **X-002 STRUCK:** satisfied by P-001's `MockScenario` (exact proposed set as init
   parameter; no frozen surface touched). No contract change.
5. **X-003 (EngineCore wiring) ACCEPTED, executes at L-009 by Leto:** after `paul→main`
   lands `Engine/`, project.yml gains `EngineCore: {path: Engine}` + app-target dep
   (product `EngineCore`), and the `logic-tests` job gains `cd Engine && swift test`
   (Paul's 45 tests move from local-Linux to CI). Jess applies her `Tests/Logic`
   Package.swift edit + swap sequence (delete PreviewStub/**, consume MockEngine, zero
   view changes) on HER branch post-merge — `Engine/` resolves for her only then.
6. **SmokeTests.swift deletion RE-ROUTED to Jess:** after this merge/rebase the file
   exists in her tree (Tests/Logic is her lane) — she deletes it with her suite in
   place; no Leto merge step. (Placeholder deletion by leto first would leave the
   package with zero test sources and fail CI.)
**Affects:** `.github/workflows/build.yml`, `project.yml`, QUEUE, L-009 checklist,
J-001/J-002/J-004 REVIEW evidence, P-002 CI, X-001/X-002/X-003.

## D-15 | 2026-11-20 UTC | Leto | RULED
**Context:** L-007 license audit baseline (AGENTS §9). The AC requires zero
unknown-license dependencies in `project.yml`/`vendor/`.
**Ruling:** Baseline recorded as follows.
- **SHIP-SAFE (MIT/Apache/BSD/Zlib) — may be vendored/linked:** SwiftF0, demucs.cpp,
  basicpitch.cpp, windowed-roformer, MSST, python-audio-separator (prep tooling only,
  never on device), spotify/basic-pitch, CREPE, silero-vad, signalsmith-stretch,
  TinySoundFont, tonaljs, VexFlow, OSMD, mir_eval, museval, libfmp, partitura,
  pyroomacoustics, pedalboard, ONNX Runtime (+ our SPM mirror of it, MIT).
- **STUDY-ONLY — never linked/shipped (copyleft):** Nightingale, Performous, USDX,
  Vocaluxe, UltraStar Play, aubio (GPL), essentia (AGPL), TarsosDSP (GPL), PESTO
  (LGPL), Verovio (LGPL), FluidSynth (LGPL), Rubber Band (GPL), GNU Solfege (GPL).
  Reimplement ideas, never copy code; static linking makes LGPL especially dangerous
  for our IPA.
- **VERIFY-BEFORE-USE (no integration until verdict recorded here):** NanoPitch
  LICENSE → P-102 (fallback: sevagh/pitch-detection MPM/YIN, MIT); soundfont →
  L-501 (D-6); RMVPE/FCPE weights → X-601; jaCappella models, UVR/MDX community
  checkpoints, SepACap → M3+ X-tasks before any use. Unknown license = not shipped.
- **TRAINING DATA:** GTSinger (CC BY-NC-SA) and M4Singer (CC BY-NC) are BANNED from
  commercial weight training. Commercial-safe path = synthetic SATB (PD hymn MIDI +
  permissive voicebanks + church IRs) + CC-BY corpora (VocalSet, SingStyle111) + PD
  hymn scores. User audio is processed locally; stems never redistributed.
- **AUDIT RESULT (M0):** `project.yml` deps = ONNX Runtime mirror (MIT, D-13) +
  PitchLogic (in-house). `vendor/` empty at M0 (intake process = L-008). **Zero
  unknown-license dependencies.** New deps enter ONLY via a queue task with
  {url, license, purpose, ship/study verdict} + a Leto ruling here.
**Affects:** AGENTS §9, `project.yml`, `vendor/**`, P-102, L-501, X-601, X-301/X-302.

## D-14 | 2026-11-20 UTC | Leto | RULED
**Context:** AGENTS §3/§11 forbid direct commits to `main`, but L-001/L-002 (repo init +
governance seeding) need a first push to create the repo baseline; no milestone merge
exists yet to rebase onto.
**Ruling:** Bootstrap exception — Leto commits governance/scaffold files (AGENTS.md,
PLAN.md, Docs/RESEARCH.md, README, .gitignore, QUEUE/DECISIONS/CONTRACTS seeds)
directly to `main` during L-001/L-002 ONLY. After L-002, all Leto work happens on the
`leto` branch; `main` receives writes only via milestone merges (L-009 and successors).
`main` branch protection is BLOCKED(human) (GitHub Pro required for private repos);
procedural rails (AGENTS §3/§11) govern until the human enables protection.
**Affects:** L-001, L-002, L-009, `main`, `.github/**`.

## D-13 | 2026-11-20 UTC | Leto | RULED
**Context:** AGENTS §6 pins inference to the ONNX Runtime SPM mirror.
**Ruling:** Confirmed: ONNX Runtime = `thesagezm/onnxruntime-swift-package-manager`
tag **1.24.2** (rev b7fb7f7), the sole inference runtime for all milestones. CPU-first;
CoreML EP is a later phase (M6) on the SAME ONNX models. Any version bump or second
runtime requires a new DECISIONS ruling by Leto (AGENTS §11).
**Affects:** `project.yml`, `Engine/**`, all P-tasks.

## D-12 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D12)
**Context:** PLAN.md end matter, question: assignment confidence thresholds + score
requirement.
**Ruling:** Part-assignment confidence thresholds are tuned on synthetic fixtures;
score-informed alignment (MusicXML/DTW) is an OPTIONAL accuracy boost — never required
for grading. Grading must work on heuristic NoteTracks alone.
**Affects:** P-303, P-304, J-401, L-303, CONTRACTS C-5.

## D-11 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D11)
**Context:** PLAN.md end matter, question: beat estimator + content policy.
**Ruling:** Beat/tempo estimation = simple Swift spectral-flux/autocorrelation (avoid
GPL madmom; any candidate third party needs license verification first). BarbershopTags
= LINK-OUT unless license verified for intake. Content = PD / CC-BY / in-house only;
no copyrighted hymnal scans in git.
**Affects:** P-503, J-505, L-501, `Resources/Content/**`.

## D-10 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D10)
**Context:** PLAN.md end matter, question: MusicXML parsing.
**Ruling:** Minimal Swift MusicXML parser (note events only: pitches, durations,
part voice mapping, time/key signature). No external XML dependency beyond Foundation;
full markup ignored.
**Affects:** P-304, J-304, CONTRACTS C-2 (`score.musicxml`).

## D-9 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D9)
**Context:** PLAN.md end matter, question: instrumental detection for acapella uploads.
**Ruling:** Always run two-stem separation (vocals/instrumental). If the instrumental
stem is near-silent, set manifest flag `hasInstrumental=false` (pure acapella path:
mixer hides the instrumental lane, no wasted UI state).
**Affects:** P-205, J-203, CONTRACTS C-2 (`song.json`).

## D-8 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D8)
**Context:** PLAN.md end matter, question: stem sample rate / channel policy.
**Ruling:** All stems rendered at 44.1 kHz. Voice stems MONO; instrumental stem STEREO
(storage budget §8: ~5–6 MB/min/stem ALAC).
**Affects:** CONTRACTS C-2, P-203, P-204, J-203.

## D-7 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D7)
**Context:** NanoPitch (smulelabs) LICENSE file is unverified; verify-before-use per §9.
**Ruling:** NanoPitch license is verified at P-102 BEFORE any integration. Fallback if
ship-unsafe or training stalls: vendor `sevagh/pitch-detection` (MIT) MPM/YIN as the
zero-lag ribbon source. Verdict recorded in DECISIONS at P-102 REVIEW.
**Affects:** P-102, M1 gate, R3.

## D-6 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D6)
**Context:** Soundfont needed for reference synth (P-501); candidates unverified.
**Ruling:** Renderer = TinySoundFont (MIT, confirmed). Soundfont decided at L-501
verify-before-use among FluidR3 GM / GeneralUser GS / CC0 alternative; verdict recorded
in DECISIONS before M5 open. Soundfont file lives in HF repo, never git.
**Affects:** P-501, L-501, M5 gate.

## D-5 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D5)
**Context:** Theory engine implementation choice.
**Ruling:** Theory core = PURE SWIFT from M5 (pitch-class sets, Krumhansl-Schmuckler
key finding, meter). tonal.js via JavaScriptCore (MIT) is an optional later accelerator,
not a dependency.
**Affects:** J-501, J-503, L-501.

## D-4 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D4)
**Context:** Persistence strategy.
**Ruling:** Library persistence = JSON index in M2 (J-202); session history = GRDB (MIT)
in M4 (J-404). No other persistence layers without a Leto ruling.
**Affects:** J-202, J-404, L-201.

## D-3 | 2026-11-20 UTC | Leto | RULED (human-confirmed)
**Context:** Bundle id, iOS minimum, distribution/signing intent.
**Ruling:** Bundle id `com.thesagezm.pitchnotes`; iOS deployment target **16.0**;
distribution = **sideload-first** (unsigned IPA via SideStore/LiveContainer, no signing
assets in pipeline, no App Store targets for v1). Human confirmed sideload-first and
private repo 2026-11-20 UTC. App Store readiness memo deferred to L-602.
**Affects:** `project.yml` (L-003), build-ipa, L-602.

## D-2 | 2026-11-20 UTC | Leto | RULED (execution BLOCKED(human))
**Context:** Model hosting for one-time download (weights never in git).
**Ruling:** HF model repo = `thesagezm/pitchnotes-models`, PUBLIC (permissive models ⇒
no CI token needed). Creation requires the human's HF account → BLOCKED(human), tracked
in QUEUE. Until it exists, L-005/CI use a committed 1 KB test blob + URL override to
exercise the download/verify path. Real models are uploaded at M1 open.
**Affects:** L-005, `Models/manifest.json`, `scripts/models/download.py`, L-101, L-202.

## D-1 | 2026-11-20 UTC | Leto | RULED (adopted from PLAN D1)
**Context:** Coordination model confirmation.
**Ruling:** Confirmed: branches `main/paul/jess/leto` long-lived (`main` = Leto
milestone merges only per D-14); QUEUE.md per AGENTS §2 (per-agent sections +
append-only LOG, newest top); PLAN.md is the only task source; claiming via
DOING + LOG + tiny queue-only commit + immediate push.
**Affects:** AGENTS §2/§3, QUEUE.md, PLAN.md.

---

_License audit baseline (L-007) and CONTRACTS v0.0 ratification (L-006) entries follow
when those tasks complete._
