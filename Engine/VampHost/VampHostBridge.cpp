// The VAMP host bridge's implementation (R-08, LETO's lane, under D-67's solo
// deviation).
//
// THE `PERSONAL_RESEARCH_STACK` CONDITION (D-68 §1): in the COMMERCIAL
// configuration this file compiles to NOTHING — the plugin registry is not
// even linked, so no plugin descriptor symbol exists in the binary.  The
// Swift seam (`VampHostBridge.swift`) is guarded the same way, so the app
// cannot call a function that is not there.  The personal build carries the
// whole stack; the commercial build excludes it by flipping one condition.

#include "VampHostBridge.h"

#if defined(PERSONAL_RESEARCH_STACK)

#include <cstring>
#include <new>
#include <string>
#include <vector>

#include "VampHost.h"

namespace {

thread_local std::string g_lastError;

/// The registry's metadata, copied into stable storage so the pointers the
/// C ABI hands out stay valid for the process's lifetime.
struct PluginInfoStore {
    std::vector<PitchnotesVampPluginInfo> infos;
    std::vector<std::string> storage;
};

PluginInfoStore& infoStore()
{
    static PluginInfoStore store;
    return store;
}

const char* intern(const std::string& text)
{
    PluginInfoStore& store = infoStore();
    store.storage.push_back(text);
    return store.storage.back().c_str();
}

void setError(const std::string& message)
{
    g_lastError = message;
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
    if (out == nullptr || plugin_id == nullptr || interleaved == nullptr
        || channel_count < 1 || frame_count < 1 || sample_rate <= 0.0) {
        setError("invalid argument");
        return PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT;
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
    if (!pitchnotes::vamp::Host::run(plugin_id, channels, sample_rate, &result, &error)) {
        setError(error);
        if (error.find("not registered") != std::string::npos) {
            return PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN;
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

    out->elapsed_seconds = result.elapsedSeconds;
    out->sample_rate = result.sampleRate;
    out->block_size = static_cast<int32_t>(result.blockSize);
    out->step_size = static_cast<int32_t>(result.stepSize);
    setError("");
    return PITCHNOTES_VAMP_OK;
}

void pitchnotes_vamp_result_free(PitchnotesVampResult *result)
{
    if (result == nullptr) return;
    delete[] result->notes;
    delete[] result->pitch_frames;
    result->notes = nullptr;
    result->note_count = 0;
    result->pitch_frames = nullptr;
    result->pitch_frame_count = 0;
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
