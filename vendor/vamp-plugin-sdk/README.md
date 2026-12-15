# vendor/vamp-plugin-sdk — the Vamp plugin API (BSD)

**R-08 (Leto's lane, under D-67's solo deviation).**

This directory holds the **public C API header** of the Vamp plugin
ecosystem, vendored so the repo's own static host can talk to a plugin.

## Provenance

| field | value |
|---|---|
| upstream | `https://github.com/vamp-plugins/vamp-plugin-sdk` |
| pin | commit `44c2487` ("Merge pull request #16 from kxxt/fix") |
| licence | **BSD-style** (see `COPYING`, vendored verbatim) — Chris Cannam 2005–2006, QMUL 2006–2024 |
| vendored files | `vamp/vamp.h` (sha256 `cbaab431257b18ed4edd56863c866ac054261f3af8e355358f2ca31979c69d03`), `COPYING` (sha256 `3795c8af1f90fdef80c4e24e84bf708790acf7ed374950904872445ea86216ca`) |
| vendored by | Leto, 2026-12-15 |

The licence was verified from the upstream tree itself (not from a badge):
`COPYING` is the BSD-style text, and `vamp/vamp.h` carries the same notice
in its header. **BSD is ship-safe under AGENTS §9.**

## WHAT IS HERE, AND WHY ONLY THIS

`vamp/vamp.h` is the whole **plugin-facing C ABI**: the descriptor struct,
the feature structs, and the one symbol a plugin exports
(`vampGetPluginDescriptor`). It is all the repo's host needs in order to
*call* a plugin.

**WHAT IS DELIBERATELY NOT VENDORED:**

* **`vamp-hostsdk/PluginLoader`** — the SDK's dynamic loader. It `dlopen`s a
  `.so`/`.dylib` by name and looks it up in `VAMP_PATH`. **iOS forbids
  loading arbitrary dynamic code**, so a host that depends on `dlopen`
  cannot ship to the App Store and cannot be the shipped path at all.
  R-08's host therefore uses a **STATIC PLUGIN REGISTRY**: each plugin's
  `VampGetPluginDescriptor` function pointer is compiled into the app, and
  the host calls `VampGetPluginDescriptor(VAMP_API_VERSION, index)` directly
  — exactly the symbol the API documents as "the only symbol a Vamp plugin
  actually needs to export".
* **`src/vamp-sdk/` (the C++ `Plugin`/`PluginHostAdapter` layer)** — the SDK's
  convenience wrappers. The repo's host speaks the raw C API, so the
  wrappers are not needed to ship. They are still **used out of tree** as the
  comparison oracle for R-08's parity test (the SDK's own BSD reference
  host `vamp-simple-host`), where they are built from a fresh checkout of
  the pinned upstream commit — never copied into this repository.

## HOW A PLUGIN IS ADDED

A plugin is added to the **static registry**
(`Engine/VampHost/src/VampPluginRegistry.cpp`) by adding its
`vampGetPluginDescriptor` function to the registry table and its source to
the build. The registry entry also carries the plugin's **licence verdict**,
because AGENTS §9 and D-68 §6 require the licence to be known **before** a
plugin is ported:

* **permissive (MIT/BSD/Apache)** → may be vendored and shipped;
* **GPL/AGPL** → may only be built into the **personal** build, behind the
  `PERSONAL_RESEARCH_STACK` condition, and is measured **out of tree**
  (scratch) in R-09/R-10/R-11 — the GPL sources are never committed here;
* **UNKNOWN** → **not shipped** (AGENTS §9's verify-before-use rule).

See `DECISIONS.md` (D-68, and the R-08 entry) and `Docs/R1-VAMP-HOST.md`.
