// The VAMP host bridge — the C ABI between Swift and the static Vamp host
// (R-08, LETO's lane, under D-67's solo deviation).
//
// WHY A C ABI (and not C++/Swift interop): the app target compiles the host
// (our own C++ over the BSD `vamp/vamp.h`), and the Swift side should see
// plain structs and plain functions — no `std::string`, no `std::vector`, no
// C++ interop headers in a Swift file.  This is the same pattern as
// `Engine/Transcription/BasicPitchBridge.h` (P-301, Paul's lane).
//
// WHAT THIS BRIDGE DOES NOT DO:
//   * it does not `dlopen` anything (iOS forbids loading arbitrary dynamic
//     code — the whole point of the static registry);
//   * it does not read `VAMP_PATH`;
//   * it does not run a frequency-domain plugin (the SDK's input-domain
//     adapter is not vendored — such a plugin is refused with a clear
//     error);
//   * it does not guess a plugin's licence: every registry entry carries
//     its verdict, and an UNKNOWN licence is refused (AGENTS §9, D-68 §6).
//
// THE `PERSONAL_RESEARCH_STACK` CONDITION (D-68 §1): in the COMMERCIAL
// configuration this whole bridge compiles to nothing — the functions do not
// exist, the Swift seam does not compile, and the app cannot reach a plugin
// at all.  That is the "flip, not a rip-out" the ruling asks for: the
// personal build carries the code, the commercial build does not.
//
// THREADING: safe to call from any thread, concurrently.  The bridge's own
// shared state — the interned strings and the per-plugin value-name tables —
// is built under a mutex that is never held across a run, and the last-error
// string is thread-local.  The strings a function returns are never freed
// and never modified, so reading them needs no lock.  Each run owns its own
// plugin instance, so two runs may overlap — PROVIDED THE PLUGIN ITSELF has
// no shared mutable state.  The test plugin is free of it (proved by
// tests/bridge-smoke.cpp under ThreadSanitizer); a third-party plugin must
// be checked for the same before it is registered.

#ifndef PITCHNOTES_VAMP_HOST_BRIDGE_H
#define PITCHNOTES_VAMP_HOST_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// One statically registered plugin's metadata.  Every string is owned by the
/// bridge and stays valid for the process's lifetime.
typedef struct {
    const char *identifier;
    const char *name;
    const char *maker;
    const char *copyright;
    /// The plugin's licence ("MIT", "GPL-2.0", …).  Never "UNKNOWN" — an
    /// unknown licence is refused at REGISTRATION time, so it never
    /// reaches this list.
    const char *licence;
    const char *source_url;
    /// The D-68 distribution verdict: "ship" (permissive), "personal"
    /// (copyleft — the personal build only) or "study" (never shipped).
    const char *distribution;
} PitchnotesVampPluginInfo;

/// One note, in the contract's TIME domain (a NoteTrack row).
typedef struct {
    double start_s;
    double end_s;
    int32_t midi;
    float confidence;
} PitchnotesVampNote;

/// One pitch frame, in the contract's TIME domain (a PitchFrames row).
typedef struct {
    double t;
    double hz;
    float confidence;
} PitchnotesVampPitchFrame;

/// One of a plugin's PARAMETER inputs (R-09).  The strings are owned by the
/// bridge and stay valid for the process's lifetime; `value_names` is an
/// array of `value_name_count` names (NULL when the parameter is not
/// quantized).
typedef struct {
    const char *identifier;
    const char *name;
    const char *description;
    const char *unit;
    float min_value;
    float max_value;
    float default_value;
    int32_t is_quantized;
    float quantize_step;
    size_t value_name_count;
    const char **value_names;
} PitchnotesVampParameterDescriptor;

/// The result of one run.  `notes` and `pitch_frames` are heap-allocated and
/// owned by the caller — release them with `pitchnotes_vamp_result_free`.
typedef struct {
    PitchnotesVampNote *notes;
    size_t note_count;
    PitchnotesVampPitchFrame *pitch_frames;
    size_t pitch_frame_count;
    /// Wall time of the run, in seconds.
    double elapsed_seconds;
    /// The sample rate of the run.
    double sample_rate;
    /// The block/step sizes the plugin asked for.
    int32_t block_size;
    int32_t step_size;
    /// The parameters the host applied, with the values the PLUGIN reported
    /// back.  `applied_parameter_identifiers` and `applied_parameter_values`
    /// are parallel arrays of `applied_parameter_count` entries; they are
    /// owned by the caller and released with `pitchnotes_vamp_result_free`.
    size_t applied_parameter_count;
    const char **applied_parameter_identifiers;
    float *applied_parameter_values;
} PitchnotesVampResult;

/// Return codes.
#define PITCHNOTES_VAMP_OK 0
#define PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT (-1)
#define PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN (-2)
#define PITCHNOTES_VAMP_ERR_OUT_OF_MEMORY (-3)
#define PITCHNOTES_VAMP_ERR_UNSUPPORTED (-4)
/// The bridge is not compiled into this configuration (the commercial build
/// without `PERSONAL_RESEARCH_STACK` — D-68 §1).
#define PITCHNOTES_VAMP_ERR_UNAVAILABLE (-5)

/// The number of statically registered plugins.
int32_t pitchnotes_vamp_plugin_count(void);

/// The metadata of plugin `index` (0 … count-1).  Returns
/// PITCHNOTES_VAMP_OK, or PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT.
int32_t pitchnotes_vamp_plugin_info(int32_t index,
                                    PitchnotesVampPluginInfo *out);

/// Run a plugin over interleaved audio.
///
/// - Parameters:
///   - plugin_id: the plugin's identifier (as in the registry).
///   - interleaved: the audio, interleaved by channel, in [-1, 1].
///   - channel_count: the number of channels (>= 1).
///   - frame_count: the number of frames per channel (> 0).
///   - sample_rate: the audio's sample rate in Hz (> 0).
///   - out: the result.  Zero-initialised by the caller; on success
///     `notes` and `pitch_frames` are set and must be freed with
///     `pitchnotes_vamp_result_free`.
/// - Returns: PITCHNOTES_VAMP_OK, or a negative error code (the message is
///   available from `pitchnotes_vamp_last_error`).
int32_t pitchnotes_vamp_run(const char *plugin_id,
                            const float *interleaved,
                            int32_t channel_count,
                            int32_t frame_count,
                            double sample_rate,
                            PitchnotesVampResult *out);

/// Run a plugin with its PARAMETERS set (R-09).
///
/// The parameters are applied before the plugin is initialised, as the Vamp
/// API requires.  `parameter_ids` and `parameter_values` are parallel arrays
/// of `parameter_count` entries; an identifier the plugin does not declare
/// fails the run (PITCHNOTES_VAMP_ERR_INVALID_ARGUMENT) rather than being
/// ignored.
int32_t pitchnotes_vamp_run_with_parameters(const char *plugin_id,
                                           const float *interleaved,
                                           int32_t channel_count,
                                           int32_t frame_count,
                                           double sample_rate,
                                           const char *const *parameter_ids,
                                           const float *parameter_values,
                                           size_t parameter_count,
                                           PitchnotesVampResult *out);

/// The number of parameter inputs the plugin declares.
int32_t pitchnotes_vamp_parameter_count(const char *plugin_id);

/// The descriptor of parameter `index` (0 … count-1).
int32_t pitchnotes_vamp_parameter_descriptor(const char *plugin_id,
                                             int32_t index,
                                             PitchnotesVampParameterDescriptor *out);

/// Release a result's arrays and zero the struct.  Safe on a zeroed or
/// already-freed struct.
void pitchnotes_vamp_result_free(PitchnotesVampResult *result);

/// The last error message on this thread ("" when there is none).  The
/// pointer stays valid until the next bridge call on the same thread.
const char *pitchnotes_vamp_last_error(void);

/// The host's version string (the bundle manifest's `engineVersion` source).
const char *pitchnotes_vamp_version(void);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // PITCHNOTES_VAMP_HOST_BRIDGE_H
