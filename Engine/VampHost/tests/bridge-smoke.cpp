// R-08/R-09 — the C ABI's SMOKE TEST (LETO's lane, under D-67's solo deviation).
//
// WHY THIS EXISTS
//   The iOS archive failed FOUR TIMES on files that ONLY the app target
//   compiles: `VampHostBridge.swift` (a `size_t` that Swift imports as `Int`,
//   not `UInt`) and `VampHostBridge.cpp` (three type errors in the
//   value-name cache).  The Linux parity job built the CLI, the host and the
//   plugin — but never this bridge — so the FIRST compile of the bridge was
//   a 45-minute macOS job, and every error behind the first one needed
//   another 45-minute job to be seen.
//
// WHAT IT DOES
//   Compiles the bridge with the app target's own flags, links it against
//   the host, the registry and the test plugin, and drives it exactly the
//   way the Swift seam does: the plugin list, the parameter declarations
//   (including a QUANTIZED parameter with VALUE NAMES — the shape of the
//   knob the real plugins expose, and the path where the errors were), a
//   parameterised run, the value the plugin reports back, and every error
//   path.  It also checks that the strings the C ABI hands out stay valid
//   across calls, because that is the promise the Swift seam relies on.
//
// USAGE
//   bridge-smoke <fixture.wav> <expected-plugin-id>
//   (built and run by Engine/VampHost/tests/run-parity-test.sh)

#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "VampHostBridge.h"
#include "tools/WavFile.h"

namespace {

int g_failures = 0;

void check(bool condition, const std::string& what)
{
    if (condition) {
        std::printf("   ok   %s\n", what.c_str());
    } else {
        std::printf("   FAIL %s\n", what.c_str());
        ++g_failures;
    }
}

bool near(float a, float b)
{
    return std::fabs(a - b) < 1e-6f;
}

std::string c(const char* text)
{
    return text != nullptr ? std::string(text) : std::string();
}

// One call's outcome.  The result owns heap arrays, so the struct is
// move-only: a copy would leave two owners and free the arrays twice.  (A
// user-declared destructor suppresses the implicit move constructor, so it
// is written out.)
struct Run {
    PitchnotesVampResult result;
    int32_t status = 0;
    std::string error;
    std::vector<int> midi;
    std::vector<std::pair<std::string, float> > applied;

    Run() { std::memset(&result, 0, sizeof(result)); }
    Run(const Run&) = delete;
    Run& operator=(const Run&) = delete;
    Run(Run&& other)
        : status(other.status),
          error(std::move(other.error)),
          midi(std::move(other.midi)),
          applied(std::move(other.applied))
    {
        result = other.result;
        std::memset(&other.result, 0, sizeof(other.result));
    }
    ~Run() { pitchnotes_vamp_result_free(&result); }
};

// The Swift seam's call: interleaved audio, channel count, frame count,
// sample rate, parallel identifier/value arrays.
Run runPlugin(const std::string& pluginId,
              const std::vector<float>& interleaved,
              int32_t channels,
              double sampleRate,
              const std::vector<std::string>& identifiers,
              const std::vector<float>& values)
{
    Run out;
    std::vector<const char*> idPointers;
    for (size_t i = 0; i < identifiers.size(); ++i) {
        idPointers.push_back(identifiers[i].c_str());
    }
    const int32_t frames = channels > 0
        ? static_cast<int32_t>(interleaved.size() / static_cast<size_t>(channels)) : 0;
    out.status = pitchnotes_vamp_run_with_parameters(
        pluginId.c_str(),
        interleaved.empty() ? nullptr : interleaved.data(),
        channels,
        frames,
        sampleRate,
        idPointers.empty() ? nullptr : idPointers.data(),
        values.empty() ? nullptr : values.data(),
        identifiers.size(),
        &out.result);
    out.error = c(pitchnotes_vamp_last_error());
    for (size_t i = 0; i < out.result.note_count; ++i) {
        out.midi.push_back(static_cast<int>(out.result.notes[i].midi));
    }
    for (size_t i = 0; i < out.result.applied_parameter_count; ++i) {
        out.applied.push_back(std::make_pair(
            c(out.result.applied_parameter_identifiers[i]),
            out.result.applied_parameter_values[i]));
    }
    return out;
}

} // namespace

int main(int argc, char** argv)
{
    if (argc < 3) {
        std::fprintf(stderr, "usage: bridge-smoke <fixture.wav> <plugin-id>\n");
        return 2;
    }
    const std::string fixture = argv[1];
    const std::string pluginId = argv[2];

    // ------------------------------------------------------------ the list
    std::printf("-- the plugin list\n");
    const int32_t count = pitchnotes_vamp_plugin_count();
    check(count >= 1, "at least one plugin is registered");
    bool sawPlugin = false;
    for (int32_t i = 0; i < count; ++i) {
        PitchnotesVampPluginInfo info;
        std::memset(&info, 0, sizeof(info));
        const int32_t status = pitchnotes_vamp_plugin_info(i, &info);
        check(status == PITCHNOTES_VAMP_OK, "plugin " + std::to_string(i) + " reports its info");
        const std::string licence = c(info.licence);
        const std::string distribution = c(info.distribution);
        check(!licence.empty() && licence != "UNKNOWN",
              "plugin '" + c(info.identifier) + "' carries a verified licence (" + licence + ")");
        check(distribution == "ship" || distribution == "personal" || distribution == "study",
              "plugin '" + c(info.identifier) + "' carries a D-68 verdict (" + distribution + ")");
        if (c(info.identifier) == pluginId) sawPlugin = true;
    }
    check(sawPlugin, "the test plugin '" + pluginId + "' is registered");

    // ------------------------------------------------------- the parameters
    std::printf("-- the parameter declarations (as the Swift seam reads them)\n");
    const int32_t parameterCount = pitchnotes_vamp_parameter_count(pluginId.c_str());
    check(parameterCount == 3, "the test plugin declares 3 parameters (got "
                               + std::to_string(parameterCount) + ")");
    check(pitchnotes_vamp_parameter_count("no-such-plugin") == PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN,
          "an unknown plugin's parameter count is the UNKNOWN_PLUGIN error");

    PitchnotesVampParameterDescriptor descriptor;
    std::memset(&descriptor, 0, sizeof(descriptor));
    check(pitchnotes_vamp_parameter_descriptor(pluginId.c_str(), 99, &descriptor)
              == PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT,
          "an out-of-range parameter index is the INVALID_ARGUMENT error");
    check(pitchnotes_vamp_parameter_descriptor("no-such-plugin", 0, &descriptor)
              == PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN,
          "an unknown plugin's parameter descriptor is the UNKNOWN_PLUGIN error");

    std::vector<std::string> identifiers;
    const char** valueNamesPointer = nullptr;
    std::string quantizedNames;
    for (int32_t i = 0; i < parameterCount; ++i) {
        std::memset(&descriptor, 0, sizeof(descriptor));
        const int32_t status =
            pitchnotes_vamp_parameter_descriptor(pluginId.c_str(), i, &descriptor);
        check(status == PITCHNOTES_VAMP_OK, "parameter " + std::to_string(i) + " reports its descriptor");
        identifiers.push_back(c(descriptor.identifier));
        std::string names;
        for (size_t n = 0; n < descriptor.value_name_count; ++n) {
            if (n > 0) names += ", ";
            names += c(descriptor.value_names[n]);
        }
        std::printf("        [%d] %-16s %g .. %g (default %g)%s%s%s\n",
                    i, descriptor.identifier, descriptor.min_value, descriptor.max_value,
                    descriptor.default_value,
                    descriptor.is_quantized ? "  quantized, step " : "",
                    descriptor.is_quantized ? std::to_string(descriptor.quantize_step).c_str() : "",
                    descriptor.value_name_count > 0 ? ("  {" + names + "}").c_str() : "");
        if (i == 2) {
            valueNamesPointer = descriptor.value_names;
            quantizedNames = names;
        }
    }
    check(identifiers.size() == 3 && identifiers[0] == "confidence-scale"
              && identifiers[1] == "pitch-bias" && identifiers[2] == "bias-unit",
          "the parameters are declared in the plugin's own order");

    // The quantized knob: this is the C ABI's value-name path.
    std::memset(&descriptor, 0, sizeof(descriptor));
    pitchnotes_vamp_parameter_descriptor(pluginId.c_str(), 2, &descriptor);
    check(descriptor.is_quantized != 0 && near(descriptor.quantize_step, 1.0f),
          "'bias-unit' is quantized with step 1");
    check(descriptor.value_name_count == 2 && quantizedNames == "semitones, octaves",
          "'bias-unit' carries its two value names (" + quantizedNames + ")");
    check(descriptor.value_names != nullptr && descriptor.value_names == valueNamesPointer,
          "the value-name array is the SAME storage on every call (stable pointers)");
    check(descriptor.value_names != nullptr
              && std::strcmp(descriptor.value_names[0], "semitones") == 0
              && std::strcmp(descriptor.value_names[1], "octaves") == 0,
          "the value names read back correctly after a second call");

    // ------------------------------------------------------------- the run
    std::printf("-- the run (through the C ABI, as the Swift seam calls it)\n");
    pitchnotes::wav::Audio audio;
    std::string error;
    if (!pitchnotes::wav::read(fixture, &audio, &error)) {
        std::fprintf(stderr, "cannot read %s: %s\n", fixture.c_str(), error.c_str());
        return 2;
    }
    std::vector<float> interleaved;
    for (size_t frame = 0; frame < audio.frameCount; ++frame) {
        for (size_t channel = 0; channel < audio.channels.size(); ++channel) {
            interleaved.push_back(audio.channels[channel][frame]);
        }
    }
    const int32_t channels = static_cast<int32_t>(audio.channels.size());

    {
        Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate, {}, {});
        check(run.status == PITCHNOTES_VAMP_OK, "the default run succeeds (" + run.error + ")");
        check(run.midi.size() == 3 && run.midi[0] == 69 && run.midi[1] == 72 && run.midi[2] == 76,
              "the default notes are A4/C5/E5 (69/72/76)");
        check(run.applied.empty(), "no parameter was applied when none was given");
        check(run.result.pitch_frame_count > 0, "the run produced pitch frames");
        check(run.result.elapsed_seconds >= 0.0 && run.result.sample_rate == audio.sampleRate,
              "the run reports its timing and the sample rate it was given");
    }

    {
        Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate,
                            {"pitch-bias"}, {12.0f});
        check(run.status == PITCHNOTES_VAMP_OK, "the parameterised run succeeds (" + run.error + ")");
        check(run.midi.size() == 3 && run.midi[0] == 81 && run.midi[1] == 84 && run.midi[2] == 88,
              "pitch-bias=12 moves every note up exactly an octave (81/84/88)");
        check(run.applied.size() == 1 && run.applied[0].first == "pitch-bias"
                  && near(run.applied[0].second, 12.0f),
              "the plugin reports back the value the host applied");
    }

    // The QUANTIZED parameter, with its value names, through the same path.
    {
        Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate,
                            {"bias-unit", "pitch-bias"}, {1.0f, 1.0f});
        check(run.status == PITCHNOTES_VAMP_OK, "bias-unit=octaves runs (" + run.error + ")");
        check(run.midi.size() == 3 && run.midi[0] == 81 && run.midi[1] == 84 && run.midi[2] == 88,
              "bias-unit=octaves turns pitch-bias=1 into an octave (81/84/88)");
        check(run.applied.size() == 2, "both parameters are reported back");
        bool sawUnit = false, sawBias = false;
        for (size_t i = 0; i < run.applied.size(); ++i) {
            if (run.applied[i].first == "bias-unit" && near(run.applied[i].second, 1.0f)) sawUnit = true;
            if (run.applied[i].first == "pitch-bias" && near(run.applied[i].second, 1.0f)) sawBias = true;
        }
        check(sawUnit && sawBias, "the quantized value reads back as 1 ('octaves')");
    }

    // The order of the identifier array must not matter.
    {
        Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate,
                            {"pitch-bias", "bias-unit"}, {1.0f, 1.0f});
        check(run.status == PITCHNOTES_VAMP_OK && run.midi.size() == 3 && run.midi[0] == 81,
              "the parameter order does not change the result");
    }

    // ------------------------------------------------------------ errors
    std::printf("-- the error paths\n");
    {
        Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate,
                            {"no-such-parameter"}, {1.0f});
        check(run.status == PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT,
              "an unknown parameter identifier is an ERROR, never a silent no-op");
        check(!run.error.empty(), "the error says why (" + run.error + ")");
        check(run.result.note_count == 0, "a failed run returns no notes");
    }
    {
        Run run = runPlugin("no-such-plugin", interleaved, channels, audio.sampleRate, {}, {});
        check(run.status == PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN,
              "an unknown plugin is the UNKNOWN_PLUGIN error");
    }
    {
        Run run = runPlugin(pluginId, std::vector<float>(), channels, audio.sampleRate, {}, {});
        check(run.status == PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT,
              "empty audio is the INVALID_ARGUMENT error");
    }
    {
        // A NULL identifier inside the array must be refused, not dereferenced.
        Run out;
        std::memset(&out.result, 0, sizeof(out.result));
        const char* ids[1] = {nullptr};
        const float values[1] = {1.0f};
        out.status = pitchnotes_vamp_run_with_parameters(
            pluginId.c_str(), interleaved.data(), channels,
            static_cast<int32_t>(interleaved.size() / static_cast<size_t>(channels)),
            audio.sampleRate, ids, values, 1, &out.result);
        check(out.status == PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT,
              "a NULL parameter identifier is the INVALID_ARGUMENT error");
        pitchnotes_vamp_result_free(&out.result);
    }

    // ------------------------------------------------------- concurrency
    // The header's promise: "safe to call from any thread, concurrently …
    // two runs may overlap".  Even threads shift by an octave, odd threads
    // do not — so a run that picked up another instance's parameter, or a
    // plugin list that read a string another call had moved, shows up as a
    // wrong value.  (A race with no wrong value yet is ThreadSanitizer's
    // job — this test is also built with it.)
    std::printf("-- concurrent calls (the header's threading promise)\n");
    {
        const int kThreads = 8;
        const int kRounds = 6;
        std::atomic<int> wrong(0);
        std::vector<std::thread> threads;
        for (int t = 0; t < kThreads; ++t) {
            threads.emplace_back([&, t] {
                const bool octave = (t % 2) == 0;
                const int expected = octave ? 81 : 69;
                for (int round = 0; round < kRounds; ++round) {
                    bool ok = true;
                    // the list — the strings must read the same on every call
                    const int32_t n = pitchnotes_vamp_plugin_count();
                    ok = ok && n >= 1;
                    for (int32_t p = 0; p < n; ++p) {
                        PitchnotesVampPluginInfo info;
                        std::memset(&info, 0, sizeof(info));
                        ok = ok && pitchnotes_vamp_plugin_info(p, &info) == PITCHNOTES_VAMP_OK
                             && info.identifier != nullptr
                             && std::strcmp(info.identifier, pluginId.c_str()) == 0
                             && info.licence != nullptr && std::strcmp(info.licence, "MIT") == 0
                             && info.distribution != nullptr
                             && std::strcmp(info.distribution, "ship") == 0;
                    }
                    // the parameter declarations, value names included
                    for (int32_t d = 0; d < 3; ++d) {
                        PitchnotesVampParameterDescriptor desc;
                        std::memset(&desc, 0, sizeof(desc));
                        ok = ok && pitchnotes_vamp_parameter_descriptor(pluginId.c_str(), d, &desc)
                                 == PITCHNOTES_VAMP_OK;
                        for (size_t v = 0; v < desc.value_name_count; ++v) {
                            ok = ok && desc.value_names != nullptr && desc.value_names[v] != nullptr;
                        }
                    }
                    // a run, overlapping the other threads' runs
                    Run run = runPlugin(pluginId, interleaved, channels, audio.sampleRate,
                                        {"pitch-bias"}, {octave ? 12.0f : 0.0f});
                    ok = ok && run.status == PITCHNOTES_VAMP_OK
                         && run.midi.size() == 3 && run.midi[0] == expected
                         && run.applied.size() == 1
                         && near(run.applied[0].second, octave ? 12.0f : 0.0f);
                    if (!ok) ++wrong;
                }
            });
        }
        for (size_t i = 0; i < threads.size(); ++i) threads[i].join();
        check(wrong.load() == 0,
              "8 threads x 6 rounds of list + parameters + OVERLAPPING runs: every call correct");
    }

    // ------------------------------------------------------------- freeing
    std::printf("-- releasing\n");
    {
        PitchnotesVampResult zeroed;
        std::memset(&zeroed, 0, sizeof(zeroed));
        pitchnotes_vamp_result_free(&zeroed);          // safe on a zeroed struct
        pitchnotes_vamp_result_free(&zeroed);          // safe twice
        pitchnotes_vamp_result_free(nullptr);          // safe on NULL
        check(zeroed.note_count == 0 && zeroed.notes == nullptr
                  && zeroed.applied_parameter_identifiers == nullptr,
              "pitchnotes_vamp_result_free is safe on a zeroed struct, twice, and on NULL");
    }

    std::printf("version: %s\n", pitchnotes_vamp_version());
    if (g_failures == 0) {
        std::printf("== bridge smoke test PASSED ==\n");
        return 0;
    }
    std::printf("== bridge smoke test FAILED (%d) ==\n", g_failures);
    return 1;
}
