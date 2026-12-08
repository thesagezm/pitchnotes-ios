# Docs/UX.md — PitchNotes UX spec (Jess)

> **Owner:** Jess. **Version:** v0.1 (M1, J-104 — ribbon finalized as built;
> M4 session storyboard expanded; latency spec added; M1 device demo §10.1).
> v0 (M0, J-003) is the baseline. Companion docs: `AGENTS.md`,
> `PLAN.md`, `CONTRACTS.md` (schemas/engine types referenced here), `Docs/RESEARCH.md`
> (evidence pack), `Docs/CONTENT.md` (content schemas & licensing).
> **Change protocol:** edits land as `jess:` commits on branch `jess`; anything that
> touches engine-side behavior or shared types goes through an X-task first.
>
> v0 scope: (1) design tokens for the app shell, (2) the **learner ribbon spec —
> complete enough for J-101 to implement without asking questions**, (3) flow
> storyboards for M1–M5, (4) grading *display* spec (scoring formulas are M4/J-401
> and CONTRACTS v1.2), (5) accessibility matrix, (6) M0 device-demo checklist.

---

## 0. Design principles (binding for all screens)

1. **Offline-first, calm by default.** Nothing in the UI waits on a network; long
   engine jobs (import, separation) show staged progress + cancel and never block the
   main thread (AGENTS §0/§8, D-14 threading model).
2. **Honesty is a feature.** Separation of close male harmony WILL bleed
   (RESEARCH: per-part NSDR 4.05–10.50 dB; part-aware note F1 ≈ 0.225). Every
   engine-derived view shows confidence and offers correction. We say "focus mix",
   never "solo" — default attenuates others to **−12 dB**, it does not mute them.
3. **The singer's eyes stay on the ribbon.** During a session the ribbon is the
   screen; controls collapse to one row. Feedback latency budget **< 100 ms**
   (AGENTS §8) — the ribbon never renders stale frames ahead of newer ones.
4. **One-hand portrait-first.** Primary actions live in the bottom third.
   Target size ≥ 44 pt. iPad is not a v1 target (`TARGETED_DEVICE_FAMILY: 1`).
5. **Accessibility from day one** (§8 matrix): VoiceOver labels everywhere, Dynamic
   Type, WCAG AA contrast in both modes, reduced-motion fallback for the ribbon.
6. **Graceful degradation over failure states.** A missing pitch track, a low-
   confidence part, or a failed import each have a designed screen, not an error dump.

---

## 1. Design tokens v0 (consumed by J-001)

Single source: `App/Sources/Design/Token.swift` (J-001 creates it). Values here are
the contract; refine visually in M2 without re-designing structure.

### 1.1 Color (semantic; light / dark)

| Token | Light | Dark | Used for |
|---|---|---|---|
| `bg` | `#F7F7F8` | `#0E0F12` | window background |
| `surface` | `#FFFFFF` | `#1B1D22` | cards, rows |
| `surfaceElevated` | `#F0F1F4` | `#26292F` | inspector, sheets |
| `textPrimary` | `#17181C` | `#EDEEF2` | headings, lyrics (AA on bg) |
| `textSecondary` | `#5A5E6B` | `#A3A8B5` | captions, meta |
| `accent` | `#3B6FE0` | `#6E9BFF` | brand, active tab, links |
| `inTune` (success) | `#2E9E5B` | `#4CCB82` | cursor inside tolerance band |
| `flat` | `#D97E00` | `#FFA940` | cursor below target (raise ↑) |
| `sharp` | `#7A5CD0` | `#A48CF0` | cursor above target (lower ↓) |
| `octaveWarn` | `#C24343` | `#E56A6A` | octave-error badge / off-window |
| `referenceBar` | `#9AA0AC` | `#6E7480` | reference note bars |
| `toleranceBand` | `accent @ 22%` | `accent @ 30%` | band fill inside bars |
| `unvoiced` | `#8E939E @ 45%` | `#7C828E @ 45%` | unvoiced cursor/trace |
| `track` | `#E3E5EA` | `#2A2D34` | separators, progress track |

Contrast: `textPrimary`/`textSecondary` ≥ 4.5:1 on `bg`/`surface` in both modes;
`inTune`/`flat`/`sharp` are paired with arrows (↑↓) so state never relies on hue
alone (colorblind-safe + reduced-colors setting).

### 1.2 Typography

System font (SF Pro) + Dynamic Type everywhere; **no fixed sizes** — use text styles.

| Token | Text style | Use |
|---|---|---|
| `type.title` | `.largeTitle` bold | screen titles |
| `type.heading` | `.title3` semibold | section headers, part names |
| `type.body` | `.body` | rows, lyrics on reference bars |
| `type.caption` | `.caption` | meta (confidence %, time, part range) |
| `type.numeric` | `.body` + `.monospacedDigit` | cents readout, scores, BPM |

Lyrics inside ribbon bars: `.caption` semibold, clipped to one line, full text in
the lyric strip under the ribbon.

### 1.3 Spacing, shape, motion

- Spacing grid: 4 pt base; tokens `s1=4, s2=8, s3=12, s4=16, s5=24, s6=32`.
- Corner radius: cards 12, chips 8, sheets 16.
- Hit targets ≥ 44 pt (Apple HIG); chips are 36 pt tall but 44 pt tappable.
- Motion: ≤ 250 ms, `easeOut`; honor Reduce Motion (ribbon uses cross-fade, not slide).
- Haptics: `.light` on beat during count-in, `.success`/`.warning` on phrase end
  (configurable off in Settings).

---

## 2. Information architecture (app shell, J-001)

Five tabs (order fixed; raw values are UI-only, not contractual):

```
TabView
├── Learn      # M4: session launcher + recent sessions; M1: live tuner entry point
├── Library    # imported songs; bundle inspector (debug); storage management
├── Theory     # M5: key/chords of current song + glyph glossary
├── Ear        # M5: ear-training exercises (chord completion)
└── Settings   # part calibration, grading prefs, audio/latency, storage, about
```

- M0 shells are functional placeholders with VoiceOver labels and a "coming in M<n>"
  caption — no dead-end empty states.
- Navigation: `NavigationStack` per tab; Library → Song detail (M2) pushes Mixer,
  Learner, Inspector as one flow (§5.2/5.3).

---

## 3. Learner ribbon spec (implementation contract for J-101)

The ribbon is a scrolling two-axis view: **x = time (reference scrolls right→left),
y = pitch (linear in cents — semitones are evenly spaced)**. A fixed vertical
**playhead cursor** sits at 30% from the left; the live pitch trace renders at the
playhead; future notes are visible to the right (look-ahead), sung notes trail left.

### 3.1 Inputs (all from CONTRACTS v0.0)

| Input | Source | Used for |
|---|---|---|
| `NoteTrack` (C-2.3): `notes[{start_s,end_s,midi,cents_ref,confidence}]` | `notes/<PART>.json` | reference bars |
| `PitchFrames` (C-2.4): 16 ms grid `{t,hz,confidence,loudness_db}` | `pitch/<PART>.json` (optional) | pre-rendered reference trace, shaded by confidence |
| live `PitchFrame` from `livePitch(_:)` (C-3) | mic pipeline | cursor + trace, real time |
| `Part` + range presets (§3.6, X-001) | settings/calibration | y-window, part chips |
| `lyrics.lrc` (optional) | bundle | lyric strip under bars |

Ribbon NEVER reads audio files or runs the engine on the main thread; it consumes
published frame values from the engine queue (< 100 ms budget, AGENTS §8).

### 3.2 Time model & zoom

- Pixels-per-second: `pps` token, default **90 px/s** (≈ 1 s ≈ 90 px); tune once in
  `Token.swift`, never per-screen.
- Visible window: **10 s total** — 3 s history (left of playhead), 7 s look-ahead.
- Scroll: reference timeline advances so that `t_now` sits at the playhead; no user
  scrolling during a session (scrub-to-rehearse is a paused-state affordance, M4).
- Count-in beats render as vertical gridlines at the tempo from the note track's
  derived beat grid (P-402 later; M1 uses constant tempo from settings).

### 3.3 Vertical (pitch) mapping — exact rules

- Scale: **cents, linear**. One semitone = 100 ¢ = fixed pixel height `barH` = 22 px
  (token). An octave = 12·`barH`.
- **Follow window:** the view centers on the current reference note's pitch
  (`midi*100 + cents_ref`); if no current note (gap/rest), it holds the last center
  and dims. Re-centering animates ≤ 250 ms; never jumps mid-note.
- Window height: **2 octaves (±1200 ¢)** around center on an iPhone 12 Pro Max
  ribbon area (~440 px); `barH` scales down only if layout height < 480 px.
- Semitone gridlines at every 100 ¢; octave lines (C notes) are heavier and labeled
  ("C3", "C4" — scientific pitch notation, C4 = MIDI 60 = 261.63 Hz).
- Reference bar y: `midi` row, nudged by `cents_ref` (clamped ±50 ¢ per C-2.3).
  Bar height = 1 semitone; the **tolerance band** is drawn inset from the top/bottom
  (§3.4). Bar length = `end_s − start_s`. Confidence < 0.6 → bar rendered at 70%
  opacity + dashed border (honesty, §3.7).
- **Live cursor y:** `1200·log2(hz/C4_HZ)` relative to window center, exactly the
  cents math of `PitchMath.cents(from:to:)` (J-004 test). A trailing trace renders
  the last 2 s of frames, connecting gaps where unvoiced.

### 3.4 Tolerance band & deviation states

- Tolerance `tol`: default **±50 ¢**; presets ±25 / ±10 ¢ (Settings → Grading,
  M4). Band = horizontal strip of height `2·tol` centered on each reference bar.
- Deviation `dev` = live cents − reference cents (reference = `midi*100 + cents_ref`).

| State | Condition | Cursor color | Readout | Haptic/audio |
|---|---|---|---|---|
| **inTune** | `|dev| ≤ tol` | `inTune` | `E3 +12¢` | none |
| **flat** | `dev < −tol` | `flat` + ↑ arrow | `E3 −23¢` | none (no nagging) |
| **sharp** | `dev > +tol` | `sharp` + ↓ arrow | `E3 +41¢` | none |
| **unvoiced** | `hz == 0.0` or `confidence < 0.5` | `unvoiced` (45%) | hidden | gap in trace |
| **lowConfidence** | `0.5 ≤ confidence < 0.75` | state color at 70%, trace dashed | shown | — |
| **octaveError** | fold-match in-tune but `|dev ± 1200| ≤ tol` | state color + dashed outline | `E4 (8va?)` | none |

Numeric readout: `type.numeric`, top-right of ribbon, always same position (no
layout shift); arrows above/below the number indicate the correction direction
(flat → sing higher ↑, sharp → sing lower ↓). Colors never carry meaning alone.

### 3.5 Octave-equivalence toggle (default ON, Settings → Grading)

- ON: if the singer lands an exact octave away (|dev−1200| or |dev+1200| ≤ tol),
  treat as in-tune for the *cursor color* but ALWAYS show the `8va`/`8vb` badge in
  `octaveWarn` — silent folding would lie about what happened (honesty rule).
- OFF: octave deviations are plain flat/sharp states.
- The graded value is M4's business (C-5 config); the ribbon only displays the state.

### 3.6 Part selector & range presets

- Horizontal chip row above the ribbon, ordered per C-1 `sortOrder`:
  `T1 · T2 · Baritenor · Baritone · Bass` (+ `Soprano/Alto` when the manifest has
  them; `LEAD` chip when present). Chips show part display name + range
  ("Bass E2–G3").
- Selecting a part re-centers the follow window on that part's range and switches
  the reference NoteTrack/pitch track; selection is per-session, remembered per song
  (M4 settings).
- **Range presets are NOT in CONTRACTS v0.0** → filed as **X-001** (§9). Proposed
  display+search presets (MIDI, scientific name):

| Part | Proposed preset | MIDI | Hz |
|---|---|---|---|
| Bass | E2–G3 | 40–55 | 82.4–196.0 |
| Baritone | A2–D4 | 45–62 | 110.0–293.7 |
| Baritenor | C3–F4 | 48–65 | 130.8–349.2 |
| T2 | E3–A4 | 52–69 | 164.8–440.0 |
| T1 | G3–E5 | 55–76 | 196.0–659.3 |
| Soprano | C4–G5 | 60–79 | 261.6–784.0 |
| Alto | G3–D5 | 55–74 | 196.0–587.3 |

- **Calibration:** Settings → Parts → per-part ± semitone nudge (integer −2…+2,
  default 0) and mic-profile offset; stored locally, applied to the follow window
  AND passed as `fmin/fmax` to `pitchFrames(_:_:fmin:fmax:)`/`livePitch` ranges
  (hence contract-worthy → X-001).

### 3.7 Bleed-awareness affordances (binding product rule)

- **Confidence shading:** bars/trace at confidence < 0.6 are 70% opacity + dashed
  (§3.2/3.4). Never render a hard-edged "fact" from a soft signal.
- **Unison badge:** when ≥ 2 parts' reference notes overlap in time AND pitch
  (|Δcents| ≤ 100), show a chip above the ribbon: `Unison with T2 — this passage
  can't be isolated by pitch`. Tapping shows a one-line explainer (RESEARCH:
  unison is physically inseparable; NSDR 4–14 dB published).
- **Correction affordances:** in the post-session heatmap (§6.3) each note tap opens
  Note Detail: reference pitch, my mean deviation, coverage, and (J-302, M3+) an
  editable cents_ref/nudge for wrong reference notes. Wrong references are a
  first-class user state, not an error.

### 3.8 Wireframe (portrait, iPhone 12 Pro Max)

```
┌──────────────────────────────────────────────────────┐
│ ‹ Back   "Just As I Am" — Bass        ⚙  ⏸           │  nav row (collapses in session)
│ [T1] [T2] [Baritenor] [●Bass E2–G3]                  │  part chips (X-001 ranges)
│                                                      │
│  E3 ─────────────────────────────────────────────    │  octave lines labeled
│      ┌──────┐   ┌────────╌╌┐      ┌─────┐            │  reference bars (dashed = low conf)
│  C3 ─┼──────┼───┼────────┼──────┼─────┼────────    │
│      │  LY- │   │ lyric  │      │ ric │            │
│  A2 ─────────────────────────────────────────────    │
│                ┊                                     │
│                 ●───●──●──●     ← live trace         │
│ ┆c┆ ┆c┆ ┆c┆  ▲playhead                               │  count-in gridlines (M1: tempo const)
│ └────────────────────────────────────────────────────┘
│  E3 +12¢  ✓                                          │  readout (fixed position)
│  Unison with T2 — pitch can't isolate this passage ⓘ │  unison chip (when applicable)
│  just as I  ▸ am  ▸ without  ▸ one plea              │  lyric strip (lrc, optional)
│ ▶ 0:42 / 3:33   Focus mix: Bass 100% · others −12dB  │  transport + focus-mix status
└──────────────────────────────────────────────────────┘
```

M1 renders this with the SwiftF0/NanoPitch live path only (no reference bars yet);
M3+ adds bars/tracks from bundles. J-101 must keep rendering decoupled from
scheduling: frames arrive on the engine queue; drawing consumes the latest complete
frame (never queues stale frames — < 100 ms rule).

### 3.9 Ribbon as-built (v0.2, M1 — J-101 + J-105 swap; supersedes the M1 note above)

**Supersession:** M1 DOES render reference bars — the MockEngine script provides
C-2.3 NoteTracks, so bars render whenever a track exists (real bundles from M2
onward reuse the same path). The "no reference bars in M1" note in §3.8 is void.

**Two reference modes** (the §3.4 state table only means something against a
reference):

| Mode | Reference | Semantics |
|---|---|---|
| REFERENCE (default) | the active note of the part's NoteTrack at `t` (`NoteTrackQuery.currentNote`, C-2.3 `midi`+`cents_ref`) | full §3.4 table: inTune/flat/sharp + §3.5 octave badge |
| TUNER (fallback) | nearest equal-tempered semitone of the sung hz | gap/rest or no track: `|dev| ≤ 50¢` is structural — the nearest semitone re-centers, so out-of-tune flat/sharp CANNOT occur without a reference (tested: `testStandaloneTunerNeverExceedsHalfSemitoneDeviation`) |

**J-105 swap executed (2026-11-22, on main @6ddc159 base):** the C-6.0 zero-UI
contract holds — the swap touched sources and glue only; the Canvas, state
table, mapping, and a11y code are untouched.

- `RibbonFrameSource` (the C-6 seam) now has TWO conformers:
  - `MockRibbonFrameSource` — scripted MockEngine singer (unchanged).
  - `LivePitchEngineRibbonSource` — **the REAL causal source**:
    `LivePitchFacade.ribbonFrame(_:)` ONLY (engine_id `RIBBON_MPM_YIN`,
    lookahead_ms 0, D-17/D-19 Swift MPM via EngineCore `RibbonEngine`). The
    SwiftF0 176 ms `gradingSource` is NEVER a live-ribbon source (C-6.0).
- `RibbonModel.SourceMode` (`demo` | `liveMic`, default `demo`) picks the
  conformer; the selector sits next to the demo menu in the tuner controls.
  `liveMic` = TUNER semantics (no reference track — empty NoteTrack, honest
  free-singing per D-12).
- Mic chunks flow through `MicChunkProviding` (push seam, hop-aligned 16 kHz
  chunks): `MicCaptureChunkSource` (Paul's P-104 `MicCaptureEngine` — its doc
  names `facade.ribbonFrame(chunk)` as the intended body) is compiled behind
  `#if canImport(MicCapture)` and activates with ZERO code changes when Leto
  re-wires the package into the app target (X-011a; X-013 compile fixes live
  on origin/paul). Until then `SilenceMicChunkSource` feeds hop-aligned
  silence: REAL ribbon DSP cost and RTF, honest unvoiced output — never fake
  signal.
- Demo-singer menu: KEPT until X-011a lands (the M1 device demo runs before
  mic capture wires in); removal is then a one-line change recorded here.
- `PitchLogic.PartRangePresets` (interim C-6.1 table) is DELETED —
  `EngineCore.PartRangePresets` (P-105) is the single contract source;
  `PitchLogic.PartRangeChips` derives the UI rows (chip labels, C-1 order,
  follow-window center). The verbatim C-6.1 doc-value tests now pin the
  EngineCore table through the adapter (`LivePitchEngineSwapTests`).

**Implementation map** (J-101 + J-105; logic-tests cover every decision):

- `PitchLogic` (pure, tested): `RibbonMapper` (state table + octave folding +
  unvoiced gate `hz == 0 || confidence < 0.5`; low-confidence flag
  `0.5 ≤ conf < 0.75`), `PartRangeChips` (UI layer over the EngineCore C-6.1
  table), `NoteTrackQuery` (active note + window), `PitchMath`
  (cents/fold/note names), `PartDisplay`.
- `App/Features/Tuner` (render + source glue): `RibbonFrameSource` protocol +
  the two conformers above (C-6.0 swap DONE); `LivePitchEngineRibbonSource`
  (facade + `MicChunkProviding`; C-6.0 identity READ OFF FRAMES, never
  rewritten); `RibbonModel` (reference resolution, 2 s trace, follow window,
  ≤ 1 Hz VoiceOver summary, source mode). `TunerRibbonView` (Canvas; §3.8
  wireframe + source/demo menu).
- `App/Features/Audio` (J-102): `AudioSessionController` (permission/
  interruption/route glue over `MicPermissionFlow`), `MicAccessBanners`,
  `MicMeterRow` (takes the level as a VALUE + an `isSimulated` flag),
  `LatencyStubRow` (§5.8).
- `PitchLogic.InputLevelTracker` (J-102, pure + tested): the meter's dBFS →
  0…1 mapping (floor −60 dBFS ⇒ 0, 0 dBFS ⇒ 1, linear in dB) with attack 0.5
  / release 0.15 smoothing per frame. `RibbonModel.inputLevel` is fed from the
  ingested frame's `loudness_db` (C-2.4); `TunerRibbonView` shows it in
  `liveMic` mode and keeps the labelled mock wobble in `demo` mode.

**As-built constants** (§3.2/§3.3 values confirmed; refine only via this doc):

- `pps` 90 px/s · playhead 30% from left · window 3 s history / 7 s look-ahead ·
  `barH` 22 px scaled by `min(22, height/24)` · trace 2 s (unvoiced = break) ·
  follow-window re-center ≈ 100 ms exponential (snap under Reduce Motion; the
  §1.3 250 ms ceiling holds) · held window dims to 85%.
- Tolerance presets ±50/±25/±10 (segmented control; default ±50, C-5).
- Colors/states exactly per §1.1/§3.4; 8va/8vb badge in `octaveWarn`, never
  color-only (arrow + words accompany).
- Part chips: C-1 display order, selected chip shows "Bass E2–G3" (C-6.1
  `displayName`); 44 pt hit targets.
- VoiceOver: ribbon exposes ONE element whose label is the spoken summary
  ("E3, 23 cents flat, sing higher" / "C4, in tune, one octave up" /
  "unvoiced") refreshed at ≤ 1 Hz with `.updatesFrequently`; the canvas plots
  are a11y-hidden (the numeric readout is the value).
- Demo-singer menu (mock scenarios: perfect/flat/sharp/octave/breathy/silent/
  late-onset/vibrato) — the M1 device demo exercises every §3.4 state without
  a human singing; KEPT while capture is unwired (X-011a pending), removed at
  that re-wiring (one-line change; J-105 keeps both sources selectable).

---

## 4. Design tokens → screens map (J-001 wiring)

| Screen family | Tokens in play | Notes |
|---|---|---|
| Shell/tabs | `bg surface accent type.title` | §2 |
| Library rows | `surface textPrimary track` | §5.2 |
| Import progress | `surface accent track` + staged rows | §5.1 |
| Mixer/focus mix | `surface accent inTune` + sliders | §5.3 |
| Ribbon | full palette + `barH pps` | §3 |
| Session results | `inTune flat sharp octaveWarn type.numeric` | §6 |
| Theory/Ear | `accent surface textPrimary` | §7 |

---

## 5. Flow storyboards (M1–M5) — so later milestones don't re-design

### 5.1 Import flow (M2, J-201/J-202) — **AS-BUILT v0.2 (J-201, 2026-11-22)**

The M0 drawing's 4-stage bar and the "Remove instruments?" toggle are both
**superseded** by CONTRACTS v1.0 (C-8) and D-9 as-built:

- **Stages fold onto C-8's THREE engine stages** (`decoding → separating →
  assembling` — rawValues frozen): the old "instrumental removal" is part of
  `separating` (two-stem demucs runs one pass), "notes & bundles" is part of
  `assembling` (ALAC + song.json). The progress screen renders
  `ImportProgress {stage, fraction, detail}` verbatim — the fraction is
  OVERALL (engine-weighted, monotonic; UI-side `ImportProgressTracker` clamps
  contract regressions and counts them, D-12 honesty).
- **The "Remove instruments?" toggle is NOT an M2 user choice.** D-9 always
  runs the two-stem path; whether an INSTRUMENTAL stem exists comes from the
  SOURCE (`hasInstrumental`, V15), not a checkbox. The setup screen carries
  ONE honest line instead: *"This song is processed on this iPhone only —
  voices and backing are separated automatically."* The M3 per-voice lanes
  arrive with the manifest (M3+), not with a M2 toggle.
- **Cancel = Task cancellation (C-8 FROZEN):** the sheet's Cancel cancels the
  Swift Task; the engine throws `CancellationError`, the staging directory
  (`<id>.tmp`, C-2.2) is removed, and the Library never shows a partial song
  (BundleStore.scan ignores `*.tmp`). UI resets to idle on the thrown error.
- **The sheet can be put away (L-630, D-65):** while an import runs there is
  no [Close] — there is [Hide] (or a swipe): the sheet goes away and the
  import KEEPS RUNNING. The Library carries the banner instead: the stage and
  percent while it runs, and its OUTCOME afterwards — an import that finishes
  or fails out of sight STAYS on the banner until [Show] opens it (it is
  never dropped silently). [Cancel import] remains the only way to stop one.
- **Interruption-safe (L-630, D-65): the app ASKS, iOS decides.** Leaving the
  foreground with an import alive takes a standard background assertion
  (system-sized — its expiration does NOT cancel the import) and ONE
  `BGProcessingTask` is HELD only while an import is alive in memory
  (`ImportContinuationCenter`; `UIBackgroundModes: [audio, processing]`). The
  caption names no duration and promises no resumption: *"The import keeps
  running while you use other parts of PitchNotes. Once you leave the app,
  iOS decides how long it continues — if PitchNotes is closed, this import is
  lost and nothing partial is saved."* If iOS closes the process the import
  is gone — and nothing partial is saved either way (C-2.2's atomic publish).
  A resumable import (the job persists; the next launch offers "Resume") is
  the follow-up row L-634, not a claim.
- **Accessibility:** every stage row has a combined VoiceOver label/value
  ("Separating, 43 percent, chunk 7 of 40"); dynamic type scales; the cancel
  button is a 44 pt target.
- **Recent imports** render from the bundle index (D-4 v0) newest-first;
  Library rows appear on completion via disk-truth reload (5.2 AS-BUILT).
- Seam: `ScriptedImportEngine` (paced mock, C-8-shaped) is the MOCK half of
  one seam; Paul's real engine (P-204, `SongBundleImportEngine`) is the REAL
  half — same `ProgressReportingEngine` protocol surface, ZERO view changes
  at the swap (M1 preset precedent).
- **AS-BUILT v0.3 (J-208, session 6): WHICH ENGINE, SAID TWICE.** The engine
  is chosen behind one seam (`ImportEngineFactory` → `ImportEngineHandle`),
  never by a view. The screen states it in two moments:
  1. **BEFORE the import** (the setup screen): what the NEXT import will do —
     *"Real engine (htdemucs fp16) — ready."* (engine in the build + weights
     on the device) · *"… the model is not on this device yet (Settings →
     Models)."* (engine in, weights missing) · the mock line (no engine in
     this build) · and, when the weights are on the device but the build has
     no real engine, an explicit warning that the import will FAIL rather
     than quietly run the mock. The rule lives in one pure, tested function
     (`ImportEngineAvailability.resolve(compiledIn:modelPresent:)`) and the
     compile-time half is one flag (`RealEngineBuild.isCompiledIn`).
  2. **AFTER the import** (the done screen): which engine ACTUALLY ran —
     *"Real engine (htdemucs fp16)."* vs *"DEMO ENGINE (mock) — no real
     separation was run."* The mock line is loud on purpose: the M2 gate does
     not accept the mock path (D-12 honesty in BOTH directions — a real build
     must not look like a mock one, and a mock build must not look like a
     real one).
- **AS-BUILT v0.3 (J-207, session 6): the bundled manifest is found in
  EITHER bundle layout.** XcodeGen can place `Models/manifest.json` at the
  bundle root (single file in `sources:`) or under a `Models/` subfolder
  (directory in `sources:`); the Models screen tries both, in an explicit
  order, and prints where it found it ("Manifest: Models/manifest.json.") so
  the demo shows the layout instead of guessing. Without this, a legal
  one-line wiring could produce a false "this build has no bundled model
  manifest" — a demo failure that looks like a missing one-liner.
- **AS-BUILT v0.4 (J-208, session 7): ONE CALL SHAPE, TWO ENGINES — and the
  separation is timed from the stage stream.** The seam's handle now carries
  ONE way to run an import (`runImport`), and the app never has to know which
  shape it got:
  - the **REAL** engine publishes ATOMICALLY — it owns decode → separate →
    assemble → the atomic rename (C-2.2) — so it is driven through its
    `importSong(source:title:)` entry point;
  - the **MOCK** publishes during `separate`, so it is driven through the
    frozen C-3 pair (`importAudio` → `separate`).
  **Why this is not a detail:** the real engine's `separate` returns raw stem
  URLs and publishes NOTHING, so an app that drove the C-3 pair against it
  would get stems but no bundle — and then fail its own completeness check,
  which looks like a separation failure and is not. The engine's own result
  is translated at the seam into one app-side type (`PublishedImport`: the
  C-9 bundle id, the source duration, the stems), so the app compiles
  against a shape it owns.
  - **The separation wall time now comes from the `.separating` PROGRESS
    BAND** (first `.separating` event → first `.assembling` event) instead of
    wrapping the `separate()` call. The stage stream is the one signal both
    call shapes share, so the RTF number means the SAME thing on either path
    — and it is now honest about what it excludes (the old measurement
    silently included the mock's ALAC assembly). If the band is never
    observed, NO separation number is reported at all: a fabricated 0.0 would
    read as "infinitely fast" in the RTF line (D-12).
  - The real path is compiled in only when the build can see the import
    package AND the separation bridge AND the deliberate
    `SEPARATION_IMPORT_ENGINE` switch is on — a build with any one of them
    missing runs the mock and says so, loudly.

Failure states (unchanged from the drawing, as shipped): unsupported file →
`.unsupportedFile`; permission denied → system prompt + retry hint; disk full
→ needed-vs-available bytes (ImportDiskBudget pre-flight); thermal → advice
banner (ImportThermalGate).

**AS-BUILT v0.3 (J-209, session 8) — THE FAILURE SCREEN SHOWS WHY.**
The failure screen is **title + the specific reason + the advice**, in that
order, and the two "not ready yet" states have their OWN advice (they must
never be told to retry):

```
Failure screen (ImportView.failureView):
  title      ImportError.title            "Separation model unavailable" ·
                                            "Real separation unavailable" ·
                                            "Not enough storage" · …
  reason     ImportError.detail           the SPECIFIC reason, e.g.
                                            "The separation model (htdemucs, 84 MB) is not on
                                             this device yet. Download it in Settings → Models…"
                                            "This import needs about 12.0 MB of free space;
                                             this iPhone has 3.2 MB free."   (disk full, MB)
  advice     ImportError.recoverySuggestion   the fix FOR THAT STATE:
                                            model  → "Download the separation model in
                                                      Settings → Models, then import again."
                                            build  → "This build of PitchNotes cannot separate
                                                      audio for real. Use a build with the real
                                                      separation engine — a demo (mock) build
                                                      cannot make a real import."
                                            other  → retry / re-pick advice (unchanged)
  WHY: the app has always written ACTIONABLE messages into the error cases;
  the screen rendered only title + advice, so the reason never reached the
  human. The copy was written for the screen and the screen dropped it.
  D-12 honesty: "Retrying usually helps" is NEVER offered for a state that a
  retry cannot fix (a missing model, a mock-only build).
  A bad weights file fails FAST at the START of the import (the weights are
  loaded there, off the main actor), not half-way through the separation.
```

### 5.2 Library & Song detail (M2) — **AS-BUILT v0.2 (J-202, 2026-11-22)**

```
Library (disk truth first, J-202):
  rows: title · a cappella|backed chip (D-9: hasInstrumental false ⇒ "a cappella")
        · conf % chip (amber < 60% — D-12 bleed honesty) · parts chips (+ unison ×n)
          ⚠ the conf chip appears ONLY when the bundle carries note tracks:
          C-2.1 sets meanNoteConfidence to 0.0 when there are none (every M2
          two-stem bundle — note tracks arrive with M3), so an amber "conf 0%"
          on a healthy import would be a FALSE warning. Omitted, not shown.
        · imported rows: provenance line "source file · date · on-disk size"
        · demo rows (MockEngine, until P-204): "Demo: scenario" line, NOT deletable
  header: "<total> on device" (BundleStore.totalBytesOnDisk) + all-valid seal
  swipe (imported only): Delete → confirm dialog ("…and its stems are removed;
    the original file you imported is not touched") → BundleStore.delete
  empty state: "No songs yet — tap + … nothing leaves this iPhone"
  error banner: store/scan/delete failures render with [Retry] — never a silent
    empty list (D-12).
  merge order: BundleStore.scan() (C-2.2 complete-marker rule) THEN demo catalog.
Song detail (Bundle Inspector):
  song.json fields (contractVersion/engineVersion/sourceHash/confidence…)
  "Mean note confidence" reads "not yet — no note tracks in this bundle" when
    the bundle has none (same honesty rule as the row chip — never "0.00")
  Import section: source file · added at · on-disk size (per-song bytes)
  Tuning section: D-22 chip copy + override picker (Recording / Force A440 /
    Manual ±50c stepper) — persists per song in the index (J-205)
  Validation: per-file V-rules PASS/FAIL with expandable violations (disk truth)
  Parts: stem/notes/pitch paths, channels, note confidence, unison warnings
```

### 5.3 Mixer / focus mix (M2, J-203)

```
Per part: [chip] [slider 0…100%] [M] [confidence badge]
Defaults: selected part 100%, other voices −12 dB (≈ 25% slider), instrumental −12 dB
  when present; D-9: NO instrumental lane at all when hasInstrumental == false.
Presets: Focus (default) · All voices · Custom. "Focus" never hard-mutes other
  voices (bleed rule) — label it "others quieter", not "solo".
AirPlay/lock-screen playback via UIBackgroundModes [audio] (Info.plist, L-003).
```

### 5.4 Learner session (M4, J-402) — full storyboard (implementable without re-design)

**Data flow (CONTRACTS, no new interfaces):** reference `NoteTrack` (C-2.3,
optionally J-302-corrected) + live `PitchFrame`s from `gradingSource`
(P-401 aligns `lookahead_ms`) + `GradingConfig` (C-5: tolerance, octave
equivalence, onset grace 80–120 ms, breath gate on `loudness_db`) → per-note
`{centsDeviation, coverage, sustain, hit}` → phrase score → `SessionResult`
(schema CONTRACTS v1.2 / L-401). The M1 ribbon (§3.9) renders unchanged
inside the session — same components, different frame source.

**State machine** (one `SessionModel: ObservableObject`; states are a Swift
enum; every transition user-visible within 100 ms):

```
READY     sheet over song detail: part chip (C-6.1 presets) · tolerance picker
          (±50/±25/±10, default from J-405 config) · octave-equivalence toggle ·
          count-in picker (0/2/4 beats) · latency badge (§5.8: "calibrated ±N ms"
          or "uncalibrated") · [Start] · honesty caption ("focus mix, not solo;
          unison passages can't be isolated — §3.7")
COUNT-IN  metronome clicks + visual beat ring (1 beat = 1 pulse, .light haptic);
          mic input IS captured but NOT graded (frames buffered, scoring starts
          at beat 0); configurable 0 (off) → no ring, straight to ACTIVE
ACTIVE    ribbon §3.9 full-bleed, controls collapsed to ONE row (pause + guide
          level): reference bars + lyrics (lrc) scroll right→left at pps; the
          live cursor traces over them; per-note real-time hit marker — dot
          lands on the bar when the note's window closes: green (hit) /
          orange (miss, ±cents shown) / hollow (unvoiced-coverage miss);
          phone call / backgrounding → PAUSED (§ J-102 interruption path)
PAUSED    both timelines freeze; [Resume] [Restart phrase] [Quit (discard)];
          banner "graded frames held — latency unchanged"
PHRASE-END  non-modal micro-banner 2 s: phrase score + worst note ("82 · E3 −34¢");
            no navigation, ribbon keeps rolling
DONE      auto after last note + 1 s tail → Results (§6.3)
```

**Results screen (§6.3)** — grade letter + triad meters (Pitch/Rhythm/Sustain) +
per-note heatmap strip (one cell per note, colored by hit/deviation, tap →
Note Detail §6.1) + weakest-phrase list (≤ 3) + actions: [Retry weak phrases]
(queues only phrases scoring < threshold) · [Retry all] · [History] (§5.5) ·
"Latency felt early/late?" → Calibrate (§5.8).

**Components to build (M4):** `SessionLauncherView` (the READY sheet),
`SessionView` (hosts `TunerRibbonView` + transport + hit markers),
`PhraseBanner`, `ResultsView`, `HeatmapStrip`, `NoteDetailView` (§6.1),
`HistoryView` (§5.5, GRDB per D-4), `SessionModel` state machine, `ScoringEngine`
(J-401, pure Swift, logic-tests — consumes C-5 IO, emits v1.2 schema).

**Edge cases (design now, cheap in M4):** unvoiced long stretches → coverage
miss, no crash, ribbon holds (§3.3); late onsets → onset grace window from
config; vibrato → mean-centered wobble forgiven (config, J-405); octave errors
→ config-driven folding (§3.5 semantics shared with the ribbon); unison
passages → chip + softened grading expectation text (§3.7, honesty); wrong
reference notes → Note Detail correction entry (J-302) — user fixes win over
engine confidence; interruption mid-session → session preserved, resume
re-aligns time via latency offset (§5.8).

**Persistence:** session rows per D-4 (JSON v0 until GRDB in M4); config per
J-405; tolerance/octave defaults shared with the ribbon (one `GradingConfig`).

### 5.5 History (M4, J-404 — GRDB per D-4)

```
Sessions list: date · song/part · grade (A–F chip) · score · tolerance used
Song page: trend sparkline (score per session), weakest-phrase list → tap = Retry
No social features. All local.
```

### 5.6 Theory (M5, J-501/J-502)

```
Song theory page: key (Krumhansl-Schmuckler, D-5 pure Swift), chord timeline
  (clickable chord chips → chord detail), meter.
Glyph glossary (clickable, offline): treble = G clef, bass = F clef, key signature,
  time signature, accidentals (♯ ♭ ♮), ties, dots, dynamics (pp p mp mf f ff) —
  each glyph: tappable symbol card with name, what it does, one sung example.
Notation: score.musicxml rendered via OSMD/VexFlow in offline WKWebView (license
  gate via X-task before M5; D-10 minimal parser feeds it).
```

### 5.7 Ear training (M5, J-504)

```
Chord-completion drill: pick song/phrase → app plays N−1 voices (stems or
  TinySoundFont re-synth, D-6) → user sings the missing voice → live ribbon grades
  f0 vs target (±cents). Variants per RESEARCH (Functional Ear Trainer method):
  · Missing voice: any of the 5 parts
  · Octave: sing it up/down an octave (your "harmonics over/under an octave")
  · Keys: re-synthesize the phrase transposed (zero artifacts vs audio pitch-shift)
  · Tuning toggle: Equal temperament vs Just intonation (maj3 −14¢, 5th +2¢,
    dom7 −31¢) — shown on the ribbon as an alternate tolerance band
Progress: per-exercise-type streaks, no leaderboards.
Content: BarbershopTags = LINK-OUT ONLY until license verified (D-11); in-app
  content per Docs/CONTENT.md policy.
```

### 5.8 Latency compensation (M1 stub → M4 J-403)

**Why:** perceived feedback latency = mic capture + engine inference + render +
output path. AGENTS §8 budgets < 100 ms end-to-end; the compensation OFFSET
aligns the reference timeline with what the user actually heard, which matters
most on speaker mode (acoustic path) and Bluetooth headphones (variable buffer).

**M1 (J-102, shipped as a stub):** manual slider 0–300 ms in 10 ms steps
(`LatencyStubRow`, Settings disclosure + tuner), persisted locally
(`@AppStorage`), **NOT applied** — P-104 wires real capture; grading consumes
the offset from J-403. UI states the stub plainly ("Real loopback calibration
ships in M4").

**M4 (J-403) loopback calibration procedure:**

```
Settings → Audio → Calibrate latency
1. Quiet-room check: input level meter (J-102) below threshold? → proceed, else
   "find a quieter room" guidance (honest failure, not a fake number)
2. The app plays N=8 clicks (200 ms apart) through the CURRENT output route and
   records the mic simultaneously (P-104 capture path)
3. Onset detect each click on the mic signal (energy threshold on the raw tap;
   no ML); round-trip_i = t_detect_i − t_play_i
4. offset = median(round-trip) − known output buffer latency (AVAudioSession
   outputLatency + IOBufferDuration, read live per route)
5. Confidence: median absolute deviation ≤ 15 ms → AUTO-ACCEPT ("±N ms" badge);
   else → show measured value + "use anyway" / "calibrate again"; never write
   an untrusted number silently
6. Acceptance test (J-403 AC): loopback result within ±10 ms of a known delay
   fixture; re-run after route change (headphones ↔ speaker) prompts
```

**Manual slider always wins:** 0–300 ms, adjustable without calibration,
persisted per device (never in the bundle — C-6.1 calibration rule). The
session (§5.4) shows a latency badge; tapping it deep-links here.

**Consumption (grading):** `GradingConfig` carries `latencyOffsetMs`; P-401
aligns live `PitchFrame.captureTime_s` against reference note times with the
offset before coverage/hit math. The RIBBON does not shift (visual honesty —
only scoring compensates).

---


---

## 6. Grading display spec (display now; formulas M4)

Scoring formulas/weights are **deferred to CONTRACTS v1.2 (L-401, M4)** per C-5.
This section fixes what the user SEES so J-401 can target it.

### 6.1 Per-note card (heatmap tap)

`centsDeviation` (mean, signed, numeric) · `coverage` (% of note duration voiced
inside tolerance, 0–100%) · `sustain` (stability qualitative: Steady/Wobbly/Drifty)
· `hit` (Pass/Miss chip). Raw inputs shown small: my mean Hz vs target Hz.

### 6.2 Aggregation (display mapping only)

| Level | Shown as |
|---|---|
| Phrase | score 0–100 + grade letter chip; worst note linked |
| Session | **A ≥ 90, B ≥ 80, C ≥ 65, D ≥ 50, F < 50** (display thresholds; formulas M4) |
| Sub-scores | Pitch / Rhythm / Sustain triad (three small meters) |

### 6.3 Results screen (session end)

```
┌──────────────────────────────────────────┐
│ Bass · "Just As I Am" · ±50¢  A (93)     │
│ [Pitch 94] [Rhythm 95] [Sustain 90]      │
│ ┌ heatmap: per-note strip, colored by    │
│ │ hit/deviation; tap = note card §6.1 ┐  │
│ Weakest phrases: 2 → [Retry weak]       │
│ [Retry all]  [Session history]          │
│ Latency felt early/late? → Calibrate    │
└──────────────────────────────────────────┘
```

### 6.4 Customization (Settings → Grading; J-405)

tolerance (±50/±25/±10) · octave-equivalence toggle · vibrato tolerance
(mean-centered wobble forgiven) · onset grace **80–120 ms** slider · breath gate
(on `loudness_db`, C-5) · guide level (reference volume %) · count-in (0/2/4) ·
metronome on/off · haptics on/off. Defaults per CONTRACTS C-5; config persisted
M4 (JSON until GRDB per D-4).

---

## 7. Accessibility matrix (day-one binding)

| Area | VoiceOver | Dynamic Type | Other |
|---|---|---|---|
| Tabs/shell | label+hint per tab | all text styles | reduce-motion safe |
| Ribbon | **sonic + haptic equivalent**: state announced as summary ("in tune", "23 cents flat", "unvoiced") at ≤ 1 Hz cadence; bars described in Audit; the visual ribbon is optional, the audio feedback is the feature | readout uses `.body` min; ribbon pitch axis is graphic — never text | Reduce Motion: cross-fade scroll; Increase Contrast: band fill ↑ opacity |
| Import | stage-by-stage announcements via `UIAccessibility.Post` | stages wrap | progress also in VoiceOver rotor |
| Mixer | slider labels "Bass volume", value announcements | sliders scale | switch control order = part order |
| Results | heatmap read as list (not grid) | cards reflow | — |
| Ear training | exercise described fully in words before sound | — | captions for prompts |

VoiceOver + live pitch is a real use case (blind singers use tuners); the ≤ 1 Hz
spoken state cadence is the M1 minimum, refinement tracked in M4.

---

## 8. Evidence (from Docs/RESEARCH.md — do not re-derive)

- **Ribbon lineage:** Simply Sing/Smule scrolling pitch ribbon (learning UX north
  star); UltraStar/Performance note bars + grading (study-only, GPL — semantics
  adopted, zero code); Melodyne DNA / RipX = per-voice note editing north star
  (piano-roll + correction affordances §3.7/§6.1).
- **Live pitch feasibility:** SwiftF0 F1 0.781 @ 180× RT; NanoPitch causal, 20 ¢
  bins, RTF 0.1–0.3 → the < 100 ms budget is grounded, not aspirational.
- **Bleed honesty:** ACappellaSet fine-tuned HTDemucs NSDR S 4.05 / A 4.41 / T 7.91
  / B 10.50 dB; jaCappella MRDLA SI-SDR 8.7–22.1; part-aware note F1 0.225 (PawCT)
  → confidence shading, unison badges, focus mix −12 dB, note-track grading.
- **Ear training:** Functional Ear Trainer (miles.be) tonic-anchored method →
  scale-degree drills across keys (§5.7); barbershop JI offsets maj3 −14¢ /
  5th +2¢ / dom7 −31¢ (§5.7, §6 tuning toggle).
- **ACAMate workflow paper = this product's loop:** separate → custom mixes →
  visualization → feedback → iterative practice.

## 9. Open questions / X-task index (Jess → Leto)

| ID | Asks | Why UI needs it | Status |
|---|---|---|---|
| **X-001** | Ratify part vocal-range presets (§3.6 table) + per-part calibration field as CONTRACTS C-1 additive block | part chips + follow-window + engine `fmin/fmax` ranges | **RESOLVED → L-102**: C-6.1 ratified (v0.1); PitchLogic `PartRangePresets` consumed (EngineCore home at P-105) |
| **X-002** | Ratify MockEngine named scenarios (perfect / flat −30¢ / sharp +35¢ / octave error / silent / breathy / late onset / vibrato) as C-3 additive note | deterministic ribbon/grading previews (J-002) | **STRUCK (D-16)**: satisfied by P-001 `MockScenario` |
| **X-003** | Wire Paul's Engine into `project.yml` when P-001 lands: app target needs EngineAPI+MockEngine; PitchLogic needs contract Codable types WITHOUT ONNX Runtime (proposal: pure `PitchEngineContracts` target vs `PitchEngine` target) | J-002/J-004 consume; schema tests import Paul's models | **DONE (L-009 + X-006)**: EngineCore wired in project.yml; Tests/Logic path dep `../../Engine`; JSON shim deleted |
| — | Portable logic-test package | **already satisfied** (PitchLogic Package.swift, `swift test` on CI) | ✓ |
| **X-021** | ~~Add `UIBackgroundModes` = `[audio]` to project.yml app target (Info.plist)~~ | J-203 background playback + lock-screen transport (§5.3, §11 A.1) | **RESOLVED-AS-STALE (Leto review sweep 2, 2026-11-22T13:05Z; stale-premise note per 13:40Z): the key has been in project.yml since the M0 scaffold (L-003 @ba3182a) — filed without checking project.yml first; background playback + lock-screen transport worked in every build from M1 onward. No Leto action was ever needed. MixerPlayer's runtime `hasBackgroundAudioMode` detection stays as a plist drift guard; device verification = §10.2 step 6b. Lesson: check the built plist config before filing an X-task on it.** |

## 10. M0 device demo checklist (human runs; log results in QUEUE LOG)

1. Download `dist/PitchNotesIOS.ipa` from the green `build-ipa` run artifact.
2. Install via LiveContainer/SideStore (unsigned IPA, as configured).
3. App boots to **5 tabs** (Learn, Library, Theory, Ear, Settings) — no crash.
4. Each tab shows a placeholder with a caption; VoiceOver reads labels (spot-check
   one tab with VoiceOver on).
5. Dark mode: system-dark device renders dark palette.
6. Dynamic type: set largest text → shell text scales.
7. **Airplane mode ON → kill app → relaunch: still boots, no network prompts.**
8. Settings → About shows version 0.1.0 (build 1).
9. Log PASS/FAIL per step in QUEUE LOG (Leto records gate result).

### 10.1 M1 device demo checklist (human runs after billing fix + green build-ipa)

IPA: artifact of the first green `build-ipa` on `jess` after the CI billing fix
(≥ 61fc0c1 — ribbon + audio UX + debug screen included).

1. Install via LiveContainer/SideStore; app boots to 5 tabs; **Learn tab now
   shows the tuner ribbon** (mock singer scrolling, bars + cursor + readout).
2. **Demo singer menu** (bottom-right): cycle Perfect → Flat −30¢ → Sharp +35¢
   → Octave error → Breathy → Silent → Vibrato. Expect:
   Perfect = green "in tune" · Flat/Sharp @ ±50 = still in-tune, switch the
   tolerance picker to ±10 → orange ↑ "sing higher" / purple ↓ "sing lower" ·
   Octave error with **8va fold ON** = green + red "8va" badge; fold OFF =
   plain sharp ↓ · Breathy = dashed/dimmed trace (low-confidence honesty) ·
   Silent = hollow gray cursor, "unvoiced" readout · Vibrato = wobble around
   the bar.
3. **Part chips**: select Bass → follow window re-centers to E2–G3; chip reads
   "Bass E2–G3". All five chips (T1…Bass) present, C-1 order.
4. **Octave-equivalence toggle** ("8va fold") flips the §3.5 behavior live
   (step 2 octave case).
5. **Mic permission flow**: the mic UX appears on Learn — first visit shows
   "Enable microphone" prompt card. DENY it → denied card with [Open Settings]
   (no crash — AC). Grant later from Settings → re-open app → card gone, level
   meter animates. **J-102 (M1 demo finding) — FIXED:** the meter used to read
   the MOCK level source (a 10 Hz wobble) even though the REAL P-104 capture
   was live on the ribbon path, so it wiggled "hot" regardless of the singer
   ("the mic is very sensitive"). It now reads the REAL microphone: the pure
   PitchLogic `InputLevelTracker` maps the frame's `loudness_db` (C-2.4, the
   chunk RMS dBFS the facade already computes) to 0…1 — floor −60 dBFS ⇒ 0,
   0 dBFS ⇒ 1, linear in dB — with attack 0.5 / release 0.15 smoothing per
   frame. **In LIVE MIC mode the meter is the real level; in DEMO mode it keeps
   the labelled mock wobble** (the row says "SIMULATED input level", so a
   simulation is never mistaken for a reading). The ribbon's pitch readout was
   always the real capture; now the meter agrees with it.
6. **Headphone banner**: with no headphones connected (granted state) → orange
   speaker guidance banner; plug in wired/BT headphones → banner disappears
   (route-change observer).
7. **Interruption**: start a phone call (or Siri) while the tuner is up →
   "Audio paused — interrupted" banner; end call → auto-resume note or
   [Resume] per the .shouldResume option.
8. **VoiceOver**: focus the ribbon → spoken state ≤ 1 Hz ("E3, 23 cents flat,
   sing higher" / "unvoiced"). Dynamic Type largest: all text scales, readout
   never overlaps chips. Dark mode: palette flips. Reduce Motion: center
   snapping instead of glide.
9. **Debug screen** (Settings → Developer → Live pitch debug): RTF EMA + worst
   vs the ≤ 0.3 §8 target line — **J-105: this now measures the REAL ribbon**
   (RibbonEngine MPM/YIN via `ribbonFrame`, hop-aligned silence input, honest
   unvoiced strips — record the number in QUEUE LOG for BENCHMARKS.md; Paul's
   A14 reading). Identity rows show the C-6.0 sources: ribbon `RIBBON_MPM_YIN ·
   0 ms · live`, grading `SWIFTF0 · 176 ms · post-hoc`; `frame engine_id` /
   `frame lookahead_ms` read off the real frames (`RIBBON_MPM_YIN` / `0`).
   hz/confidence/loudness strips move (unvoiced = flat-zero lines until real
   capture wires in, X-011a), device/thermal rows.
10. **Airplane mode ON → kill → relaunch**: everything above still works (no
    network, no prompts).
11. Log PASS/FAIL per step + RTF/latency-feel notes in QUEUE LOG (L-103 gate
    evidence).

### 10.2 M2 device demo checklist (human runs at the M2 gate; import → mixer → storage)

IPA: artifact of the first ALL-GREEN `build-ipa` carrying the M2 Jess lane
(≥ J-202/J-205 merge).

> **GATE RULE (Leto, 2026-11-22T21:55Z — binding on this checklist): the MOCK
> path does NOT satisfy the M2 gate.** The demo MUST run the REAL engine
> (J-208's swap seam + P-204's assembled bundle): the L-204 AC says "import a
> real SDA FLAC → stems → mixer", and a scripted mock demo would be a D-12
> honesty failure at the gate (the mock cannot separate a real FLAC). The
> mock path stays valid for UI regression only, never for the gate. The import
> screen states which engine ran, so a mock run cannot be mistaken for a
> real one: it reads **"DEMO ENGINE (mock) — no real separation was run."**

0. **One-time model download (NEW — before step 1).** The separation weights
   (htdemucs fp16 ggml, 84 MB) are fetched ONCE, verified against the
   manifest's SHA256, and cached; after that the app works in airplane mode
   forever (AGENTS §0 rail — download once, then offline).
   - Path: Settings → Models → "One-time downloads" → **Download** (J-207).
     The screen states the outcome honestly: "Downloaded and verified — cached
     on this device." / a checksum mismatch says so and caches NOTHING.
   - **Fallback (only if the download path is not in the build):** the human
     places the ggml file in the app's Files container and taps "Use file from
     Files" — the checksum is still verified. The gate EXPECTS the download
     path.
   - **Then turn AIRPLANE MODE ON and leave it on for the rest of the demo.**
   - The import sheet must show the **"Real engine (htdemucs fp16)"** badge
     (J-208). A "DEMO ENGINE (mock)" badge means the demo is not a gate demo.
   - **CHECK THE BADGE BEFORE YOU IMPORT (as-built, session 6):** the import
     sheet's setup screen now states what the NEXT import will do, before it
     runs — **"Real engine (htdemucs fp16) — ready."** when the engine is in
     the build and the weights are on the device; **"… the model is not on this
     device yet (Settings → Models)."** when only the weights are missing; and
     the mock line when this build has no real engine. After the import the
     badge switches to the engine that ACTUALLY ran (the same words as before).
     So the human can verify the demo will run the real path *before* the
     first import, and a mock build can never pass as a real one.
1. **Import a real SDA FLAC** (a short hymn, airplane mode ON): Library (+) →
   Files picker (FLAC selectable) → Import sheet shows title prefilled.
2. **Staged progress**: the three C-8 stages light in order — Decode ✓ →
   Separating (chunk detail, e.g. "chunk 7/40") → Assembling — fraction
   strictly rising, no jumps backward.
   **2b. RECORD THE DEVICE NUMBERS (J-206 surface — the L-204 AC's
   "RSS/thermal/RTF from device" and the human's P-603 ask).** The done
   screen shows one copyable line; write it into the QUEUE LOG VERBATIM (it
   feeds BENCHMARKS §6 / the M2 gate row):
   `Separation <m:ss> for <m:ss> source → RTF <n.nn>× · peak RSS <n> MB · thermal <start>→<end>`
   - separation wall-time, source duration, computed separation RTF
     (wall-time ÷ source duration — RTF < 1.0 = faster than real time);
   - **peak resident footprint** during the import (Darwin `task_info`
     phys_footprint — the §8 budget is peak RSS < 1.5 GB during separation);
   - **thermal state at the start and at the end** of the separation pass.
   - **What "separation wall-time" means (as-built, session 7):** the time
     between the FIRST "Separating" stage event and the FIRST "Assembling"
     stage event — the separation pass itself, EXCLUDING the decode before it
     and the ALAC assembly after it. The stage stream is the only signal the
     app and the engine share, so the number means the same thing whichever
     engine ran.
   - Honest readings: an unsampled peak reads "not sampled" (never 0 MB); an
     unknown RTF reads "—" (never "0.00×"). The live "Peak memory so far"
     line is visible during the import.
3. **Cancel integrity**: start a second import, cancel mid-separation → sheet
   resets; Library shows NO new song; Settings → Storage shows no growth from
   the cancelled run (stray `*.tmp` absent — C-2.2).
4. **Stems appear**: song row shows parts chips + a cappella/backed chip +
   provenance line (filename · date · size). **No conf % chip on an M2
   bundle** — a two-stem bundle carries no note tracks, so the confidence
   value is undefined (C-2.1 sets it to 0.0 when there are none); the chip is
   omitted rather than showing a false amber "conf 0%". The chip appears from
   M3 on, when note tracks exist (amber < 60%).
   [P: two-stem bundle with INSTRUMENTAL when source has backing.]
5. **Inspector**: Import section (source/added/size), Tuning section shows the
   D-22 estimate ("+32c sharp — reference adjusted" when P-207 landed; a
   manifest with no usable estimate shows the honest "— (no usable estimate in
   this manifest)" line — v0-era, or a v1.x manifest whose estimate is
   missing/out-of-range, with the V14/V15 violation named in Validation),
   per-file V-rules PASS.
6. **Mixer solo/focus/mute/loop** (J-203; skip if not merged at demo time):
   open mixer → focus preset default (target unity, others −12 dB — "others
   quieter", never "solo"); MUTE mutes; SOLO isolates honestly (label copy);
   seek is instant; region loop (A/B) holds.
6b. **Background + lock-screen transport** (J-203; the `audio` background
   mode ships since M0 — X-021 was stale): start
   playback → background the app (home screen, then lock) → audio continues;
   lock-screen controls appear (title/pause/seek) and respond. If the built
   plist ever lost the `audio` background mode, the mixer shows the honest
   foreground-only notice instead (runtime drift guard).
7. **Storage usage**: Settings → Storage shows per-song + total; delete the
   imported song (swipe + confirm) → total drops by the song's shown size;
   original file in Files untouched.
8. **Tuning override persists** (J-205): inspector → Force A440 → leave →
   return: selection still Force A440; chip reflects resolved offset.
9. **Airplane mode ON → kill → relaunch**: Library rows, index overrides, and
   storage totals all survive (index persistence).
10. VoiceOver spot-check one imported row (a cappella state, size, verdict) +
    one mixer fader label. Dynamic type largest: rows wrap, no clipping.
11. Log PASS/FAIL per step in QUEUE LOG (L-203/L-20x gate evidence) — plus
    the step-2b numbers line, verbatim.

## 11. Addendum A — as-built UX patterns & forward specs (Jess)

### A.1 M2 interaction patterns (as-built, with reasoning — reuse in M3+)

1. **Live-first, background-completion imports.** The import sheet is a
   blocking, foreground UX (staged progress, cancel). Backgrounding keeps the
   Task running with an honest hint instead of pausing — a killed app leaves
   only a `*.tmp` staging dir (C-2.2) that scan ignores and Settings can
   clean. Reasoning: separation is minutes-long on A14 (AGENTS §8); users
   should be able to leave the screen, but a BGProcessingTask "quality mode"
   (charge-only overnight) arrives with the real engine (P-204) — the mock
   would make the setting a lie (D-12).
2. **Instant seek.** Stems are precomputed files; seek = player node offset
   (J-203), never re-decode. No spinner on the transport. Reasoning: bleed-
   honest focus mixing makes users re-check parts frequently; every 100 ms of
   seek friction kills the sing-along loop.
3. **~15 ms gain glides.** Fader/mute/focus changes ramp linearly over
   ~15 ms — no zipper noise, no clicks, and slow enough to stay under the
   just-noticeable-difference threshold for level, fast enough to feel
   immediate. (J-203 implements with AVAudioEngine mixer output gain ramps.)
4. **LRU stem cache with a user-visible budget.** Bundles live in
   Application Support and count against the Storage screen's total; "cache
   limit + delete" UI ships in J-204 with honest per-song bytes
   (BundleStore.bytesOnDisk) — never silent eviction of user-imported bundles
   (only derived caches may auto-evict). Reasoning: re-import costs minutes;
   silent data loss is the one thing an offline-first app must never do.
5. **Focus mix, not hard solo (D-12 bleed honesty).** The default preset
   attenuates other lanes −12 dB (configurable) instead of muting: separation
   bleeds, so a "solo" that promised isolation would lie. Labels say "others
   quieter". A true MUTE exists per lane, and SOLO is labeled honestly.

### A.2.4 Notation display forward spec (M3/M5, J-501/J-502 — so it isn't re-designed)

Static engraved pages + a moving play line, NOT a scrolling staff:

- **Layout:** static page(s) engraved from `score.musicxml` (C-2 optional) or
  the NoteTrack-derived lead sheet (M3+). System breaks fixed at engrave
  time; the page turn splits **half** (top system(s) stay, bottom system(s)
  become the next page's top) so the eye never jumps mid-phrase.
- **Moving line:** a vertical cursor line interpolates by time between note
  x-positions (no reflow during playback). Notehead highlight for the current
  note; sung-note coloring (in-tune/flat/sharp) lands with M4 grading.
- **Click-note-to-seek:** tapping any notehead seeks the transport to that
  note's `start_s` (C-4 beat↔seconds mapping; same math as UltraStar import).
- **Drag-to-region-loop:** dragging along a system selects a beat range →
  A/B loop handles for the transport (J-203's region-loop, notation entry
  point). Cancel by tapping outside the range.
- **Arrows transpose:** ↑/↓ (or two buttons) transpose the DISPLAYED score
  and the reference tracks in semitones (reference transpose only — audio
  byte-true, D-22 sibling rule); persisted per song next to the tuning
  override; range-clamped so part ranges (C-6.1) stay singable.
- **Symbols:** treat this display as STUDY-ONLY-reimplementation territory —
  render with our own Canvas drawing (no OSMD/Verovio link: LGPL — AGENTS §9).
  data model stays ours: {start_s, midi, duration, voice, page, x, y}.

---

## 12. M4 forward spec — grading consumes the M2 + M3 outputs (Jess, M3 close)

**WHY THIS SECTION EXISTS:** M3 shipped the two inputs M4 grades against —
the **tuning reference** (M2, D-22, `tuning_cents`) and the **track the
grader reads** (M3: the correction overlay, the score-informed track, or the
heuristic track — CONTRACTS v1.1 **C-14**). §5.4 tells the story; this section
fixes the INPUT ORDER, the HONESTY SURFACE, the C-10 metadata rule and the
absence rule, so J-401 is implemented without re-deciding any of it.

### 12.1 The grading input order (C-14 — binding, not a preference)

```
1. THE CORRECTION OVERLAY (C-11)        → the user's corrections WIN, always.
2. else THE SCORE-INFORMED TRACK (C-13) → only if BOTH:
      · alignment confidence ≥ 0.70, AND
      · the alignment IMPROVED the note agreement (strictly better than the
        raw score's agreement with the detected notes).
3. else THE HEURISTIC TRACK              → and the UI MUST say "heuristic" and
        report the CONFIRMED / PROVISIONAL / UNASSIGNED split.
```

**THE UI OBLIGATIONS (C-14 rule 3 — the UI must say it):**

- **Heuristic case:** the session's reference line reads *"Heuristic — the
  detected notes, not the score"*, and the band split is visible **before**
  the first phrase: confirmed / provisional / unassigned counts.
- **Score-informed case:** the reference line names the score, the alignment
  confidence, and the before→after agreement — the score is never presented
  as more reliable than the number says.
- **Overlay case:** the reference line names the user's corrections; the
  score is still shown for comparison, but it is **not** what is graded.
- **UNASSIGNED notes (c < 0.50) are NOT graded by default.** They are
  visible in the roll, dimmed, and the session says how many were held back.
  Force-assigning them is a user action (J-302), not a default.

### 12.2 The tuning reference (M2, D-22) joins the grade

`manifest.tuning_cents` (C-2.1, required since v1.0) is the recording's
offset from A440. **It offsets the REFERENCE, never the audio** (D-22: the
stored audio stays byte-true).

- The grading reference's pitch is compared against the **tuning-adjusted**
  reference, so a recording 30 ¢ sharp is not graded as if every note were
  30 ¢ off.
- The user's override (Recording / Force A440 / Manual, J-205) wins over the
  detected estimate; the session shows which one is in force.
- **Absence:** a v0-era manifest with no `tuning_cents` ⇒ the session says
  *"tuning reference unknown — grades assume A440"* and grades anyway. It is
  never a validation error and never blocks a session (the ABSENCE RULE,
  §12.4).

### 12.3 The session flow (M4) — unchanged in shape, richer in truth

The state machine is §5.4's (READY → COUNT-IN → ACTIVE → PAUSED →
PHRASE-END → DONE). What M4 adds on top:

- **READY** shows the **reference line** (§12.1) and the band split BEFORE
  the count-in, so the singer knows what they are being graded against.
- **ACTIVE** grades against the C-14 track; the live cursor and the
  reference bars are the same components as the M1 ribbon (§3.9) — the
  ribbon never re-designs, only its input changes.
- **PHRASE-END** micro-banner: phrase score + the worst note.
- **DONE** → the results screen (§6.3).

**LATENCY COMPENSATION (§5.8, J-403):** the compensation offset is applied to
the **scoring alignment only** — `GradingConfig.latencyOffsetMs` shifts the
live pitch frames against the reference note times before coverage/hit math.
The ribbon does **not** shift (visual honesty). The session carries a
latency badge: calibrated `±N ms` / uncalibrated / manual override. A
**manual slider always wins** over the loopback measurement, and it is
persisted per device (never in the bundle).

### 12.4 The heatmap + retry of weak phrases

- **Heatmap:** one cell per reference note, in time order, coloured by
  hit / deviation band. Tap a cell → Note Detail (§6.1) — the same sheet the
  M3 piano roll's note sheet uses, so the vocabulary is shared.
- **Retry weak phrases:** the results screen lists the ≤ 3 weakest phrases;
  **[Retry weak phrases]** queues ONLY those phrases (score < threshold) and
  re-runs the session in ACTIVE from the first queued phrase's bar start,
  with the count-in intact. **[Retry all]** re-runs the whole song.
- **Retry keeps the reference:** the reference track is re-read through C-14
  at retry time (a correction made since the first attempt applies).

### 12.5 C-10's OPTIONAL metadata + the ABSENCE RULE (binding)

C-10 adds optional per-note and per-file metadata to `notes/<PART>.json`:
`unison`, `salience`, `assignmentBand`, per-phrase `partPresence`,
`assignmentSummary`, per-track `engineVersion`.

- **PREFER the file's metadata when it is present.** When `assignmentBand` is
  present, the session's band split comes from the file, not from a local
  re-derivation.
- **WHEN IT IS ABSENT, behave EXACTLY as before v1.1.** The band is derived
  from `confidence` at D-41's thresholds (≥ 0.80 confirmed / 0.50–0.80
  provisional / < 0.50 unassigned). This is the app's current behaviour and
  it is CORRECT today — the metadata only ever makes the app MORE accurate.
- **Absence is NEVER an error:** absent metadata never fails a bundle, never
  fails an import, never fails a session, and never hides a note.
  `salience` is a DISPLAY/ANALYSIS hint — it never silently filters a note
  out of grading and never changes WHICH notes are graded.
- **`confidence` is NOT redefined** (C-2.3) — C-10 adds `assignmentBand`
  BESIDE it. A file whose `assignmentBand` disagrees with its `confidence`
  is a CONTRACT VIOLATION and is REPORTED (V18), never silently repaired.
- **A v0.0/v1.0 note file stays valid forever.**

### 12.6 The engine swap for M4 (the one place)

The grader consumes `[Part: NoteTrack]` — the same type the M3 piano roll
consumes — so Paul's real note tracks (P-305) swap in with **zero UI change**.
The C-14 order, the band split, the tuning offset and the heatmap are all
computed in **pure Swift in `Tests/Logic/Sources/PitchLogic`** (J-401), unit-
tested in `Tests/Logic/Tests/PitchLogicTests`, with no audio hardware and no
engine dependency — the same shape as J-302's overlay resolver, J-303's
codec and J-304's score review.

### 12.7 The scoring engine AS BUILT (J-401, M4) — the formulas, honestly

J-401 LANDED (Tests/Logic/Sources/PitchLogic/Scoring/, docker 446/446). The
contract (v1.2 C-18/C-19/C-20, D-54) pins the SHAPES and bounds; these are the
implementation formulas the suite pins, so the UI copy can say what a grade
means:

- **Reference pitch** = `100·midi' + cents_ref + tuningCents` where
  `midi' = midi + transpositionSemitones` (C-20 §1/§3). A faithful singer of a
  ±35c recording grades ≈ 0 deviation — the detuned fixtures pin it, and the
  tuning-ignored failure (−35c "flat") is pinned as FORBIDDEN behavior.
- **Frame → note:** a live frame captured at `t` belongs to the note covering
  `t − latencyOffset_ms` (C-20 §4; ≥ 0 = live is LATE). Frames below
  `breathGate_db` (default −60 dB) are UNVOICED — a breath is silence.
- **Mean-centered vibrato (C-19):** the note's CENTER = mean cents deviation
  of the SCORED frames (voiced, past the `onsetGrace_ms` window — the sung
  glide is physiology). `centsDeviation` = the center. A frame is IN TUNE when
  `|center| ≤ toleranceCents` AND `|dev − center| ≤ vibratoExtentCents`.
- **hit** = center inside the tolerance AND coverage ≥ 0.5 (`minCoverageForHit`).
  A note with frames but nothing sung (every frame below the gate) is
  **hit = false — a MISS, not a pitch error**; a note whose span has NO frames
  at all is **notAssessable "noLiveFrames"**; an UNASSIGNED note is
  **notAssessable "unassigned"** — both VISIBLE (D-54 §1), never silent.
- **coverage** = voiced frames × 16 ms / note duration, clamped [0, 1].
  **sustain_ms** = the longest continuous in-tune run (grid-adjacent), clamped
  to the note's duration. **timing** = full credit when the first voiced frame
  lands within the grace; beyond it, `1 − (lateness − grace)/duration`.
- **Note score** = `w_pitch·pitch + w_timing·timing + w_sustain·sustain`
  (C-19's weights, sum-checked), golden notes × `goldenNoteBonus`. Phrase and
  session accuracy are duration-weighted means over GRADED notes, clamped
  [0, 1]; steady/transition split per D-54 §4 (50 ms window), `null` when a
  class has no graded members (encoded explicitly — the split "says so").
- **Grade bands (pinned):** A ≥ 0.90, B ≥ 0.75, C ≥ 0.60, D ≥ 0.40, else F
  (no "E"). No graded notes at all ⇒ NO grade (never a grade of an empty set).
- **Phrases:** the C-10 `partPresence` spans when present, else notes split at
  ≥ 1.0 s gaps; a phrase with no graded members is OMITTED from perPhrase.
- **WHO SUPPLIES WHAT (the J-402 caller contract):** the caller composes the
  C-14 reference (overlay → score-informed → heuristic) and passes it IN — the
  grader never re-derives the choice, it only RECORDS it
  (`gradingReference.source`). The C-20 environment (latency/transposition/
  tempo/tuning) is caller-supplied; the latency offset's home is DEVICE-LOCAL
  (C-20 §4 + J-403), not `GradingConfig` (§12.3's pre-v1.2 sketch is superseded
  by the ratified contract — the session records the APPLIED value).
- **HONESTY LIMITS (AGENTS §11, unchanged):** every accuracy number this
  engine produces is SYNTHETIC (D-54 §5) — the 11 fixtures are synthetic, no
  real acapella exists in the repo, and nothing here is device-verified. The
  grade measures the singer against the COMPOSED reference, which on an
  uncorrected bundle is a HEURISTIC assignment with real bleed — the session
  UI must say which reference graded (C-14) and carry the band split.

### 13. M5 forward spec — theory & ear training REUSE the grading core (Jess)

So M5 does not fork the scoring math:

- **Ear training / chord completion (J-504) grades through J-401's engine, not
  a second one.** The exercise builds a reference `NoteTrack` (the chord's
  missing voice, possibly octave/interval-variant) and feeds the sung frames
  through `SessionGrader.grade` with the exercise's C-19 config; the JI/ET
  toggle (barbershop JI: maj3 −14c, 5th +2c, dom7 −31c) enters as
  `cents_ref` on the exercise's reference notes — the SAME reference-pitch
  path grading already uses, and `tuningCents` stays 0 for synthesized
  exercises unless the source recording is real.
- **The correction overlay is the exercise's answer key, not a user override:**
  exercises construct the reference directly and report
  `gradingReference.source` honestly (an exercise is a CONSTRUCTED reference —
  the UI must not present it as engine-detected).
- **The drill loop reuses the session flow's state machine** (§5.4/§12.3) with
  a one-phrase session; the heatmap and retry-weak-phrase machinery (§12.4)
  work unchanged on a 1–2 note "track".
- **Theory view (J-501/J-502) shares vocabulary only** (Part, NoteTrack,
  PitchMath) — no grading dependency; notation highlight sync consumes the
  same phrase spans (C-10 `partPresence` / bar-aligned) the grader groups by.
