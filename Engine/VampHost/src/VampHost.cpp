// VampHost — the static Vamp host's implementation (R-08, LETO's lane, under
// D-67's solo deviation).
//
// THE RULES THIS FILE FOLLOWS (they are the SDK's own, so the output can be
// diffed against the SDK's BSD reference host `vamp-simple-host`):
//
//   * BLOCK/STEP: the plugin's preferred sizes; block 0 → 1024; step 0 →
//     block (half the block for a frequency-domain plugin); step > block →
//     the block grows to the step.
//   * FEEDING: the first block is read whole; afterwards the buffer is
//     shifted down by one step and the next step is read into the tail —
//     the overlap is kept, so a plugin sees its preferred overlap.
//   * THE END: after the audio runs out, `blockSize / stepSize - 1` further
//     (zero-padded) steps are fed, so the plugin can flush its own state;
//     then `getRemainingFeatures` is called once.
//   * CHANNELS: the SDK's PluginChannelAdapter policy — mono plugins get
//     the mean of the channels, a mono source is duplicated for a
//     multi-channel plugin, a short source is padded with silence and a
//     long one is truncated.
//   * TIMESTAMPS: the block's timestamp is `frame2RealTime(step *
//     stepSize, sampleRate)`, and the features carry the plugin's own
//     timestamps.
//
// THE CSV: byte-compatible with the reference host's, down to the leading
// space of a non-negative timestamp and the eight zeros of a zero
// nanosecond field.  R-08's parity test diffs the two.

#include "VampHost.h"
#include "VampPluginRegistry.h"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <sstream>

namespace pitchnotes {
namespace vamp {

namespace {

/// The SDK's RealTime::operator<< + toString: a leading SPACE for a
/// non-negative time, a leading '-' for a negative one, the seconds, a dot,
/// and the nanoseconds zero-padded to NINE digits.
///
/// The nine (not eight) matter: the SDK prints the literal "00000000" for a
/// zero nanosecond and then ALWAYS prints the nanosecond value itself, so
/// zero renders as "0.000000000" and 23219955 ns as "0.023219955".  Getting
/// this wrong makes the first line of every CSV differ from the reference
/// host's by one character.
std::string formatRealTime(int sec, int nsec)
{
    const bool negative = (sec < 0) || (nsec < 0);
    const int absSec = std::abs(sec);
    const int absNsec = std::abs(nsec);

    std::ostringstream out;
    out << (negative ? "-" : " ");
    out << absSec << ".";
    if (absNsec == 0) {
        // The SDK prints the literal "00000000" and then the value itself
        // (which is 0), so the field is nine zeros wide.
        out << "000000000";
    } else {
        int scaled = absNsec;
        while (scaled < 100000000) {
            out << "0";
            scaled *= 10;
        }
        out << absNsec;
    }
    return out.str();
}

/// The SDK's frame2RealTime.
void frameToRealTime(long frame, unsigned int sampleRate, int* sec, int* nsec)
{
    if (frame < 0) {
        int innerSec = 0;
        int innerNsec = 0;
        frameToRealTime(-frame, sampleRate, &innerSec, &innerNsec);
        *sec = -innerSec;
        *nsec = -innerNsec;
        return;
    }
    const long rate = static_cast<long>(sampleRate);
    const int wholeSeconds = static_cast<int>(frame / rate);
    const long remainder = frame - wholeSeconds * rate;
    *sec = wholeSeconds;
    *nsec = static_cast<int>((static_cast<double>(remainder) / static_cast<double>(sampleRate)) * 1e9 + 0.5);
}

/// The SDK's toSeconds(time) — note the `+ 1` on the nanoseconds.
double realTimeToSeconds(int sec, int nsec)
{
    return static_cast<double>(sec) + static_cast<double>(nsec + 1) / 1e9;
}

/// A value, formatted the way `std::ostream << float` formats it (the
/// reference host prints the raw float).
std::string formatValue(float value)
{
    std::ostringstream out;
    out << value;
    return out.str();
}

/// The MIDI number of a note NAME ("C4", "C#4", "Db4") — -1 when the label
/// is not a note name.  Used for plugins (pYIN, for one) that put the note
/// in the feature's label rather than in a value bin.
int midiFromLabel(const std::string& label)
{
    if (label.size() < 2) return -1;
    size_t index = 0;
    int accidental = 0;
    const char letter = label[0];
    if (letter < 'A' || letter > 'G') return -1;
    index = 1;
    if (label.size() > index && (label[index] == '#' || label[index] == 'b')) {
        accidental = (label[index] == '#') ? 1 : -1;
        ++index;
    }
    int octave = 0;
    if (!std::isdigit(static_cast<unsigned char>(label[index]))) return -1;
    for (; index < label.size(); ++index) {
        if (!std::isdigit(static_cast<unsigned char>(label[index]))) return -1;
        octave = octave * 10 + (label[index] - '0');
    }
    static const int semitones[7] = {9, 11, 0, 2, 4, 5, 7}; // A B C D E F G
    const int pitchClass = semitones[letter - 'A'];
    return (octave + 1) * 12 + pitchClass + accidental;
}

/// Copy a feature out of the plugin's feature list.
void appendFeatures(const VampPluginDescriptor* descriptor,
                    VampPluginHandle handle,
                    VampFeatureList* lists,
                    unsigned int outputCount,
                    long blockFrame,
                    std::vector<Feature>* features)
{
    if (lists == nullptr) return;
    for (unsigned int output = 0; output < outputCount; ++output) {
        VampFeatureList& list = lists[output];
        for (unsigned int j = 0; j < list.featureCount; ++j) {
            Feature feature;
            feature.outputIndex = output;
            feature.hasTimestamp = list.features[j].v1.hasTimestamp != 0;
            feature.timestampSec = list.features[j].v1.sec;
            feature.timestampNsec = list.features[j].v1.nsec;
            feature.hasDuration = false;
            feature.durationSec = 0;
            feature.durationNsec = 0;
            if (descriptor->vampApiVersion >= 2) {
                const unsigned int j2 = j + list.featureCount;
                feature.hasDuration = list.features[j2].v2.hasDuration != 0;
                feature.durationSec = list.features[j2].v2.durationSec;
                feature.durationNsec = list.features[j2].v2.durationNsec;
            }
            const unsigned int valueCount = list.features[j].v1.valueCount;
            feature.values.reserve(valueCount);
            for (unsigned int k = 0; k < valueCount; ++k) {
                feature.values.push_back(list.features[j].v1.values[k]);
            }
            if (list.features[j].v1.label != nullptr) {
                feature.label = list.features[j].v1.label;
            }
            feature.blockFrame = blockFrame;
            features->push_back(feature);
        }
    }
    (void)handle;
}

/// The channel policy of the SDK's PluginChannelAdapter.
unsigned int adaptChannelCount(unsigned int provided, unsigned int minimum, unsigned int maximum)
{
    if (provided == 0) return 0;
    if (minimum <= provided && provided <= maximum) return provided;
    if (maximum == 1 && provided > 1) return 1;   // the mean of the channels
    if (minimum > 1 && provided == 1) return minimum; // the channel duplicated
    if (provided < minimum) return minimum;        // silence added
    return maximum;                                // the excess discarded
}

/// The sample of one of the plugin's channels, under the same policy:
/// a mono plugin gets the MEAN of the source channels, a multi-channel
/// plugin fed a mono source gets that channel duplicated, a channel the
/// source does not have is silence, and the excess source channels are
/// discarded.
float adaptedSample(unsigned int pluginChannel,
                     const std::vector<std::vector<float>>& channels,
                     unsigned int providedChannels,
                     unsigned int pluginChannels,
                     size_t frame)
{
    if (pluginChannels == 1 && providedChannels > 1) {
        float sum = 0.0f;
        for (unsigned int c = 0; c < providedChannels; ++c) {
            sum += channels[c][frame];
        }
        return sum / static_cast<float>(providedChannels);
    }
    if (pluginChannel >= providedChannels) return 0.0f;
    return channels[pluginChannel][frame];
}

/// AGENTS §9 / D-68 §6: a plugin whose licence is not known is NOT
/// shipped — the entry is refused outright, behind any compile flag.
bool isShippableLicence(const char* licence)
{
    if (licence == nullptr) return false;
    std::string text(licence);
    for (char& c : text) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
    if (text == "UNKNOWN" || text.empty()) return false;
    return true;
}

} // namespace

std::vector<PluginInfo> Host::availablePlugins()
{
    std::vector<PluginInfo> infos;
    size_t count = 0;
    const PluginRegistration* entries = registryEntries(&count);
    for (size_t i = 0; i < count; ++i) {
        // AGENTS §9 / D-68 §6: an UNKNOWN licence is NOT shipped.  The
        // entry is skipped here, so it never reaches the app's plugin list
        // and never runs.
        if (!isShippableLicence(entries[i].licence)) continue;
        PluginInfo info;
        info.identifier = entries[i].identifier;
        info.name = entries[i].name;
        info.maker = entries[i].maker;
        info.copyright = entries[i].copyright;
        info.licence = entries[i].licence;
        info.sourceUrl = entries[i].sourceUrl;
        info.distribution = entries[i].distribution;
        infos.push_back(info);
    }
    return infos;
}

const PluginRegistration* Host::findPlugin(const std::string& identifier)
{
    size_t count = 0;
    const PluginRegistration* entries = registryEntries(&count);
    for (size_t i = 0; i < count; ++i) {
        if (!isShippableLicence(entries[i].licence)) continue;
        if (identifier == entries[i].identifier) return &entries[i];
    }
    return nullptr;
}

bool Host::run(const std::string& identifier,
               const std::vector<std::vector<float>>& channels,
               double sampleRate,
               RunResult* result,
               std::string* error)
{
    std::vector<PluginParameterSetting> none;
    return run(identifier, channels, sampleRate, none, result, error);
}

std::vector<PluginParameterDescriptor> Host::parameterDescriptors(
    const std::string& identifier,
    std::string* error)
{
    std::vector<PluginParameterDescriptor> descriptors;
    const PluginRegistration* registration = findPlugin(identifier);
    if (registration == nullptr) {
        if (error != nullptr) *error = "no such plugin: " + identifier;
        return descriptors;
    }
    const VampPluginDescriptor* descriptor =
        registration->descriptor(VAMP_API_VERSION, registration->descriptorIndex);
    if (descriptor == nullptr) {
        if (error != nullptr) {
            *error = "the plugin has no descriptor for API version "
                     + std::to_string(VAMP_API_VERSION);
        }
        return descriptors;
    }
    for (unsigned int i = 0; i < descriptor->parameterCount; ++i) {
        const VampParameterDescriptor* source =
            (descriptor->parameters != nullptr) ? descriptor->parameters[i] : nullptr;
        if (source == nullptr) continue;
        PluginParameterDescriptor copy;
        copy.identifier = source->identifier != nullptr ? source->identifier : "";
        copy.name = source->name != nullptr ? source->name : "";
        copy.description = source->description != nullptr ? source->description : "";
        copy.unit = source->unit != nullptr ? source->unit : "";
        copy.minValue = source->minValue;
        copy.maxValue = source->maxValue;
        copy.defaultValue = source->defaultValue;
        copy.isQuantized = source->isQuantized != 0;
        copy.quantizeStep = source->quantizeStep;
        if (source->valueNames != nullptr) {
            // The value names are a NULL-terminated array of strings.
            size_t count = 0;
            while (source->valueNames[count] != nullptr) ++count;
            copy.valueNames.reserve(count);
            for (size_t j = 0; j < count; ++j) {
                copy.valueNames.push_back(source->valueNames[j]);
            }
        }
        descriptors.push_back(copy);
    }
    return descriptors;
}

bool Host::run(const std::string& identifier,
               const std::vector<std::vector<float>>& channels,
               double sampleRate,
               const std::vector<PluginParameterSetting>& parameters,
               RunResult* result,
               std::string* error)
{
    auto fail = [error](const std::string& message) {
        if (error != nullptr) *error = message;
        return false;
    };

    if (result == nullptr) return fail("no result");
    if (sampleRate <= 0.0) return fail("the sample rate must be positive");
    if (channels.empty()) return fail("no audio channels");
    for (const auto& channel : channels) {
        if (channel.size() != channels[0].size()) {
            return fail("the channels have different lengths");
        }
    }

    const PluginRegistration* registration = findPlugin(identifier);
    if (registration == nullptr) return fail("no such plugin: " + identifier);

    // The ONE symbol a plugin exports — called directly (no dlopen).
    const VampPluginDescriptor* descriptor =
        registration->descriptor(VAMP_API_VERSION, registration->descriptorIndex);
    if (descriptor == nullptr) {
        return fail("the plugin has no descriptor for API version "
                    + std::to_string(VAMP_API_VERSION));
    }
    if (descriptor->vampApiVersion > VAMP_API_VERSION) {
        return fail("the plugin needs Vamp API version "
                    + std::to_string(descriptor->vampApiVersion)
                    + ", the host speaks " + std::to_string(VAMP_API_VERSION));
    }
    if (descriptor->inputDomain == vampFrequencyDomain) {
        return fail("frequency-domain plugins are not supported by the static "
                    "host (the SDK's input-domain adapter is not vendored)");
    }

    VampPluginHandle handle = descriptor->instantiate(descriptor, static_cast<float>(sampleRate));
    if (handle == nullptr) return fail("the plugin could not be instantiated");

    // The plugin's PARAMETERS.  The Vamp API says setParameter "may only be
    // called before initialise", so this is the one place they are applied.
    // An identifier the plugin does not declare is an ERROR — never a
    // silent no-op, because a mistyped knob would otherwise look like a
    // plugin that ignores it.
    for (const PluginParameterSetting& setting : parameters) {
        int index = -1;
        for (unsigned int i = 0; i < descriptor->parameterCount; ++i) {
            const VampParameterDescriptor* source =
                (descriptor->parameters != nullptr) ? descriptor->parameters[i] : nullptr;
            if (source == nullptr || source->identifier == nullptr) continue;
            if (setting.identifier == source->identifier) {
                index = static_cast<int>(i);
                break;
            }
        }
        if (index < 0) {
            descriptor->cleanup(handle);
            return fail("the plugin has no parameter named '" + setting.identifier + "'");
        }
        if (descriptor->setParameter != nullptr) {
            descriptor->setParameter(handle, index, setting.value);
        }
    }

    const unsigned int outputCount = descriptor->getOutputCount(handle);
    for (unsigned int i = 0; i < outputCount; ++i) {
        VampOutputDescriptor* output = descriptor->getOutputDescriptor(handle, i);
        if (output == nullptr) continue;
        OutputDescriptor copy;
        copy.identifier = output->identifier != nullptr ? output->identifier : "";
        copy.name = output->name != nullptr ? output->name : "";
        copy.description = output->description != nullptr ? output->description : "";
        copy.unit = output->unit != nullptr ? output->unit : "";
        copy.sampleType = static_cast<int>(output->sampleType);
        copy.sampleRate = output->sampleRate;
        copy.hasFixedBinCount = output->hasFixedBinCount != 0;
        copy.binCount = output->binCount;
        copy.hasKnownExtents = output->hasKnownExtents != 0;
        copy.minValue = output->minValue;
        copy.maxValue = output->maxValue;
        copy.hasDuration = output->hasDuration != 0;
        result->outputs.push_back(copy);
        descriptor->releaseOutputDescriptor(output);
    }

    unsigned int blockSize = descriptor->getPreferredBlockSize(handle);
    unsigned int stepSize = descriptor->getPreferredStepSize(handle);
    if (blockSize == 0) blockSize = 1024;
    if (stepSize == 0) {
        stepSize = (descriptor->inputDomain == vampFrequencyDomain) ? blockSize / 2 : blockSize;
    } else if (stepSize > blockSize) {
        blockSize = (descriptor->inputDomain == vampFrequencyDomain) ? stepSize * 2 : stepSize;
    }

    const unsigned int providedChannels = static_cast<unsigned int>(channels.size());
    const unsigned int pluginChannels = adaptChannelCount(providedChannels,
                                                          descriptor->getMinChannelCount(handle),
                                                          descriptor->getMaxChannelCount(handle));
    if (pluginChannels == 0) {
        descriptor->cleanup(handle);
        return fail("the plugin accepts no channels");
    }
    if (!descriptor->initialise(handle, pluginChannels, stepSize, blockSize)) {
        descriptor->cleanup(handle);
        return fail("the plugin refused to initialise");
    }

    result->blockSize = blockSize;
    result->stepSize = stepSize;
    result->pluginChannels = pluginChannels;
    result->sampleRate = sampleRate;
    const std::chrono::steady_clock::time_point started = std::chrono::steady_clock::now();

    // The rolling buffer: one block per channel, plus the overlap the
    // shifting keeps.
    const unsigned int overlapSize = blockSize - stepSize;
    std::vector<std::vector<float>> buffer(pluginChannels,
                                           std::vector<float>(blockSize, 0.0f));
    std::vector<const float*> bufferPointers(pluginChannels, nullptr);

    const size_t totalFrames = channels[0].size();
    size_t position = 0;
    long currentStep = 0;
    int finalStepsRemaining = static_cast<int>(std::max(1u, blockSize / stepSize) - 1u);

    const unsigned int rate = static_cast<unsigned int>(sampleRate + 0.5);

    do {
        size_t count = 0;
        if (blockSize == stepSize || currentStep == 0) {
            // A fresh, whole block.
            for (unsigned int c = 0; c < pluginChannels; ++c) {
                std::fill(buffer[c].begin(), buffer[c].end(), 0.0f);
            }
            count = 0;
            while (count < blockSize && position + count < totalFrames) {
                const size_t frame = position + count;
                for (unsigned int c = 0; c < pluginChannels; ++c) {
                    buffer[c][count] = adaptedSample(c, channels, providedChannels, pluginChannels, frame);
                }
                ++count;
            }
            position += count;
            if (count != blockSize) --finalStepsRemaining;
        } else {
            // Shift the block down by one step and read the next step in.
            for (unsigned int c = 0; c < pluginChannels; ++c) {
                std::memmove(&buffer[c][0], &buffer[c][stepSize],
                             static_cast<size_t>(overlapSize) * sizeof(float));
            }
            size_t read = 0;
            while (read < stepSize && position + read < totalFrames) {
                const size_t frame = position + read;
                for (unsigned int c = 0; c < pluginChannels; ++c) {
                    buffer[c][overlapSize + read] =
                        adaptedSample(c, channels, providedChannels, pluginChannels, frame);
                }
                ++read;
            }
            position += read;
            if (read != stepSize) {
                for (unsigned int c = 0; c < pluginChannels; ++c) {
                    std::fill(buffer[c].begin() + static_cast<long>(overlapSize + read),
                              buffer[c].end(), 0.0f);
                }
                --finalStepsRemaining;
            }
            count = overlapSize + stepSize;
        }

        for (unsigned int c = 0; c < pluginChannels; ++c) {
            bufferPointers[c] = buffer[c].data();
        }

        int blockSec = 0;
        int blockNsec = 0;
        const long blockFrame = currentStep * static_cast<long>(stepSize);
        frameToRealTime(blockFrame, rate, &blockSec, &blockNsec);

        VampFeatureList* lists = descriptor->process(handle, bufferPointers.data(),
                                                     blockSec, blockNsec);
        appendFeatures(descriptor, handle, lists, outputCount, blockFrame, &result->features);
        if (lists != nullptr) descriptor->releaseFeatureSet(lists);

        ++currentStep;
    } while (finalStepsRemaining > 0);

    // The plugin's own trailing features.
    VampFeatureList* remaining = descriptor->getRemainingFeatures(handle);
    const long finalFrame = currentStep * static_cast<long>(stepSize);
    appendFeatures(descriptor, handle, remaining, outputCount, finalFrame, &result->features);
    if (remaining != nullptr) descriptor->releaseFeatureSet(remaining);

    // What the plugin REPORTS for the parameters the host set — the values
    // are read back from the plugin, not from the request, so a plugin that
    // clamps or ignores a value is visible to the caller.
    for (const PluginParameterSetting& setting : parameters) {
        for (unsigned int i = 0; i < descriptor->parameterCount; ++i) {
            const VampParameterDescriptor* source =
                (descriptor->parameters != nullptr) ? descriptor->parameters[i] : nullptr;
            if (source == nullptr || source->identifier == nullptr) continue;
            if (setting.identifier != source->identifier) continue;
            float reported = setting.value;
            if (descriptor->getParameter != nullptr) {
                reported = descriptor->getParameter(handle, static_cast<int>(i));
            }
            PluginParameterSetting applied;
            applied.identifier = setting.identifier;
            applied.value = reported;
            result->appliedParameters.push_back(applied);
            break;
        }
    }

    descriptor->cleanup(handle);

    const std::chrono::steady_clock::time_point finished = std::chrono::steady_clock::now();
    result->elapsedSeconds = std::chrono::duration<double>(finished - started).count();

    // The contract conversions — one rule per output the plugin offers.
    for (unsigned int rule = 0; rule < registration->conversionCount; ++rule) {
        const FeatureConversion& conversion = registration->conversions[rule];
        if (conversion.kind == FeatureKind::Raw) continue;
        std::vector<NoteEvent> notesFromRule;
        for (const Feature& feature : result->features) {
            if (static_cast<int>(feature.outputIndex) != conversion.outputIndex) continue;
            const double timestamp = feature.hasTimestamp
                ? realTimeToSeconds(feature.timestampSec, feature.timestampNsec)
                : static_cast<double>(feature.blockFrame) / sampleRate;
            if (conversion.kind == FeatureKind::Pitch) {
                if (conversion.hzValueIndex < 0
                    || static_cast<size_t>(conversion.hzValueIndex) >= feature.values.size()) {
                    continue;
                }
                PitchFrame frame;
                frame.t = timestamp;
                frame.hz = feature.values[conversion.hzValueIndex];
                frame.confidence = 1.0f;
                if (conversion.confidenceValueIndex >= 0
                    && static_cast<size_t>(conversion.confidenceValueIndex) < feature.values.size()) {
                    frame.confidence = feature.values[conversion.confidenceValueIndex];
                }
                result->pitchFrames.push_back(frame);
            } else {
                int midi = -1;
                if (conversion.midiValueIndex >= 0
                    && static_cast<size_t>(conversion.midiValueIndex) < feature.values.size()) {
                    midi = static_cast<int>(std::lround(feature.values[conversion.midiValueIndex]));
                } else {
                    midi = midiFromLabel(feature.label);
                }
                if (midi < 0 || midi > 127) continue;
                NoteEvent note;
                note.start_s = timestamp;
                note.end_s = timestamp;
                if (feature.hasDuration) {
                    note.end_s = timestamp + realTimeToSeconds(feature.durationSec, feature.durationNsec);
                }
                note.midi = midi;
                note.confidence = 1.0f;
                if (conversion.confidenceValueIndex >= 0
                    && static_cast<size_t>(conversion.confidenceValueIndex) < feature.values.size()) {
                    note.confidence = feature.values[conversion.confidenceValueIndex];
                }
                notesFromRule.push_back(note);
            }
        }
        // A note without a duration runs until the next note of the same
        // output starts.
        for (size_t i = 0; i + 1 < notesFromRule.size(); ++i) {
            if (notesFromRule[i].end_s <= notesFromRule[i].start_s) {
                notesFromRule[i].end_s = notesFromRule[i + 1].start_s;
            }
        }
        result->notes.insert(result->notes.end(), notesFromRule.begin(), notesFromRule.end());
    }

    return true;
}

std::string Host::featuresToCsv(const RunResult& result,
                                const std::string& outputIdentifier,
                                bool useFrames)
{
    int outputIndex = 0;
    if (!outputIdentifier.empty()) {
        outputIndex = -1;
        for (size_t i = 0; i < result.outputs.size(); ++i) {
            if (result.outputs[i].identifier == outputIdentifier) {
                outputIndex = static_cast<int>(i);
                break;
            }
        }
        if (outputIndex < 0) return "";
    }
    if (result.outputs.empty()) return "";

    const OutputDescriptor& output = result.outputs[static_cast<size_t>(outputIndex)];

    // The reference host's fixed-rate feature counter — a running index
    // over the output's features, used when a feature carries no timestamp.
    int featureCount = -1;

    std::ostringstream out;
    for (const Feature& feature : result.features) {
        if (static_cast<int>(feature.outputIndex) != outputIndex) continue;

        bool haveTimestamp = false;
        int timestampSec = 0;
        int timestampNsec = 0;

        if (output.sampleType == 2) { // vampVariableSampleRate
            timestampSec = feature.timestampSec;
            timestampNsec = feature.timestampNsec;
            haveTimestamp = true;
        } else if (output.sampleType == 1) { // vampFixedSampleRate
            int n = featureCount + 1;
            if (feature.hasTimestamp) {
                n = static_cast<int>(std::lround(realTimeToSeconds(feature.timestampSec,
                                                                     feature.timestampNsec)
                                                  * output.sampleRate));
            }
            const double seconds = static_cast<double>(n) / output.sampleRate;
            const int wholeSeconds = static_cast<int>(seconds);
            const int nsec = static_cast<int>((seconds - wholeSeconds) * 1e9 + 0.5);
            timestampSec = wholeSeconds;
            timestampNsec = nsec;
            haveTimestamp = true;
            featureCount = n;
        }

        if (useFrames) {
            long displayFrame = feature.blockFrame;
            if (haveTimestamp) {
                const double seconds = static_cast<double>(timestampSec)
                    + static_cast<double>(timestampNsec) / 1e9;
                displayFrame = static_cast<long>(seconds * result.sampleRate + 0.5);
            }
            out << displayFrame;
            if (feature.hasDuration) {
                const double duration = static_cast<double>(feature.durationSec)
                    + static_cast<double>(feature.durationNsec) / 1e9;
                out << "," << static_cast<long>(duration * result.sampleRate + 0.5);
            }
            out << ":";
        } else {
            if (!haveTimestamp) {
                frameToRealTime(feature.blockFrame, static_cast<unsigned int>(result.sampleRate + 0.5),
                                &timestampSec, &timestampNsec);
            }
            out << formatRealTime(timestampSec, timestampNsec);
            if (feature.hasDuration) {
                out << "," << formatRealTime(feature.durationSec, feature.durationNsec);
            }
            out << ":";
        }

        for (float value : feature.values) {
            out << " " << formatValue(value);
        }
        out << " " << feature.label << "\n";
    }
    return out.str();
}

} // namespace vamp
} // namespace pitchnotes
