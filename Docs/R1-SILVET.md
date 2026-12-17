# R1-SILVET.md — Silvet measured on the real excerpt (R-09)

**Task:** R-09 — *SILVET PLUGIN — integrate + tune templates for voices/choir*.
**Lane:** Leto, under D-67's bounded solo deviation (R1 only).
**Status:** Silvet is measured end to end on the real 90–130 s excerpt, over
**all 30 of its own configurations** (2 processing modes × 14 instrument packs
+ 2 fine-tune arms), against the repo's own reference and the repo's own
matcher. **The voice/choir template the task asks for does not exist in
Silvet** and could not be produced inside R1 — §6 says exactly what that
would cost and why it was not the best use of the session.

---

## 1. The licence comes first (D-73)

| | |
|---|---|
| upstream | `https://github.com/cannam/silvet` |
| licence **as found** | GNU GPL **v2** (`COPYING`, verbatim) |
| verdict | **study-only** — personal/research configuration (D-68), never vendored, never committed, never linked into the IPA |

So **no Silvet source, no Silvet template data and no Silvet weights are in
this repository**, and none will be. Silvet was built in a scratch checkout
and measured **out of tree** by the SDK's BSD reference host, patched out of
tree to accept `-P name=value`
(`Engine/VampHost/tests/reference-host/parameter-support.patch`). Only
**numbers** came back.

The `vamp-plugin-sdk` itself is BSD and **is** vendored (header only) — see
`Docs/R1-VAMP-HOST.md` §6.

---

## 2. What was measured

| | |
|---|---|
| input | the **same** 90–130 s window of the same mix the basic-pitch and dettato rows used — `win90_130_bypass.f32.wav`, 22 050 Hz mono, 40.0 s, SHA-256 `17a5e2cd900fc2f23d36ebf53b5a22309f5add8c945919d57f6bf8d7313f6842` — so the rows are comparable |
| reference | the **R-02 annotator proxy** — `Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv`, 346 notes, flattened to a part-agnostic union. **It is not a hand label** (D-71 is open), so every number below is a **proxy number, not an accuracy** |
| matcher | the repo's own `scripts/groundtruth/score.py:match_notes` — same MIDI, onset within ±100 ms, greedy one-to-one in onset order |
| modes | `strict` = the same MIDI (`tol_midi = 0`); `octave` = within an octave (`tol_midi = 12`) |
| coverage | the **R-04** definition — the *estimate's* voiced share of the 40 s window. (A part-agnostic engine has no per-part frame track, so `score.py`'s per-part frame coverage is not available for it.) |
| gate | note recall **≥ 0.80**, voiced-time coverage **≥ 0.90** |
| grid | `mode` ∈ {intensive, live} × `instrument` ∈ {all 14 packs} + `finetune=1` on packs 0 and 13 — **30 runs** |

The driver and the diagnostic are **committed** so the numbers can be
re-derived: `scripts/groundtruth/silvet_sweep.py` and
`scripts/groundtruth/silvet_diagnose.py`. The machine-readable records are
`Tests/Spikes/GroundTruth/r09-silvet-accuracy.json`,
`r09-silvet-sweep.csv` and `r09-silvet-diagnosis.json`.

**The tuning is settled.** The recording sings **+16 cents sharp** of A440
and the proxy's MIDI is "as sung"; Silvet reports the frequency of the
equal-tempered A440 semitone it found. Applying the +16 cents or not gives
**the identical integer semitone for every note** (186/186 in the default
run, 190/190 in the best), so the tuning question cannot explain any of the
numbers below.

---

## 3. The result: the sweep

Sorted by strict F1. The full 30 rows are in `r09-silvet-sweep.csv`.

| configuration | pack | notes | R | P | **F1** | coverage | octave R | octave F1 |
|---|---|---|---|---|---|---|---|---|
| **intensive, pack 9** | **Clarinet** | 190 | 0.225 | 0.411 | **0.291** | 0.868 | 0.364 | 0.470 |
| live, pack 13 | Wind ensemble | 269 | 0.240 | 0.309 | 0.270 | 0.940 | 0.439 | 0.494 |
| intensive, pack 13 | Wind ensemble | 237 | 0.223 | 0.325 | 0.264 | 0.929 | 0.416 | 0.494 |
| intensive, pack 12 | String quartet | 326 | 0.249 | 0.264 | 0.256 | **0.978** | 0.566 | **0.583** |
| live, pack 0 | all instruments | 245 | 0.217 | 0.306 | 0.254 | 0.922 | 0.419 | 0.491 |
| live, pack 1 | Piano | 282 | 0.223 | 0.273 | 0.245 | 0.937 | 0.431 | 0.475 |
| live, pack 12 | String quartet | 369 | 0.240 | 0.225 | 0.232 | 0.964 | 0.549 | 0.531 |
| intensive, pack 1 | Piano | 224 | 0.182 | 0.281 | 0.221 | 0.907 | 0.410 | 0.498 |
| **intensive, pack 0** | **all instruments (Silvet's default)** | 186 | 0.168 | 0.312 | 0.218 | 0.881 | 0.355 | 0.462 |
| intensive, pack 2 | Guitar | 194 | 0.165 | 0.294 | 0.211 | 0.901 | 0.370 | 0.474 |
| intensive, pack 10 | Tenor Sax | 187 | 0.162 | 0.299 | 0.210 | 0.907 | 0.338 | 0.439 |
| intensive, pack 5 | Cello | 219 | 0.171 | 0.269 | 0.209 | 0.923 | 0.379 | 0.464 |
| **intensive + finetune, pack 13** | Wind ensemble | 660 | **0.301** | 0.158 | 0.207 | 0.927 | **0.731** | 0.504 |
| intensive, pack 6 | Horn | 183 | 0.156 | 0.295 | 0.204 | 0.910 | 0.341 | 0.446 |
| intensive + finetune, pack 0 | all instruments | 499 | 0.220 | 0.152 | 0.180 | 0.877 | 0.621 | 0.509 |
| intensive, pack 11 | Bassoon | 165 | 0.127 | 0.267 | 0.172 | 0.911 | 0.298 | 0.403 |
| intensive, pack 8 | Oboe | 192 | 0.124 | 0.224 | 0.160 | 0.934 | 0.355 | 0.457 |
| intensive, pack 4 | Viola | 206 | 0.116 | 0.194 | 0.145 | 0.931 | 0.373 | 0.467 |
| intensive, pack 3 | Violin | 207 | 0.090 | 0.150 | 0.112 | 0.931 | 0.358 | 0.448 |
| intensive, pack 7 | Flute | 146 | 0.078 | 0.185 | 0.110 | 0.972 | 0.249 | 0.350 |

*(the live-mode rows 2–11 are in the CSV; they track the intensive ones
closely and none of them beats the best above.)*

**The honest reading:**

* **0 of 30 configurations reach the gate.** The best strict recall any
  configuration reaches is **0.301** — against a gate of 0.80. The best F1 is
  **0.291**.
* **Silvet does not beat Basic Pitch** on this excerpt in the mode the
  contract needs (the same MIDI). Basic Pitch's best is F1 **0.341** / recall
  0.451 (R-05, same excerpt, same matcher, same reference); dettato's best is
  F1 0.262. Silvet's best strict F1 (0.291) lands **between them**.
* **Under octave equivalence Silvet is competitive**: pack 12 reaches octave
  F1 **0.583** (Basic Pitch 0.556, dettato 0.493) and the fine-tune arm
  reaches octave recall **0.731** (Basic Pitch 0.751). This is the mode the
  R-05 reference-support check says the proxy's tenor range is least
  trustworthy in, so it is **not** a win to bank on.
* **The best configuration is not the default.** Silvet's own default pack
  ("multiple or unknown instruments", all 14 templates at once, max polyphony
  5) is mid-table: F1 0.218. **Clarinet** — a single sustained template —
  is the best strict performer (F1 0.291, and the highest precision of any
  row, 0.411). A narrower template beats a permissive one.
* **`finetune=1` buys recall and pays for it in precision.** Silvet's own
  description of the knob is *"Return pitch estimates at finer than semitone
  resolution… Notes that appear to drift in pitch will be split up into
  shorter notes with individually finer pitches."* It is therefore **not** a
  template change but a **note-splitting** one: the arm emits 660 notes
  instead of 237, which is why it is the only arm that reaches recall 0.301
  (strict) and 0.731 (octave) — and why its precision falls to 0.158. It is
  not a better transcription; it is a denser one.

---

## 4. Why it misses: the pitch is there, the note STRUCTURE is not

The diagnostic (`scripts/groundtruth/silvet_diagnose.py`, record in
`r09-silvet-diagnosis.json`) separates the two ways a note can be missed.

**Pitch presence** — for the default pack, only **27 of the 346** reference
notes have their MIDI *never* emitted by Silvet. The other 319 have a
same-pitch note somewhere. So Silvet is **not** failing to hear the pitches.

**Timing** — and here is the wall:

| | default (pack 0) | best strict (pack 9) | best coverage (pack 12) |
|---|---|---|---|
| nearest same-pitch onset, median gap | **1.44 s** | **0.54 s** | 0.55 s |
| … of the reference notes with a same-pitch candidate, how many are within 100 ms | 60 | 78 | 86 |
| onset error of the pairs that DO match, median | +20 ms | +41 ms | +11 ms |
| Silvet's note length ÷ the reference note's span, median | 0.93 | 0.63 | 1.03 |
| share of the reference span the matched note covers, median | 0.74 | 0.62 | 0.91 |

**When Silvet matches, it matches well** (median onset error 11–41 ms). **It
just does not match often**: the median same-pitch Silvet note is half a
second — and for the default pack, one and a half seconds — away from the
note it should have found.

And it is **not a near-miss onset problem either**: recall against a swept
onset tolerance for the best pack is

| tolerance | ±50 ms | ±100 ms | ±200 ms | ±300 ms | ±500 ms |
|---|---|---|---|---|---|
| recall | 0.139 | **0.225** | 0.292 | 0.318 | 0.353 |
| precision | 0.253 | 0.411 | 0.532 | 0.579 | 0.642 |

— so even a five-times-looser gate only takes recall to 0.35. **Silvet is not
mis-timed; it is finding a different note structure.** It hears the chord and
reports a sustained, smeared polyphony, while the reference is a set of
articulated notes by five separate singers.

This is the same structural mismatch the R-05 stage table found in the
annotator: **a polyphonic, part-agnostic estimator answers a different
question from "what did each singer sing, and when did they start it".**

---

## 5. The CPU cost (Linux dev box — **not** a device number)

| configuration | wall time for 40 s of audio | RTF | peak RSS |
|---|---|---|---|
| intensive, pack 9 (Clarinet) | 10.6 s / 19.2 s (two runs) | **0.26 – 0.48** | **83 292 KB (81 MB)** |
| live, pack 13 (Wind ensemble) | 1.7 s / 2.1 s (two runs) | **0.04 – 0.05** | **26 816 KB (26 MB)** |

(The wall time varies with the dev box's load — the user's own Gradle build
was running during these measurements. The RTF of the *fast* arm is the
number to remember: **Silvet in live mode is about real time.**) **None of
this is an iPhone number**: A14/6 GB figures would have to be measured on
device, and nothing here has been.

---

## 6. The template the task asks for — and what it would cost

**Silvet contains no vocal template.** Its own README says so, and the
measurements agree: the packs are *instrument* templates (piano, guitar,
strings, winds, saxophone, …), and the two that come closest to a choir —
the single sustained **Clarinet** and the **Wind ensemble** — are the two
best rows in the table above. That is the search the task asked for, and
its answer is: **the closest thing to a choir is Clarinet** (best strict F1)
or **Wind ensemble** (best coverage, best octave F1).

**Silvet's own template trainer is MATLAB** (`mirex2012-matlab/`,
`notes/hnmf.m`, `notes/transcriptionMultipleTemplates-annotated.m`) and the
templates are compiled into the plugin through a generated header
(`data/include/templates.h`). There is **no runtime "load a template" path**
in the plugin — its only knobs are `mode`, `instrument` and `finetune`.

So a genuine **voice/choir template** would mean:

1. reimplementing the published shift-invariant EM in **our own** code
   (D-73: the upstream MATLAB is GPL and cannot be copied or vendored),
2. training it on **our own** data — the clean synthetic SATB corpus of
   X-301 is the natural training set, and it is the only training data
   D-73 permits,
3. injecting the resulting template into the plugin's generated header,
   which means **modifying GPL source** — so the result stays **study-only**,
   and can never ship in the app.

That is a research-scale piece of work (the trainer is the hard part, not
the injection), it could not be finished in this session, and — on the
evidence of §3 and §4 — **its expected return is low**: every one of the 14
shipped templates lands between F1 0.11 and 0.29, and the failure mode is
the note *structure*, not the template's spectral match.

**So it is queued as its own row (R-09b), not smuggled into this one.**

---

## 7. What the repository got

The one thing this task genuinely needed from the repo was **the host's
parameter support** — without it, "tune the templates" is not even
expressible. It is now implemented and proved:

* `Engine/VampHost/src/VampHost.cpp` — the parameters are applied **after
  `instantiate` and before `initialise`**, exactly as the Vamp API requires
  ("may only be called before initialise"); an identifier the plugin does
  not declare is an **error**, never a silent no-op; and the values are read
  **back from the plugin** with `getParameter`, so a plugin that clamps or
  ignores a knob is visible instead of hidden.
* `Engine/VampHost/include/VampHost.h`, `VampHostBridge.{h,cpp,swift}` — the
  descriptors, the settings, and the C ABI + Swift seam that carry them.
* `Engine/VampHost/tools/vamp-host-cli.cpp` — `--param name=value` and
  `--params` (which lists a plugin's real knobs, with Silvet's pack names).
* `Engine/VampHost/plugins/PitchTestPlugin/PitchTestPlugin.c` — a ship-safe
  (MIT) test plugin with two knobs, so the feature is proved by CI and not
  only by a GPL plugin that CI may never build.
* `Engine/VampHost/tests/reference-host/parameter-support.patch` — the
  **BSD** reference host, patched **out of tree** (nothing of the SDK is
  copied into the repository), so the parameterised runs are proved against
  the same oracle as the default ones.
* `scripts/groundtruth/silvet_sweep.py`, `scripts/groundtruth/silvet_diagnose.py`
  — the measurement drivers (no Silvet code in them).

The parity proof: the parameterised runs are **byte-identical** to the
patched reference host's CSV on both outputs, the parameter demonstrably
**changes** the output, `pitch-bias=12` moves every note up exactly an
octave in the note conversion too, and the host reports the value the plugin
took. See `Docs/R1-VAMP-HOST.md`.

---

## 8. What is **not** claimed

* **No accuracy claim.** The reference is the R-02 annotator proxy, not a
  hand label (D-71 is open). Every number here is a proxy number.
* **No device numbers.** §5 is a Linux dev box. Nothing was run on an
  iPhone.
* **No shipping claim.** Silvet is GPL-2.0 and **study-only**; none of it
  is in the repository, and none of it can go into the IPA.
* **No claim that the packs are "the templates for a choir".** They are the
  closest shipped instruments, and the measurements, not the naming, say
  which is closest.
* **The 30-row sweep is one excerpt, one reference and one matcher.** It
  ranks configurations on this material; it is not a general verdict on
  Silvet.

---

## 9. The recommendation for R-22

**Silvet does not take the primary slot on this evidence** — it loses to
Basic Pitch in strict mode, and it is GPL-2.0, so it could not ship anyway.
But it is **not discarded**:

* it is the **cheapest** polyphonic estimator measured (live mode, RTF ≈ 0.05,
  26 MB), and it is the only one that reaches octave F1 0.583;
* its failure mode is **specific** — the note structure, not the pitch — so
  it may be **complementary** in a union chain (R-22's union-chain row),
  exactly as R-05 found for dettato;
* it is **tunable in principle** (R-09b), which no other engine in the
  bake-off is.

R-22's table should therefore carry **Silvet at its best strict
configuration (Clarinet, F1 0.291)** and at its best coverage configuration
(String quartet, coverage 0.978), plus the union-chain row — and should
record that the **voice-template question stays open** under R-09b.

---

## 10. The evidence trail

| what | where |
|---|---|
| the sweep record | `Tests/Spikes/GroundTruth/r09-silvet-accuracy.json` |
| the sweep table (30 rows) | `Tests/Spikes/GroundTruth/r09-silvet-sweep.csv` |
| the timing/pitch diagnostic | `Tests/Spikes/GroundTruth/r09-silvet-diagnosis.json` |
| the drivers | `scripts/groundtruth/silvet_sweep.py`, `scripts/groundtruth/silvet_diagnose.py` |
| the reference (the proxy) | `Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv` |
| the matcher | `scripts/groundtruth/score.py` |
| the host's parameter support | `Engine/VampHost/**` and `Docs/R1-VAMP-HOST.md` |
| the licence ruling | `DECISIONS.md` → **D-73**; `Docs/R1-VAMP-HOST.md` §6 |
