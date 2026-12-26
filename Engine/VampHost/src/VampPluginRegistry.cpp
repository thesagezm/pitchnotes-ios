// The STATIC plugin registry's table (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHAT IS IN HERE TODAY: the repo's own test plugin — a ship-safe, MIT-ish
// autocorrelation pitch/note plugin written for R-08, whose only job is to
// make the host's whole path (descriptor → blocks → features → contract
// types → CSV) provable on Linux, macOS and iOS without any copyleft code.
//
// WHAT IS NOT IN HERE (and how it gets in):
//
//   * **Permissive plugins** (MIT/BSD/Apache) are vendored under
//     `vendor/` and added to this table with `distribution = "ship"`.
//
//   * **Copyleft plugins** (Silvet, pYIN, Melodia — GPL) are NEVER vendored
//     and NEVER appear in the shipped IPA.  Under D-68 they may be built
//     into the PERSONAL build behind the `PERSONAL_RESEARCH_STACK`
//     condition, and R-09/R-10/R-11 measure them OUT OF TREE (scratch),
//     where the plugin is a shared object and the registry entry is added by
//     a local, uncommitted build file.  Their registry entries carry
//     `distribution = "personal"` or `"study"`, so the licence stays
//     visible in the shipped code (D-68 §3: the flag governs
//     DISTRIBUTION, not provenance).
//
//   * **An UNKNOWN licence** is refused outright (AGENTS §9).

#include "VampPluginRegistry.h"

#if defined(PERSONAL_RESEARCH_STACK)
#include "PitchTestPlugin.h"
#endif

namespace pitchnotes {
namespace vamp {

namespace {

#if defined(PERSONAL_RESEARCH_STACK)

/// The test plugin's conversions: output 0 is the pitch track, output 1 is
/// the note track.
const FeatureConversion kPitchTestConversions[] = {
    // kind, output, hz, midi, confidence
    {FeatureKind::Pitch, 0, 0, -1, 1},
    {FeatureKind::Note, 1, -1, 0, -1},
};

const PluginRegistration kRegistry[] = {
    {
        /* identifier */ "pitchtest",
        /* descriptor */ vampGetPluginDescriptorPitchNotesTest,
        /* descriptorIndex */ 0,
        /* name */ "PitchNotes Test",
        /* maker */ "PitchNotes",
        /* copyright */ "Copyright (c) 2026 PitchNotes — MIT",
        /* licence */ "MIT",
        /* sourceUrl */ "https://github.com/thesagezm/pitchnotes-ios",
        /* distribution */ "ship",
        /* conversions */ kPitchTestConversions,
        /* conversionCount */ sizeof(kPitchTestConversions) / sizeof(kPitchTestConversions[0]),
    },
};

#else // !PERSONAL_RESEARCH_STACK

// The COMMERCIAL configuration: no plugin is registered at all, so nothing in
// the binary can reach one.  (The MIT test plugin's own object is still LINKED
// in this configuration — the app target compiles it unconditionally — but
// with this table empty no code path calls into it.)  D-68 §1 — the exclusion
// is a flip of the condition, not a rip-out of the sources.
const PluginRegistration kRegistry[] = {};

#endif // PERSONAL_RESEARCH_STACK

} // namespace

const PluginRegistration* registryEntries(size_t* count)
{
    if (count != nullptr) {
        *count = sizeof(kRegistry) / sizeof(kRegistry[0]);
    }
    return kRegistry;
}

} // namespace vamp
} // namespace pitchnotes
