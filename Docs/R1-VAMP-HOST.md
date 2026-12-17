# R1-VAMP-HOST.md — the static Vamp host (R-08)

**Task:** R-08 — *VAMP HOST (static)*.
**Lane:** Leto, under D-67's bounded solo deviation (R1 only).
**Status:** the host runs a plugin end to end and its CSV is **byte-identical**
to the SDK's own BSD reference host on the same input and parameters.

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
    ├── run-parity-test.sh          THE PROOF (our host vs the SDK's host)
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
| contract conversion | the synthetic A4/C5/E5 fixture → MIDI **69 / 72 / 76** |
| commercial exclusion | a flagless build lists **no** plugin |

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

With the flag off, the registry table is **empty**, so **no plugin descriptor
symbol is linked into the binary** at all.

Two independent proofs are kept in CI:

1. **The parity script** builds a second, **flagless** CLI and asserts it
   lists **no** plugin.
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

---

## 9. The evidence trail

| what | where |
|---|---|
| the host | `Engine/VampHost/src/VampHost.cpp` |
| the registry | `Engine/VampHost/src/VampPluginRegistry.cpp` |
| the C ABI / Swift seam | `Engine/VampHost/VampHostBridge.{h,cpp,swift}` |
| the parity script | `Engine/VampHost/tests/run-parity-test.sh` |
| the CI job | `.github/workflows/build.yml` → `vamp-host-spike` |
| the exclusion guards | `.github/workflows/build.yml` → `build-ipa` |
| the vendored SDK header | `vendor/vamp-plugin-sdk/` (pinned, SHA-256 in its README) |
| the ruling | `DECISIONS.md` → **D-73** |
| the first measurement on the real excerpt | `Docs/R1-SILVET.md` + `Tests/Spikes/GroundTruth/r09-silvet-*.{json,csv}` |
