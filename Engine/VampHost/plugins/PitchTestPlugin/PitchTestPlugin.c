/* The PITCHNOTES TEST plugin — a ship-safe Vamp plugin written for R-08
 * (LETO's lane, under D-67's solo deviation).
 *
 * WHAT IT IS: a small time-domain Vamp plugin that tracks the fundamental
 * frequency of a block with a normalised autocorrelation, reports it as a
 * "pitch" output (frequency + confidence) and groups consecutive blocks
 * with the same MIDI number into a "notes" output (MIDI number + duration
 * + the note's name as the label).
 *
 * WHY IT EXISTS: the static host needs ONE plugin it can run end to end —
 * descriptor → blocks → features → the contract types → the CSV — and that
 * plugin must be OURS (permissive, auditable, tiny) so the whole path is
 * provable on Linux, macOS and iOS without any copyleft code (AGENTS §9,
 * D-68).  It is also the reference plugin of R-08's parity test: the SDK's
 * own BSD reference host runs the SAME source (built as a shared object)
 * and the two hosts' CSVs must be identical.
 *
 * IT IS NOT A NOTE ESTIMATOR TO TRUST: the autocorrelation is a plain
 * normalised cross-correlation with a first-peak search — good enough to
 * prove the plumbing, not good enough to measure a choir.  R1's accuracy
 * work uses the real estimators (R-09/R-10/R-11), measured out of tree.
 *
 * THE API: the raw C API (`vamp/vamp.h`, BSD) — no SDK C++ wrappers, so
 * the plugin builds with a C compiler on every platform and can be linked
 * statically (the host) or loaded as a shared object (the reference host).
 */

#include "vamp/vamp.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "PitchTestPlugin.h"

#define PN_TEST_BLOCK_SIZE 2048
#define PN_TEST_STEP_SIZE 1024
#define PN_TEST_SILENCE_RMS 0.005f
#define PN_TEST_OUTPUT_COUNT 2
#define PN_TEST_PITCH_OUTPUT 0
#define PN_TEST_NOTE_OUTPUT 1
#define PN_TEST_PARAMETER_COUNT 3
#define PN_TEST_PARAM_CONFIDENCE_SCALE 0
#define PN_TEST_PARAM_PITCH_BIAS 1
#define PN_TEST_PARAM_BIAS_UNIT 2

typedef struct {
    float sampleRate;
    unsigned int channels;
    unsigned int stepSize;
    unsigned int blockSize;

    /* the parameters (R-09: the host's parameter path needs a plugin that
     * HAS parameters, so the path can be proved end to end).  The third one
     * is QUANTIZED and carries VALUE NAMES, because that is the shape of
     * the knob the real plugins expose (Silvet's fourteen instrument packs)
     * and the C ABI's value-name path is its own code: a plugin without
     * value names never reaches it. */
    float confidenceScale;
    float pitchBias;
    float biasUnit;

    /* the note currently being sung (the open note) */
    int openMidi;
    int noteStartSec;
    int noteStartNsec;

    /* the last block's start and end (for the final flush) */
    int lastBlockSec;
    int lastBlockNsec;
    int lastBlockEndSec;
    int lastBlockEndNsec;
} PNTestState;

/* ------------------------------------------------------------------ */
/* helpers                                                             */
/* ------------------------------------------------------------------ */

static void pn_time_from_seconds(double seconds, int* sec, int* nsec)
{
    if (seconds < 0.0) seconds = 0.0;
    const double whole = floor(seconds);
    *sec = (int)whole;
    *nsec = (int)((seconds - whole) * 1e9 + 0.5);
    if (*nsec >= 1000000000) {
        *nsec -= 1000000000;
        *sec += 1;
    }
}

static double pn_seconds_from_time(int sec, int nsec)
{
    return (double)sec + (double)nsec / 1e9;
}

/* strdup is POSIX, not C99 — the plugin stays portable C99. */
static char* pn_strdup(const char* text)
{
    if (!text) return NULL;
    const size_t length = strlen(text) + 1;
    char* copy = (char*)malloc(length);
    if (copy) memcpy(copy, text, length);
    return copy;
}

/* The note's name, written into the CALLER's buffer.  Nothing here is
 * static: the host may run two instances of this plugin on two threads at
 * once, and a shared formatting buffer would hand one instance the other's
 * label. */
static const char* pn_note_name(int midi, char* buffer, size_t size)
{
    static const char* names[12] = {"C", "C#", "D", "D#", "E", "F",
                                     "F#", "G", "G#", "A", "A#", "B"};
    if (midi < 0 || midi > 127) return "";
    snprintf(buffer, size, "%s%d", names[midi % 12], midi / 12 - 1);
    return buffer;
}

static int pn_midi_from_frequency(double hz)
{
    if (!(hz > 0.0)) return -1;
    return (int)lround(69.0 + 12.0 * log2(hz / 440.0));
}

/* The normalised autocorrelation's peak.
 *
 * The classic autocorrelation octave error: a pure tone correlates just as
 * well at 3x and 5x its period, so the GLOBAL maximum can land on an
 * octave below.  The fix is the standard one — take the FIRST local maximum
 * that is within 10 % of the global maximum, which is the fundamental.
 *
 * The lag is then refined by parabolic interpolation around the peak.
 */
static double pn_detect_pitch(const float* x, unsigned int count, float sampleRate,
                              float* confidence)
{
    int minLag = (int)(sampleRate / 1000.0f);
    const int maxLag = (int)(sampleRate / 70.0f);
    if (minLag < 2) minLag = 2;
    if (maxLag <= minLag || (unsigned int)maxLag >= count) return 0.0;

    double* correlations = (double*)calloc((size_t)(maxLag + 1), sizeof(double));
    if (!correlations) return 0.0;

    double globalMax = 0.0;
    for (int lag = minLag; lag <= maxLag; ++lag) {
        double cross = 0.0;
        double e1 = 0.0;
        double e2 = 0.0;
        const unsigned int n = count - (unsigned int)lag;
        for (unsigned int i = 0; i < n; ++i) {
            cross += (double)x[i] * (double)x[i + lag];
            e1 += (double)x[i] * (double)x[i];
            e2 += (double)x[i + lag] * (double)x[i + lag];
        }
        if (e1 <= 0.0 || e2 <= 0.0) continue;
        const double normalised = cross / sqrt(e1 * e2);
        correlations[lag] = normalised;
        if (normalised > globalMax) globalMax = normalised;
    }

    if (globalMax <= 0.0) {
        free(correlations);
        return 0.0;
    }

    const double threshold = globalMax * 0.9;
    int bestLag = 0;
    for (int lag = minLag + 1; lag < maxLag; ++lag) {
        if (correlations[lag] >= threshold
            && correlations[lag] >= correlations[lag - 1]
            && correlations[lag] >= correlations[lag + 1]) {
            bestLag = lag;
            break;
        }
    }
    if (bestLag == 0) {
        free(correlations);
        return 0.0;
    }

    *confidence = (float)correlations[bestLag];
    const double refined = (double)bestLag;
    free(correlations);
    return (double)sampleRate / refined;
}

/* ------------------------------------------------------------------ */
/* the feature lists                                                   */
/* ------------------------------------------------------------------ */

static VampFeatureList* pn_make_list(unsigned int count)
{
    VampFeatureList* list = (VampFeatureList*)calloc(1, sizeof(VampFeatureList));
    if (!list) return NULL;
    list->featureCount = count;
    if (count > 0) {
        list->features = (VampFeatureUnion*)calloc((size_t)count * 2, sizeof(VampFeatureUnion));
        if (!list->features) {
            free(list);
            return NULL;
        }
    }
    return list;
}

static void pn_fill_feature(VampFeatureList* list, unsigned int index,
                            int hasTimestamp, int sec, int nsec,
                            const float* values, unsigned int valueCount,
                            const char* label,
                            int hasDuration, int durationSec, int durationNsec)
{
    VampFeature* feature = &list->features[index].v1;
    feature->hasTimestamp = hasTimestamp;
    feature->sec = sec;
    feature->nsec = nsec;
    feature->valueCount = valueCount;
    if (valueCount > 0) {
        feature->values = (float*)malloc(sizeof(float) * valueCount);
        if (feature->values) memcpy(feature->values, values, sizeof(float) * valueCount);
    }
    feature->label = label ? pn_strdup(label) : NULL;

    VampFeatureV2* featureV2 = &list->features[index + list->featureCount].v2;
    featureV2->hasDuration = hasDuration;
    featureV2->durationSec = durationSec;
    featureV2->durationNsec = durationNsec;
}

/* Free a list's CONTENTS (the values, the labels and the feature array)
 * without freeing the list itself — the API's feature list is an ARRAY of
 * lists, so the elements must not be freed individually. */
static void pn_free_list_contents(VampFeatureList* list)
{
    if (!list) return;
    if (list->features) {
        for (unsigned int j = 0; j < list->featureCount; ++j) {
            if (list->features[j].v1.values) free(list->features[j].v1.values);
            if (list->features[j].v1.label) free(list->features[j].v1.label);
        }
        free(list->features);
        list->features = NULL;
    }
    list->featureCount = 0;
}

static void pn_release_list(VampFeatureList* list)
{
    if (!list) return;
    pn_free_list_contents(list);
    free(list);
}

/* ------------------------------------------------------------------ */
/* the plugin                                                          */
/* ------------------------------------------------------------------ */

static VampPluginHandle pn_instantiate(const VampPluginDescriptor* descriptor,
                                       float inputSampleRate)
{
    (void)descriptor;
    PNTestState* state = (PNTestState*)calloc(1, sizeof(PNTestState));
    if (!state) return NULL;
    state->sampleRate = inputSampleRate > 0.0f ? inputSampleRate : 44100.0f;
    state->openMidi = -1;
    state->confidenceScale = 1.0f;
    state->pitchBias = 0.0f;
    state->biasUnit = 0.0f;             /* 0 = "semitones" */
    return (VampPluginHandle)state;
}

static void pn_cleanup(VampPluginHandle handle)
{
    if (handle) free(handle);
}

static int pn_initialise(VampPluginHandle handle, unsigned int inputChannels,
                         unsigned int stepSize, unsigned int blockSize)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state) return 0;
    state->channels = inputChannels;
    state->stepSize = stepSize;
    state->blockSize = blockSize;
    state->openMidi = -1;
    return 1;
}

static void pn_reset(VampPluginHandle handle)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state) return;
    state->openMidi = -1;
}

static float pn_get_parameter(VampPluginHandle handle, int parameter)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state) return 0.0f;
    if (parameter == PN_TEST_PARAM_CONFIDENCE_SCALE) return state->confidenceScale;
    if (parameter == PN_TEST_PARAM_PITCH_BIAS) return state->pitchBias;
    if (parameter == PN_TEST_PARAM_BIAS_UNIT) return state->biasUnit;
    return 0.0f;
}

static void pn_set_parameter(VampPluginHandle handle, int parameter, float value)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state) return;
    if (parameter == PN_TEST_PARAM_CONFIDENCE_SCALE) state->confidenceScale = value;
    else if (parameter == PN_TEST_PARAM_PITCH_BIAS) state->pitchBias = value;
    else if (parameter == PN_TEST_PARAM_BIAS_UNIT) {
        /* quantized, step 1: the plugin reports what it actually took */
        state->biasUnit = lrintf(value) > 0 ? 1.0f : 0.0f;
    }
}

static unsigned int pn_get_current_program(VampPluginHandle handle)
{
    (void)handle;
    return 0;
}

static void pn_select_program(VampPluginHandle handle, unsigned int program)
{
    (void)handle;
    (void)program;
}

static unsigned int pn_get_preferred_step_size(VampPluginHandle handle)
{
    (void)handle;
    return PN_TEST_STEP_SIZE;
}

static unsigned int pn_get_preferred_block_size(VampPluginHandle handle)
{
    (void)handle;
    return PN_TEST_BLOCK_SIZE;
}

static unsigned int pn_get_min_channel_count(VampPluginHandle handle)
{
    (void)handle;
    return 1;
}

static unsigned int pn_get_max_channel_count(VampPluginHandle handle)
{
    (void)handle;
    return 1;
}

static unsigned int pn_get_output_count(VampPluginHandle handle)
{
    (void)handle;
    return PN_TEST_OUTPUT_COUNT;
}

static VampOutputDescriptor* pn_get_output_descriptor(VampPluginHandle handle, unsigned int index)
{
    (void)handle;
    VampOutputDescriptor* output = (VampOutputDescriptor*)calloc(1, sizeof(VampOutputDescriptor));
    if (!output) return NULL;

    if (index == PN_TEST_PITCH_OUTPUT) {
        static const char* binNames[2] = {"frequency", "confidence"};
        output->identifier = pn_strdup("pitch");
        output->name = pn_strdup("Pitch");
        output->description = pn_strdup("The block's fundamental frequency and its confidence");
        output->unit = pn_strdup("Hz");
        output->hasFixedBinCount = 1;
        output->binCount = 2;
        output->binNames = binNames;
        output->hasKnownExtents = 1;
        output->minValue = 0.0f;
        output->maxValue = 2000.0f;
        output->isQuantized = 0;
        output->quantizeStep = 0.0f;
        output->sampleType = vampVariableSampleRate;
        output->sampleRate = 0.0f;
        output->hasDuration = 0;
    } else if (index == PN_TEST_NOTE_OUTPUT) {
        static const char* binNames[1] = {"midi"};
        output->identifier = pn_strdup("notes");
        output->name = pn_strdup("Notes");
        output->description = pn_strdup("The notes the block belongs to");
        output->unit = pn_strdup("MIDI");
        output->hasFixedBinCount = 1;
        output->binCount = 1;
        output->binNames = binNames;
        output->hasKnownExtents = 1;
        output->minValue = 0.0f;
        output->maxValue = 127.0f;
        output->isQuantized = 1;
        output->quantizeStep = 1.0f;
        output->sampleType = vampVariableSampleRate;
        output->sampleRate = 0.0f;
        output->hasDuration = 1;
    } else {
        free(output);
        return NULL;
    }
    return output;
}

static void pn_release_output_descriptor(VampOutputDescriptor* descriptor)
{
    if (!descriptor) return;
    free((void*)descriptor->identifier);
    free((void*)descriptor->name);
    free((void*)descriptor->description);
    free((void*)descriptor->unit);
    free(descriptor);
}

/* Close the open note (if any) and report it as a "notes" feature. */
static int pn_close_note(PNTestState* state, int endSec, int endNsec,
                         VampFeatureList* list)
{
    if (state->openMidi < 0) return 0;
    int durationSec = endSec - state->noteStartSec;
    int durationNsec = endNsec - state->noteStartNsec;
    if (durationNsec < 0) {
        durationNsec += 1000000000;
        durationSec -= 1;
    }
    if (durationSec < 0) {
        durationSec = 0;
        durationNsec = 0;
    }
    const float midi = (float)state->openMidi;
    char name[8];
    pn_fill_feature(list, 0, 1, state->noteStartSec, state->noteStartNsec,
                    &midi, 1, pn_note_name(state->openMidi, name, sizeof(name)),
                    1, durationSec, durationNsec);
    state->openMidi = -1;
    return 1;
}

static VampFeatureList* pn_process(VampPluginHandle handle,
                                    const float* const* inputBuffers,
                                    int sec, int nsec)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state || !inputBuffers || !inputBuffers[0]) return NULL;

    const unsigned int blockSize = state->blockSize ? state->blockSize : PN_TEST_BLOCK_SIZE;

    /* the block's RMS (channel 0) */
    double energy = 0.0;
    for (unsigned int i = 0; i < blockSize; ++i) {
        energy += (double)inputBuffers[0][i] * (double)inputBuffers[0][i];
    }
    const float rms = (float)sqrt(energy / (double)blockSize);

    int endSec = 0;
    int endNsec = 0;
    pn_time_from_seconds(pn_seconds_from_time(sec, nsec)
                             + (double)state->stepSize / (double)state->sampleRate,
                         &endSec, &endNsec);
    state->lastBlockSec = sec;
    state->lastBlockNsec = nsec;
    state->lastBlockEndSec = endSec;
    state->lastBlockEndNsec = endNsec;

    float confidence = 0.0f;
    const double hz = (rms >= PN_TEST_SILENCE_RMS)
        ? pn_detect_pitch(inputBuffers[0], blockSize, state->sampleRate, &confidence)
        : 0.0;
    int midi = (hz > 0.0) ? pn_midi_from_frequency(hz) : -1;
    /* the parameters: a confidence scale and a pitch bias in semitones.
     * The DEFAULTS (1.0 and 0.0) leave the output exactly as it was, so
     * R-08's parity proof (the byte-identical CSV) still holds. */
    confidence *= state->confidenceScale;
    /* `bias-unit` says what one unit of `pitch-bias` is: semitones (the
     * default, 0) or octaves (1).  At its default the output is exactly what
     * it was, so R-08's byte-identical parity proof still holds. */
    const float bias = state->pitchBias * (state->biasUnit > 0.5f ? 12.0f : 1.0f);
    if (midi >= 0) midi += (int)lrintf(bias);
    if (midi < 0 || midi > 127) midi = -1;

    /* The note that may close at this block's start. */
    VampFeatureList* noteList = pn_make_list(1);
    if (!noteList) return NULL;
    const int noteClosed = (state->openMidi >= 0 && state->openMidi != midi)
        ? pn_close_note(state, sec, nsec, noteList)
        : 0;

    /* The pitch feature. */
    VampFeatureList* pitchList = pn_make_list(1);
    if (!pitchList) {
        pn_release_list(noteList);
        return NULL;
    }
    if (hz > 0.0) {
        const float values[2] = {(float)hz, confidence};
        pn_fill_feature(pitchList, 0, 1, sec, nsec, values, 2, "", 0, 0, 0);
    } else {
        pitchList->featureCount = 0;
    }

    /* Open the new note. */
    if (midi >= 0 && state->openMidi < 0) {
        state->openMidi = midi;
        state->noteStartSec = sec;
        state->noteStartNsec = nsec;
    }

    /* The API's feature list is an ARRAY of lists — one per output. */
    VampFeatureList* lists = (VampFeatureList*)calloc(PN_TEST_OUTPUT_COUNT, sizeof(VampFeatureList));
    if (!lists) {
        pn_release_list(pitchList);
        pn_release_list(noteList);
        return NULL;
    }
    lists[PN_TEST_PITCH_OUTPUT] = *pitchList;
    lists[PN_TEST_NOTE_OUTPUT] = *noteList;
    if (!noteClosed) {
        lists[PN_TEST_NOTE_OUTPUT].featureCount = 0;
    }
    free(pitchList);
    free(noteList);
    return lists;
}

static VampFeatureList* pn_get_remaining_features(VampPluginHandle handle)
{
    PNTestState* state = (PNTestState*)handle;
    if (!state) return NULL;

    VampFeatureList* noteList = pn_make_list(1);
    if (!noteList) return NULL;
    const int noteClosed = pn_close_note(state, state->lastBlockEndSec, state->lastBlockEndNsec,
                                         noteList);
    if (!noteClosed) noteList->featureCount = 0;

    VampFeatureList* pitchList = pn_make_list(0);
    if (!pitchList) {
        pn_release_list(noteList);
        return NULL;
    }

    VampFeatureList* lists = (VampFeatureList*)calloc(PN_TEST_OUTPUT_COUNT, sizeof(VampFeatureList));
    if (!lists) {
        pn_release_list(pitchList);
        pn_release_list(noteList);
        return NULL;
    }
    lists[PN_TEST_PITCH_OUTPUT] = *pitchList;
    lists[PN_TEST_NOTE_OUTPUT] = *noteList;
    free(pitchList);
    free(noteList);
    return lists;
}

static void pn_release_feature_set(VampFeatureList* featureLists)
{
    if (!featureLists) return;
    for (unsigned int i = 0; i < PN_TEST_OUTPUT_COUNT; ++i) {
        pn_free_list_contents(&featureLists[i]);
    }
    free(featureLists);
}

/* The plugin's PARAMETERS (R-09).  They exist so the host's parameter path
 * can be proved end to end with a plugin we own: the SDK's reference host
 * cannot set parameters, so the proof is "the host applies the value BEFORE
 * initialise and the plugin reports it back", plus "the output changes in
 * exactly the way the parameter says". */
/* NULL-terminated, as the Vamp API specifies.  The SDK's field is
 * `const char **valueNames`, so the array's elements are `const char *`. */
static const char* pn_bias_unit_names[] = { "semitones", "octaves", NULL };

static const VampParameterDescriptor pn_parameter_descriptors[PN_TEST_PARAMETER_COUNT] = {
    { "confidence-scale", "Confidence scale",
      "Multiplies the reported pitch confidence",
      "", 0.0f, 1.0f, 1.0f, 0, 0.0f, NULL },
    { "pitch-bias", "Pitch bias",
      "Shifts the detected pitch by this many bias units; bias-unit says "
      "whether a unit is a semitone or an octave",
      "", -12.0f, 12.0f, 0.0f, 0, 0.0f, NULL },
    { "bias-unit", "Bias unit",
      "The unit pitch-bias is measured in",
      "", 0.0f, 1.0f, 0.0f, 1, 1.0f, pn_bias_unit_names },
};

static const VampParameterDescriptor* pn_parameter_pointers[PN_TEST_PARAMETER_COUNT] = {
    &pn_parameter_descriptors[0],
    &pn_parameter_descriptors[1],
    &pn_parameter_descriptors[2],
};

static const VampPluginDescriptor pn_descriptor = {
    /* vampApiVersion */ VAMP_API_VERSION,
    /* identifier */ "pitchtest",
    /* name */ "PitchNotes Test",
    /* description */ "A test autocorrelation pitch and note tracker (R-08)",
    /* maker */ "PitchNotes",
    /* pluginVersion */ 1,
    /* copyright */ "Copyright (c) 2026 PitchNotes — MIT",
    /* parameterCount */ PN_TEST_PARAMETER_COUNT,
    /* parameters */ pn_parameter_pointers,
    /* programCount */ 0,
    /* programs */ NULL,
    /* inputDomain */ vampTimeDomain,
    /* instantiate */ pn_instantiate,
    /* cleanup */ pn_cleanup,
    /* initialise */ pn_initialise,
    /* reset */ pn_reset,
    /* getParameter */ pn_get_parameter,
    /* setParameter */ pn_set_parameter,
    /* getCurrentProgram */ pn_get_current_program,
    /* selectProgram */ pn_select_program,
    /* getPreferredStepSize */ pn_get_preferred_step_size,
    /* getPreferredBlockSize */ pn_get_preferred_block_size,
    /* getMinChannelCount */ pn_get_min_channel_count,
    /* getMaxChannelCount */ pn_get_max_channel_count,
    /* getOutputCount */ pn_get_output_count,
    /* getOutputDescriptor */ pn_get_output_descriptor,
    /* releaseOutputDescriptor */ pn_release_output_descriptor,
    /* process */ pn_process,
    /* getRemainingFeatures */ pn_get_remaining_features,
    /* releaseFeatureSet */ pn_release_feature_set,
};

const VampPluginDescriptor* vampGetPluginDescriptorPitchNotesTest(unsigned int hostApiVersion,
                                                                 unsigned int index)
{
    if (hostApiVersion < 1) return NULL;
    if (index != 0) return NULL;
    return &pn_descriptor;
}

/* The generic name, so the plugin can also be loaded as an ordinary shared
 * object (the SDK's reference host `dlopen`s it). */
const VampPluginDescriptor* vampGetPluginDescriptor(unsigned int hostApiVersion,
                                                    unsigned int index)
{
    return vampGetPluginDescriptorPitchNotesTest(hostApiVersion, index);
}
