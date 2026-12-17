// VampHost — a STATIC Vamp plugin host (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHY A HOST AT ALL: R1's accuracy rescue needs a second opinion on the
// SONG side.  The Vamp ecosystem (Silvet, pYIN, Melodia, NNLS Chroma, …)
// holds several strong note estimators, but iOS **forbids loading arbitrary
// dynamic code**, so the SDK's own host (`vamp-hostsdk/PluginLoader`, which
// `dlopen`s a plugin by name out of `VAMP_PATH`) cannot ship and cannot be
// the on-device path at all.
//
// WHAT THIS IS: a host that speaks the raw Vamp C API (`vamp/vamp.h`,
// vendored under `vendor/vamp-plugin-sdk/`, BSD) and reaches its plugins
// through a **STATIC REGISTRY** — each plugin's `vampGetPluginDescriptor`
// function pointer is compiled into the app, and the host calls
// `VampGetPluginDescriptor(VAMP_API_VERSION, index)` directly, exactly the
// symbol the API documents as "the only symbol a Vamp plugin actually needs
// to export from its shared object".
//
// WHAT IT DOES NOT DO: it does not `dlopen`, it does not read `VAMP_PATH`,
// it does not run a frequency-domain plugin (the SDK's input-domain adapter
// is NOT vendored — a frequency-domain plugin is refused with a clear
// error), and it does not guess a plugin's licence: every registry entry
// carries its licence verdict (AGENTS §9, D-68 §6 — an UNKNOWN licence is
// not shipped).
//
// THE PARITY TARGET: the CSV this host writes is byte-compatible with the
// SDK's own BSD reference host (`vamp-simple-host`) — the same feature
// layout Sonic Annotator renders.  R-08's parity test builds the reference
// host out of tree and diffs the two CSVs (see `tests/` and
// `Docs/R1-VAMP-HOST.md`).
//
// THE CONVERSIONS: features are also converted into the repo's CONTRACT
// types — `NoteEvent` (a NoteTrack row: start/end seconds, MIDI, confidence)
// and `PitchFrame` (a PitchFrames row: t, hz, confidence) — using the
// per-plugin convention declared in the registry entry, so the mapping is
// declared, never guessed from a plugin's identifier.

#ifndef PITCHNOTES_VAMP_HOST_H
#define PITCHNOTES_VAMP_HOST_H

#include <string>
#include <vector>

extern "C" {
#include "vamp/vamp.h"
}

namespace pitchnotes {
namespace vamp {

/// How a plugin's feature values map onto the repo's contract types.
///
/// The mapping is DECLARED per plugin in the registry (never inferred from
/// a plugin's name): two different plugins both call their note output
/// "notes" and put different things in the value bins.
enum class FeatureKind {
    /// values[hzValueIndex] = frequency in Hz; values[confidenceValueIndex]
    /// (optional) = confidence in [0, 1] → PitchFrame.
    Pitch,
    /// values[midiValueIndex] = MIDI note number; the feature's label (when
    /// present) is the note name; values[confidenceValueIndex] (optional) =
    /// confidence → NoteEvent.  A feature with no duration runs until the
    /// next feature of the same output.
    Note,
    /// No contract conversion — the features are reported as they are.
    Raw,
};

/// One conversion rule: how ONE of a plugin's outputs maps onto the
/// repo's contract types.
struct FeatureConversion {
    /// Pitch (a PitchFrame) or Note (a NoteEvent).
    FeatureKind kind;
    /// Which of the plugin's outputs this rule reads.
    int outputIndex;
    /// Which value bin holds the frequency / MIDI number / confidence.
    /// -1 = "not present in this plugin's features" (for a Note rule, a
    /// MIDI number of -1 means "read it from the feature's label").
    int hzValueIndex;
    int midiValueIndex;
    int confidenceValueIndex;
};

/// One of a plugin's PARAMETER inputs, as the plugin declares it.
///
/// The Vamp API's parameters are a plugin's own knobs — Silvet's template
/// pack and its processing mode, pYIN's thresholds — and the API says a
/// parameter "may only be called before initialise".  The host therefore
/// takes the settings with the RUN, not as separate global state.
struct PluginParameterDescriptor {
    /// The plugin's computer-usable name for the parameter.
    std::string identifier;
    /// The human-readable name, description and unit.
    std::string name;
    std::string description;
    std::string unit;
    float minValue;
    float maxValue;
    float defaultValue;
    /// True when the value is quantized (and `valueNames` then names the
    /// steps, e.g. Silvet's instrument packs).
    bool isQuantized;
    float quantizeStep;
    std::vector<std::string> valueNames;
};

/// One parameter SETTING: the identifier and the value to set.
struct PluginParameterSetting {
    std::string identifier;
    float value;
};

/// One registry entry: a statically linked plugin and everything the app
/// needs to know about it before it runs.
struct PluginRegistration {
    /// The plugin's computer-usable identifier (as in the descriptor).
    const char* identifier;
    /// The plugin's `vampGetPluginDescriptor` — the ONE exported symbol.
    VampGetPluginDescriptorFunction descriptor;
    /// Which plugin of that library this entry names (0 for a single-plugin
    /// library).
    unsigned int descriptorIndex;
    /// Human-readable name, maker, copyright — from the descriptor.
    const char* name;
    const char* maker;
    const char* copyright;
    /// The plugin's LICENCE and its upstream URL.  "UNKNOWN" is refused
    /// (AGENTS §9, D-68 §6).
    const char* licence;
    const char* sourceUrl;
    /// The D-68 distribution verdict: "ship" (permissive), "personal"
    /// (copyleft — the personal build only) or "study" (never shipped).
    const char* distribution;
    /// The feature→contract rules for this plugin's outputs.
    const FeatureConversion* conversions;
    unsigned int conversionCount;
};

/// The plugin's metadata, as the host reports it.
struct PluginInfo {
    std::string identifier;
    std::string name;
    std::string maker;
    std::string copyright;
    std::string licence;
    std::string sourceUrl;
    /// "ship" | "personal" | "study" — the D-68 distribution verdict.
    std::string distribution;
};

/// An output descriptor, copied out of the plugin (the plugin owns the
/// original; the host releases it).
struct OutputDescriptor {
    std::string identifier;
    std::string name;
    std::string description;
    std::string unit;
    /// VampSampleType: 0 = one sample per step, 1 = fixed sample rate,
    /// 2 = variable sample rate.
    int sampleType;
    float sampleRate;
    bool hasFixedBinCount;
    unsigned int binCount;
    bool hasKnownExtents;
    float minValue;
    float maxValue;
    bool hasDuration;
};

/// One feature, copied out of the plugin's feature list.
struct Feature {
    /// Which output this feature belongs to.
    unsigned int outputIndex;
    /// The feature's own timestamp (the plugin sets it; only meaningful
    /// when `hasTimestamp`).
    bool hasTimestamp;
    int timestampSec;
    int timestampNsec;
    /// The feature's duration (Vamp API v2 only).
    bool hasDuration;
    int durationSec;
    int durationNsec;
    std::vector<float> values;
    std::string label;
    /// The audio frame at which the block that produced this feature
    /// started — the fallback timestamp for outputs that do not carry one.
    long blockFrame;
};

/// A NoteTrack row (CONTRACTS.md's `notes/<part>.json` shape).
struct NoteEvent {
    double start_s;
    double end_s;
    int midi;
    float confidence;
};

/// A PitchFrames row (CONTRACTS.md's `pitch/<part>.json` shape).
struct PitchFrame {
    double t;
    double hz;
    float confidence;
};

/// The result of one run.
struct RunResult {
    std::vector<OutputDescriptor> outputs;
    std::vector<Feature> features;
    std::vector<NoteEvent> notes;
    std::vector<PitchFrame> pitchFrames;
    /// The block/step sizes the host used (they come from the plugin).
    unsigned int blockSize;
    unsigned int stepSize;
    /// The number of channels the plugin was actually fed (after the
    /// channel policy).
    unsigned int pluginChannels;
    /// The sample rate the run used (the CSV writer needs it for the
    /// frame-labelled output).
    double sampleRate;
    /// Wall time of the run, in seconds.
    double elapsedSeconds;
    /// The parameters the host applied, with the values the PLUGIN reports
    /// back after the run — so a caller can see what the plugin actually
    /// took, not only what was asked for.
    std::vector<PluginParameterSetting> appliedParameters;
};

/// The host.
class Host {
public:
    /// Every statically registered plugin, in registry order.
    static std::vector<PluginInfo> availablePlugins();

    /// Look a plugin up by identifier.
    static const PluginRegistration* findPlugin(const std::string& identifier);

    /// Run a plugin over the given channels.
    ///
    /// - Parameters:
    ///   - identifier: the plugin's identifier (as in the registry).
    ///   - channels: one vector per channel, all the same length, in
    ///     [-1, 1].
    ///   - sampleRate: the audio's sample rate in Hz.
    ///   - parameters: the plugin's parameter settings.  They are applied
    ///     BEFORE the plugin is initialised, as the Vamp API requires.  An
    ///     identifier the plugin does not declare is an error, not a silent
    ///     no-op.
    ///   - result: the run's output.  Filled on success.
    /// - Returns: true on success; on failure `error` says why.
    static bool run(const std::string& identifier,
                    const std::vector<std::vector<float>>& channels,
                    double sampleRate,
                    const std::vector<PluginParameterSetting>& parameters,
                    RunResult* result,
                    std::string* error);

    /// Run a plugin with its DEFAULT parameters.
    static bool run(const std::string& identifier,
                    const std::vector<std::vector<float>>& channels,
                    double sampleRate,
                    RunResult* result,
                    std::string* error);

    /// The plugin's parameter inputs, as the plugin declares them.
    ///
    /// The declarations are the plugin's own — the host copies them out of
    /// the descriptor, so the app can show the real knobs (Silvet's
    /// instrument packs and its processing mode) instead of guessing.
    static std::vector<PluginParameterDescriptor> parameterDescriptors(
        const std::string& identifier,
        std::string* error);

    /// The feature list as the SDK's reference host writes it: one line per
    /// feature, `<timestamp>[,<duration>]: <value>… <label>`.
    ///
    /// `outputIdentifier` selects the output (empty = the first output);
    /// `useFrames` labels the features with audio frames instead of
    /// seconds.  This is the format the parity test diffs against
    /// `vamp-simple-host`.
    static std::string featuresToCsv(const RunResult& result,
                                     const std::string& outputIdentifier,
                                     bool useFrames);

};

} // namespace vamp
} // namespace pitchnotes

#endif // PITCHNOTES_VAMP_HOST_H
