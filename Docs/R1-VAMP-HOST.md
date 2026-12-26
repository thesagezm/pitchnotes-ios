# R1-VAMP-HOST.md — the static Vamp host (R-08)

**Task:** R-08 — *VAMP HOST (static)*.
**Lane:** Leto, under D-67's bounded solo deviation (R1 only).
**Status:** the host runs a plugin end to end and its CSV is **byte-identical**
to the SDK's own BSD reference host on the same input and parameters. The
C ABI bridge is **compiled with the app target's own flags, run, and put
under three sanitizers on Linux** (§10 — it had never been run before
2026-12-26, and the first run found a heap use-after-free).

---

## 1. Why a host at all

R1's accuracy rescue needs a **second opinion on the SONG side**: several
strong note estimators live in the Vamp ecosystem (Silvet, pYIN, Melodia, NNLS
Chroma, …), and R-22 will rule which of them earns a place in the app.

The obstacle is structural: **iOS forbids loading arbitrary dynamic code.**
The SDK's own host (`vamp-hostsdk/PluginLoader`) `dlopen`s a plugin by name
out of `VAMP_PATH`, so it cannot ship and cannot be the on-device path at all.

R-08's answer is a **STATIC PLUGIN REGISTRY**: each plugin's
`vampGetPluginDescriptor` function pointer is compiled into the app, and the
host calls `vampGetPluginDescriptor(VAMP_API_VERSION, index)` directly —
exactly the symbol the Vamp API documents as *"the only symbol a Vamp plugin
actually needs to export from its shared object"*.

---

## 2. What is in the repository

```
Engine/VampHost/
├── include/VampHost.h              the host's API (raw C API + contract types)
├── include/VampPluginRegistry.h    the registry entry type
├── src/VampHost.cpp                the host: blocks, steps, features, CSV
├── src/VampPluginRegistry.cpp      THE REGISTRY TABLE (licence + conversions)
├── VampHostBridge.h / .cpp         the C ABI the Swift side calls
├── VampHostBridge.swift            the Swift seam (VampHost, VampRunResult, …)
├── module.modulemap                the `VampHostShim` C module for Swift
├── plugins/PitchTestPlugin/        a ship-safe (MIT) test plugin
├── tools/                          WavFile, the CLI, the fixture generator
└── tests/
    ├── run-parity-test.sh          THE PROOF (our host vs the SDK's host,
    │                              and the C ABI bridge compiled + run)
    ├── bridge-smoke.cpp            drives the bridge as the Swift seam does
    └── reference-host/sndfile-shim/ a libsndfile-API shim for the oracle
vendor/vamp-plugin-sdk/             the BSD public C header (vamp/vamp.h) + COPYING
```

**The plugin used for the proof is our own** (`PitchTestPlugin`, MIT): a
normalised-autocorrelation pitch track and a note tracker. It exists so the
whole path — descriptor → blocks → features → contract types → CSV — is
provable on Linux, macOS and iOS **without any copyleft code in the tree**.

---

## 3. The API surface (what the host reproduces)

The host speaks the **raw C API** (`vamp/vamp.h`), not the SDK's C++ wrapper
layer. The semantics it reproduces were read out of the SDK's own sources at
the pinned commit:

* **Block / step.** The plugin's preferred sizes; block `0` → `1024`; step `0`
  → the block (half the block for a frequency-domain plugin); a step larger
  than the block grows the block. The feed **shifts** by one step each time
  (`memmove`), so the plugin sees its preferred overlap.
* **The end of the audio.** After the samples run out, `blockSize / stepSize -
  1` further zero-padded steps are fed (at least one), then
  `getRemainingFeatures` is called **once**.
* **Channels.** The SDK's `PluginChannelAdapter` policy: a **mono** plugin gets
  the **mean** of the source channels; a mono source is **duplicated** across
  the plugin's channels; too few channels get **silence**; too many are
  **discarded**.
* **Features.** `process()` returns a `VampFeatureList*` that is an **array of
  lists, one per output**; within a list the v2 durations follow the v1
  features; the host releases the output descriptors and the feature list.
* **The CSV.** `<timestamp>[,<duration>]: <value>… <label>`, one line per
  feature, with the SDK's `RealTime` timestamp format.

> **The nine-zero quirk.** The SDK's `RealTime::operator<<` prints the literal
> `"00000000"` for a zero nanosecond and **then always prints the nanosecond
> value**, so a zero nanosecond renders as **nine** zeros (` 0.000000000`),
> not eight. Getting this wrong shifts every first CSV line by one character
> — it was the first byte-level difference the parity test found.

---

## 4. The parity proof — what was actually compared

**The oracle is the SDK's own BSD reference host, `vamp-simple-host`, built
OUT OF TREE from a fresh checkout of the pinned upstream commit
`44c2487763eb248a933e9eff9169cfadee375009`.**

**Sonic Annotator is NOT the oracle, and this is stated rather than glossed
over.** Sonic Annotator is a Qt application that is **not installed on the
build machines** and is itself GPL, so it cannot be the automated oracle here.
It drives the **same `PluginHostAdapter` layer** the reference host does, so
the reference host is the closest honest substitute available on a headless
runner.

* **What IS claimed:** our static host's CSV is **byte-identical** to the SDK's
  reference host's CSV, for the same plugin, the same input file and the same
  parameters.
* **What is NOT claimed:** that Sonic Annotator's *own* export format was
  compared byte-for-byte — its CSV writer may add its own headers or columns.

### The measured result

`Engine/VampHost/tests/run-parity-test.sh` (run locally on this Linux box and
in CI's `vamp-host-spike` job):

| comparison | result |
|---|---|
| `pitch` output CSV | **identical**, 90 lines (`diff` empty) |
| `notes` output CSV | **identical**, 3 lines (`diff` empty) |
| `pitch-bias=12`, `confidence-scale=0.5` | **identical** CSVs for both outputs (R-09) |
| `bias-unit=1` + `pitch-bias=1` (two knobs, one **quantized** with value names) | **identical** CSVs for both outputs; the notes are **81 / 84 / 88** — exactly the `pitch-bias=12` notes |
| contract conversion | the synthetic A4/C5/E5 fixture → MIDI **69 / 72 / 76** |
| commercial exclusion | a flagless build lists **no** plugin; a flagless **bridge** carries **0** `pitchnotes_vamp` symbols |
| the C ABI bridge, compiled with the app target's own flags | builds; **9** exported `pitchnotes_vamp` symbols |
| the bridge, **run** (`tests/bridge-smoke.cpp`) | **PASSED**: the list, the declarations, a parameterised run, the values the plugin reports back, every error path, 8 threads × 6 rounds of overlapping calls, release |
| the bridge under AddressSanitizer + UBSan + LeakSanitizer | **nothing reported** |
| the bridge under ThreadSanitizer | **no race** in the same 8 threads × 6 rounds |

All of the above is one script, about **two minutes** on the Linux dev box
with an existing SDK checkout (116–120 s across the local runs; the CI job's
bound is 15 minutes). Run against the pre-fix tree of §10, the same script
is **red in 70 s**.

The first lines of the two CSVs (identical in both):

```
 0.000000000: 441 0.99469
 0.023219955: 441 0.999898
 0.046439909: 441 0.999899
```

```
 0.000000000, 0.603718821: 69 A4
 0.719818594, 0.650158730: 72 C5
 1.462857143, 0.835918367: 76 E5
```

### The oracle's build

The reference host needs libsndfile, whose **development headers are not
installed** on the runners. Rather than install a system package, the repo
carries a small, clearly-labelled **libsndfile-API shim** over the repo's own
WAV reader (`tests/reference-host/sndfile-shim/`). It is **our** code: no
libsndfile source is copied and none is linked. The SDK's own BSD sources are
compiled **out of tree** from the pinned checkout and never enter this
repository.

---

## 5. The commercial exclusion (D-68 §1)

The whole research stack sits behind `PERSONAL_RESEARCH_STACK`, and the
exclusion is a **flip, not a rip-out**:

* **Swift:** `SWIFT_ACTIVE_COMPILATION_CONDITIONS` on the app target.
* **C/C++:** `GCC_PREPROCESSOR_DEFINITIONS` — a Swift compilation condition
  does **not** reach `.cpp`/`.c` files, so the C side needs its own.

With the flag off, the registry table is **empty**, so **nothing in the
binary can reach a plugin**. (The MIT test plugin's own object is still
compiled and linked in that configuration — `project.yml` lists it
unconditionally. It is permissive and unreachable. The copyleft plugins are
never in the tree at all, flag or no flag.)

Two independent proofs are kept in CI:

1. **The parity script** builds a second, **flagless** CLI and asserts it
   lists **no** plugin — and compiles the **bridge** without the flag and
   asserts it carries **no** `pitchnotes_vamp` symbol (the Linux half of
   check 2, since 2026-12-26).
2. **`build-ipa`** compiles `VampHostBridge.cpp` **without** the flag and
   asserts with `nm -g` that **no `pitchnotes_vamp` symbol** survives. The
   same step counts the flag declarations (one per language) so a second,
   stray declaration cannot slip in.

And because the Swift seam is guarded by `canImport(VampHostShim)`, a broken
module map would silently compile it away — so `build-ipa` also **proves the
module resolves** (a probe file imports `VampHostShim` unconditionally, so a
failure is a hard "no such module" error) and that the seam **type-checks**
against it.

---

## 6. The licence verdicts (D-73)

| component | licence **as found upstream** | verdict |
|---|---|---|
| `vamp-plugin-sdk` (header only) | BSD-style (`COPYING` verbatim) | **ship-safe** |
| `cannam/silvet` | GNU GPL **v2** (`COPYING` verbatim) | **study-only**, personal build, measured out of tree |
| `c4dm/pyin` | GNU GPL **v2** (`COPYING` verbatim) | **study-only**, personal build, measured out of tree |

Two rules are enforced in the code, not only in the ruling:

* **The licence is part of the registry entry**, and the host **refuses** any
  entry whose licence is empty or `UNKNOWN` — behind the flag or not. A
  compile flag cannot launder an unverified provenance.
* **The GPL plugins are never vendored, never committed and never linked into
  the IPA.** R-09/R-10/R-11 build them in a scratch directory and measure
  them there.

---

## 7. What this host does **not** do (the honest limits)

* **No frequency-domain plugins.** The SDK's input-domain adapter is not
  vendored; such a plugin is refused with a clear error rather than silently
  mis-run.
* **No plugin selection UI.** The Swift seam exposes the plugin list and one
  run call; nothing in the app calls it yet.
* **No device numbers.** Everything measured here is a **Linux dev-box**
  number or a CI-runner number, labelled as such. Nothing in this document is
  an on-device measurement.
* **No accuracy claim.** R-08 proves the *host*, not the *transcription*. The
  note-recall numbers for the Vamp plugins are R-09/R-22's business, measured
  on the real excerpt against the ground truth.

### Plugin parameters — **added by R-09**

The host now carries each plugin's **parameters**, because "tune the
template" is not expressible without them:

* the plugin's **declarations** are read out of its own descriptor
  (`Host::parameterDescriptors`), so the app sees the plugin's real knobs
  (Silvet's `mode`, `instrument` and `finetune`, with its fourteen pack
  names) instead of guessing;
* the settings are applied **after `instantiate` and before `initialise`**,
  exactly as the Vamp API requires ("may only be called before
  initialise");
* an identifier the plugin does not declare is an **error**, never a silent
  no-op — a mistyped knob must not look like a plugin that ignores it;
* the values are read **back from the plugin** with `getParameter`, so a
  plugin that clamps or ignores a value is visible to the caller
  (`appliedParameters`).

The proof is in the parity test: the parameterised runs are **byte-identical**
to the SDK's BSD reference host's CSV (patched out of tree to accept
`-P name=value`), the parameter demonstrably changes the output, `pitch-bias=12`
moves every note up exactly an octave in the note conversion too, and the
host reports back the value the plugin took. See
`Engine/VampHost/tests/run-parity-test.sh` and
`Docs/R1-SILVET.md` §7.

A real plugin's knobs are not all continuous, so the test plugin also
declares a **quantized** one (`bias-unit`: step 1, value names `semitones` /
`octaves`). Its quantization step and value names are carried through the
bridge, and `bias-unit=1` + `pitch-bias=1` is **byte-identical** to the
reference host as well (the table in §4): two knobs, one of them quantized,
applied in either order, giving exactly the `pitch-bias=12` notes.

---

## 8. How to add a plugin

1. Verify the licence **first** (AGENTS §9; D-68 §6) and record it.
2. Permissive → vendor the source under `vendor/` and add it to the app
   target. Copyleft → build it **out of tree** and measure it there; it never
   enters this repository.
3. Give the plugin a **uniquely named descriptor symbol**
   (`vampGetPluginDescriptor_<plugin>`): two plugins exporting the plain
   `vampGetPluginDescriptor` would collide at link time in a static build.
4. Add a registry entry: identifier, descriptor, licence, source URL, the
   D-68 distribution verdict, and the **feature→contract conversion rules**
   (which output holds the MIDI number, which holds the confidence, …). The
   mapping is **declared**, never inferred from a plugin's name.
5. Re-run `Engine/VampHost/tests/run-parity-test.sh` — the new plugin's CSV
   must still be byte-identical to the reference host's.
6. Prove the plugin has **no shared mutable state** (no `static` variable
   that a run writes). The bridge lets two runs overlap on two threads; the
   smoke test holds eight at once under ThreadSanitizer. A plugin that keeps
   its state in a `static` must be made per-instance first, or one run will
   corrupt another's output on device.

---

## 9. The evidence trail

| what | where |
|---|---|
| the host | `Engine/VampHost/src/VampHost.cpp` |
| the registry | `Engine/VampHost/src/VampPluginRegistry.cpp` |
| the C ABI / Swift seam | `Engine/VampHost/VampHostBridge.{h,cpp,swift}` |
| the parity script | `Engine/VampHost/tests/run-parity-test.sh` |
| the bridge, exercised | `Engine/VampHost/tests/bridge-smoke.cpp` (run by the parity script: plain, ASan+UBSan, TSan) |
| the CI job | `.github/workflows/build.yml` → `vamp-host-spike` |
| the exclusion guards | `.github/workflows/build.yml` → `build-ipa` |
| the vendored SDK header | `vendor/vamp-plugin-sdk/` (pinned, SHA-256 in its README) |
| the ruling | `DECISIONS.md` → **D-73** |
| the first measurement on the real excerpt | `Docs/R1-SILVET.md` + `Tests/Spikes/GroundTruth/r09-silvet-*.{json,csv}` |

---

## 10. Defect record — compiled by one job, run by none (found and fixed 2026-12-26)

**What happened.** The bridge (`VampHostBridge.cpp`) and the Swift seam are
compiled for iOS **only** by `build-ipa`'s archive step, a macOS job of up to
45 minutes. The Linux `vamp-host-spike` job compiled and ran the host and the
plugin — but never the bridge. So every compile error in the bridge and the
seam was found by CI, hours apart, and **the bridge had never been run at
all** when R-08 was first marked REVIEW. Three compile errors of three
different kinds each appeared only when a macOS run reached the archive step:

| run @ commit | the error, verbatim |
|---|---|
| `49585551065` @ `15a2666` | `VampPluginRegistry.cpp:29:10: fatal error: 'PitchTestPlugin.h' file not found` |
| `49947716615` @ `2278b2c` | `VampHostBridge.swift:224:21: error: cannot convert value of type 'UInt' to expected argument type 'Int'` |
| `49952924450` @ `a92fa01` | `VampHostBridge.cpp:61:38`, `:73:12`, `:315:47`, `:317:47` — the value-name code's types |

And in the same period macOS runner capacity cancelled that job on most
runs, so a red run usually said nothing at all. In each of the three runs
above, every job that ran apart from the archive was **green**.

**What the first run found.** A **heap use-after-free, on the very first
call**. `pitchnotes_vamp_plugin_info` handed out each string as the
`c_str()` of a `std::string` kept in a `std::vector<std::string>`; the next
`intern()` pushed one more string, the vector **reallocated**, and every
string object **moved**. A short string's buffer lives *inside* the object
(the small-string optimisation), so a pointer handed out a moment earlier now
pointed into freed memory. The Swift seam reads it at once
(`VampHostBridge.swift:114`), so on device the first plugin listing would
have read freed memory. Under ThreadSanitizer the same store was also written
from several threads with no lock.

**The fix.**

* Strings the bridge hands out live in a `std::set<std::string>` —
  **node-based**, so an insertion never moves a string that is already there
  (and it dedupes) — filled under a mutex that is never held across a run.
  The per-plugin value-name tables are built once per plugin under the same
  mutex.
* The test plugin's note label used a buffer that was `static` and therefore
  shared by every instance; it is now the caller's own buffer.

**The controls** (Linux dev box, gcc 13; the pre-fix tree is the committed
bridge at `a92fa01`):

| build | before the fix | after the fix |
|---|---|---|
| plain | `plugin '26 PitchNotes — MIT'`, then `FAIL the test plugin 'pitchtest' is registered` | **PASSED** |
| AddressSanitizer + UBSan | `heap-use-after-free`: allocated at `VampHostBridge.cpp:238`, freed at `:239` | **nothing reported** |
| ThreadSanitizer, 8 threads × 6 rounds | **235** reports in the log when the run was stopped after 386 s, still flooding | **no race** |
| the whole parity script | **red in 70 s** | **green in about 2 min** |

**What now stops it recurring.**

* **Linux, `vamp-host-spike`.** The parity script compiles the bridge **with
  the app target's own flags** (`-std=gnu++17 -DPERSONAL_RESEARCH_STACK=1`
  and the same four include paths), links it into `tests/bridge-smoke.cpp`
  and runs it three times — plain, ASan+UBSan, TSan. It also compiles the
  bridge a second time under strict `-std=c++17`, and once without the flag,
  checking with `nm -g` that no `pitchnotes_vamp` symbol survives. A compile
  error in the bridge is now a **Linux** failure in a two-minute job. A
  ThreadSanitizer that cannot start **fails** the job there instead of
  skipping quietly.
* **macOS, `build-ipa`, before the archive.** Three checks now run as the
  job's first steps, because they need only the checkout and the toolchain:
  the host's sources compile-checked in the personal configuration with the
  target's own include paths; the bridge compiled **without** the flag and
  found to carry no symbol; the Swift seam type-checked against the module
  map. They used to sit **after** the archive and had therefore **never
  executed once**. A broken seam or a broken exclusion is now reported in
  seconds, not after a job of up to 45 minutes.

Both halves were run against the broken sources to prove that they really go
red: the parity script against the pre-fix tree, the macOS compile check
(run locally with g++ in place of clang) against the committed `a92fa01`
bridge — the same four errors CI reported — and against a missing header
search path (`VampPluginRegistry.cpp:29:10`).

**Still provable only on macOS:** that the Swift seam type-checks against the
module map — there is no Swift toolchain on the Linux box.
