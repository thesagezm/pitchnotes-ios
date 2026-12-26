// The VAMP host bridge's implementation (R-08, LETO's lane, under D-67's solo
// deviation).
//
// THE `PERSONAL_RESEARCH_STACK` CONDITION (D-68 §1): in the COMMERCIAL
// configuration this file compiles to NOTHING, and the registry registers no
// plugin, so no plugin can be reached — the Swift seam
// (`VampHostBridge.swift`) is guarded the same way, so the app cannot call a
// function that is not there.  (The MIT test plugin's own object is still
// linked in that configuration; it is permissive, and nothing can reach it.)
// The personal build carries the whole stack; the commercial build excludes
// it by flipping one condition.
//
// EVERY STRING THIS BRIDGE HANDS OUT IS A POINTER INTO STORAGE THAT NEVER
// MOVES (a `std::set`'s nodes — see `internedStrings`).  The first version
// kept them in a `std::vector<std::string>`, and that was a use-after-free:
// AddressSanitizer caught it the first time the bridge was ever RUN
// (tests/bridge-smoke.cpp) — `pitchnotes_vamp_plugin_info` was freeing the
// identifier it had returned one statement earlier.

#include "VampHostBridge.h"

#if defined(PERSONAL_RESEARCH_STACK)

#include <cstring>
#include <map>
#include <mutex>
#include <new>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "VampHost.h"

namespace {

thread_local std::string g_lastError;

/// The strings the bridge hands out, each stored exactly once.  A `std::set`
/// is NODE-based: inserting another string allocates a new node and leaves
/// every existing node where it is, so a `c_str()` handed out earlier stays
/// valid for the process's lifetime — which is what the C ABI promises.
///
/// It must NOT become a vector again.  A short string keeps its characters
/// INSIDE the string object, and a vector's next `push_back` reallocation
/// MOVES the objects — so the pointer handed out one call earlier already
/// pointed into freed memory.  (That was the first version of this file.)
///
/// The set also dedupes: a caller that lists the same plugin's parameters
/// again and again does not grow the store.
std::set<std::string>& internedStrings()
{
    static std::set<std::string> store;
    return store;
}

/// Guards the two shared stores (the strings and the value-name tables).
/// The lock is held only while a string is interned or a table is built —
/// never across a plugin run, which can take minutes.
std::mutex& storeMutex()
{
    static std::mutex mutex;
    return mutex;
}

/// Caller holds `storeMutex`.
const char* internUnlocked(const std::string& text)
{
    // Inserting a text that is already there changes nothing and finds the
    // existing node — so the same text always gives the same pointer.
    return internedStrings().insert(text).first->c_str();
}

const char* intern(const std::string& text)
{
    std::lock_guard<std::mutex> lock(storeMutex());
    return internUnlocked(text);
}

/// The parameter value names, cached per plugin: the C ABI hands out an
/// ARRAY of pointers, so the arrays have to outlive the call.  They are
/// built once per plugin and never freed.  A map's nodes are stable under
/// insertion, and an entry is never modified after it is built.
std::map<std::string, std::vector<std::vector<const char*>>>& parameterValueNameStore()
{
    static std::map<std::string, std::vector<std::vector<const char*>>> store;
    return store;
}

/// One entry per parameter: that parameter's value names.  Returned by
/// MUTABLE reference on purpose — the C ABI field is `const char **`, and
/// `data()` on a const vector yields `const char *const *`, which does not
/// convert (a compile error the iOS build caught; the Linux parity job did
/// not, because it never compiled this file).
std::vector<std::vector<const char*>>& valueNamesFor(
    const std::string& pluginId,
    const std::vector<pitchnotes::vamp::PluginParameterDescriptor>& descriptors)
{
    std::lock_guard<std::mutex> lock(storeMutex());
    std::map<std::string, std::vector<std::vector<const char*>>>& store = parameterValueNameStore();
    auto found = store.find(pluginId);
    if (found != store.end()) return found->second;
    std::vector<std::vector<const char*>> built;
    built.reserve(descriptors.size());
    for (const auto& descriptor : descriptors) {
        std::vector<const char*> names;
        names.reserve(descriptor.valueNames.size());
        for (const std::string& name : descriptor.valueNames) {
            names.push_back(internUnlocked(name));
        }
        built.push_back(names);
    }
    // The entry is moved in once and never touched again, so the inner
    // vectors' buffers — the arrays the C ABI hands out — never move.
    return store.emplace(pluginId, std::move(built)).first->second;
}

void setError(const std::string& message)
{
    g_lastError = message;
}

/// The shared body of the two run functions.
int32_t runWithParameters(const char *plugin_id,
                          const float *interleaved,
                          int32_t channel_count,
                          int32_t frame_count,
                          double sample_rate,
                          const char *const *parameter_ids,
                          const float *parameter_values,
                          size_t parameter_count,
                          PitchnotesVampResult *out)
{
    if (out == nullptr || plugin_id == nullptr || interleaved == nullptr
        || channel_count < 1 || frame_count < 1 || sample_rate <= 0.0) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    if (parameter_count > 0 && (parameter_ids == nullptr || parameter_values == nullptr)) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }

    std::vector<pitchnotes::vamp::PluginParameterSetting> parameters;
    parameters.reserve(parameter_count);
    for (size_t i = 0; i < parameter_count; ++i) {
        if (parameter_ids[i] == nullptr) {
            setError("invalid argument");
            return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
        }
        pitchnotes::vamp::PluginParameterSetting setting;
        setting.identifier = parameter_ids[i];
        setting.value = parameter_values[i];
        parameters.push_back(setting);
    }

    std::vector<std::vector<float>> channels(static_cast<size_t>(channel_count));
    for (int32_t channel = 0; channel < channel_count; ++channel) {
        std::vector<float>& samples = channels[static_cast<size_t>(channel)];
        samples.resize(static_cast<size_t>(frame_count));
        for (int32_t frame = 0; frame < frame_count; ++frame) {
            samples[static_cast<size_t>(frame)] =
                interleaved[static_cast<size_t>(frame) * static_cast<size_t>(channel_count)
                            + static_cast<size_t>(channel)];
        }
    }

    pitchnotes::vamp::RunResult result;
    std::string error;
    if (!pitchnotes::vamp::Host::run(plugin_id, channels, sample_rate,
                                     parameters, &result, &error)) {
        setError(error);
        if (error.find("no such plugin") != std::string::npos) {
            return PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN;
        }
        if (error.find("parameter") != std::string::npos) {
            return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
        }
        return PITCHNOTES_VAMP_ERR_UNSUPPORTED;
    }

    if (!result.notes.empty()) {
        PitchnotesVampNote* notes = new (std::nothrow) PitchnotesVampNote[result.notes.size()];
        if (notes == nullptr) {
            setError("out of memory");
            return PITCHNOTES_VAMP_ERR_OUT_OF_MEMORY;
        }
        for (size_t i = 0; i < result.notes.size(); ++i) {
            notes[i].start_s = result.notes[i].start_s;
            notes[i].end_s = result.notes[i].end_s;
            notes[i].midi = result.notes[i].midi;
            notes[i].confidence = result.notes[i].confidence;
        }
        out->notes = notes;
        out->note_count = result.notes.size();
    }

    if (!result.pitchFrames.empty()) {
        PitchnotesVampPitchFrame* frames =
            new (std::nothrow) PitchnotesVampPitchFrame[result.pitchFrames.size()];
        if (frames == nullptr) {
            delete[] out->notes;
            out->notes = nullptr;
            out->note_count = 0;
            setError("out of memory");
            return PITCHNOTES_VAMP_ERR_OUT_OF_MEMORY;
        }
        for (size_t i = 0; i < result.pitchFrames.size(); ++i) {
            frames[i].t = result.pitchFrames[i].t;
            frames[i].hz = result.pitchFrames[i].hz;
            frames[i].confidence = result.pitchFrames[i].confidence;
        }
        out->pitch_frames = frames;
        out->pitch_frame_count = result.pitchFrames.size();
    }

    if (!result.appliedParameters.empty()) {
        const size_t count = result.appliedParameters.size();
        const char** identifiers = new (std::nothrow) const char*[count];
        float* values = new (std::nothrow) float[count];
        if (identifiers == nullptr || values == nullptr) {
            delete[] identifiers;
            delete[] values;
            delete[] out->notes;
            out->notes = nullptr;
            out->note_count = 0;
            delete[] out->pitch_frames;
            out->pitch_frames = nullptr;
            out->pitch_frame_count = 0;
            setError("out of memory");
            return PITCHNOTES_VAMP_ERR_OUT_OF_MEMORY;
        }
        for (size_t i = 0; i < count; ++i) {
            identifiers[i] = intern(result.appliedParameters[i].identifier);
            values[i] = result.appliedParameters[i].value;
        }
        out->applied_parameter_identifiers = identifiers;
        out->applied_parameter_values = values;
        out->applied_parameter_count = count;
    }

    out->elapsed_seconds = result.elapsedSeconds;
    out->sample_rate = result.sampleRate;
    out->block_size = static_cast<int32_t>(result.blockSize);
    out->step_size = static_cast<int32_t>(result.stepSize);
    setError("");
    return PITCHNOTES_VAMP_OK;
}

} // namespace

extern "C" {

int32_t pitchnotes_vamp_plugin_count(void)
{
    return static_cast<int32_t>(pitchnotes::vamp::Host::availablePlugins().size());
}

int32_t pitchnotes_vamp_plugin_info(int32_t index,
                                    PitchnotesVampPluginInfo *out)
{
    if (out == nullptr || index < 0) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    const std::vector<pitchnotes::vamp::PluginInfo> plugins =
        pitchnotes::vamp::Host::availablePlugins();
    if (static_cast<size_t>(index) >= plugins.size()) {
        setError("plugin index out of range");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    const pitchnotes::vamp::PluginInfo& plugin = plugins[static_cast<size_t>(index)];
    out->identifier = intern(plugin.identifier);
    out->name = intern(plugin.name);
    out->maker = intern(plugin.maker);
    out->copyright = intern(plugin.copyright);
    out->licence = intern(plugin.licence);
    out->source_url = intern(plugin.sourceUrl);
    out->distribution = intern(plugin.distribution);
    return PITCHNOTES_VAMP_OK;
}

int32_t pitchnotes_vamp_run(const char *plugin_id,
                            const float *interleaved,
                            int32_t channel_count,
                            int32_t frame_count,
                            double sample_rate,
                            PitchnotesVampResult *out)
{
    return runWithParameters(plugin_id, interleaved, channel_count, frame_count,
                             sample_rate, nullptr, nullptr, 0, out);
}

int32_t pitchnotes_vamp_run_with_parameters(const char *plugin_id,
                                           const float *interleaved,
                                           int32_t channel_count,
                                           int32_t frame_count,
                                           double sample_rate,
                                           const char *const *parameter_ids,
                                           const float *parameter_values,
                                           size_t parameter_count,
                                           PitchnotesVampResult *out)
{
    return runWithParameters(plugin_id, interleaved, channel_count, frame_count,
                             sample_rate, parameter_ids, parameter_values,
                             parameter_count, out);
}

int32_t pitchnotes_vamp_parameter_count(const char *plugin_id)
{
    if (plugin_id == nullptr) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    std::string error;
    const auto descriptors =
        pitchnotes::vamp::Host::parameterDescriptors(plugin_id, &error);
    if (!error.empty()) {
        setError(error);
        return PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN;
    }
    return static_cast<int32_t>(descriptors.size());
}

int32_t pitchnotes_vamp_parameter_descriptor(const char *plugin_id,
                                             int32_t index,
                                             PitchnotesVampParameterDescriptor *out)
{
    if (plugin_id == nullptr || out == nullptr || index < 0) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    std::string error;
    const auto descriptors =
        pitchnotes::vamp::Host::parameterDescriptors(plugin_id, &error);
    if (!error.empty()) {
        setError(error);
        return PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN;
    }
    if (static_cast<size_t>(index) >= descriptors.size()) {
        setError("parameter index out of range");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
    }
    const auto& descriptor = descriptors[static_cast<size_t>(index)];
    out->identifier = intern(descriptor.identifier);
    out->name = intern(descriptor.name);
    out->description = intern(descriptor.description);
    out->unit = intern(descriptor.unit);
    out->min_value = descriptor.minValue;
    out->max_value = descriptor.maxValue;
    out->default_value = descriptor.defaultValue;
    out->is_quantized = descriptor.isQuantized ? 1 : 0;
    out->quantize_step = descriptor.quantizeStep;
    std::vector<std::vector<const char*>>& names =
        valueNamesFor(plugin_id, descriptors);
    out->value_name_count = names.size() > static_cast<size_t>(index)
        ? names[static_cast<size_t>(index)].size() : 0;
    out->value_names = out->value_name_count > 0
        ? names[static_cast<size_t>(index)].data() : nullptr;
    return PITCHNOTES_VAMP_OK;
}

void pitchnotes_vamp_result_free(PitchnotesVampResult *result)
{
    if (result == nullptr) return;
    delete[] result->notes;
    delete[] result->pitch_frames;
    delete[] result->applied_parameter_identifiers;
    delete[] result->applied_parameter_values;
    result->notes = nullptr;
    result->note_count = 0;
    result->pitch_frames = nullptr;
    result->pitch_frame_count = 0;
    result->applied_parameter_identifiers = nullptr;
    result->applied_parameter_values = nullptr;
    result->applied_parameter_count = 0;
}

const char *pitchnotes_vamp_last_error(void)
{
    return g_lastError.c_str();
}

const char *pitchnotes_vamp_version(void)
{
    return "vamp-host-static-1";
}

} // extern "C"

#endif // PERSONAL_RESEARCH_STACK
