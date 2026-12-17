// The static host's command-line front end (R-08, LETO's lane, under D-67's
// solo deviation).
//
// WHAT IT IS: a small CLI that runs ONE statically registered plugin over a
// WAV file and writes the features as CSV — the same layout the SDK's own
// BSD reference host (`vamp-simple-host`) writes, so the two can be diffed.
//
// USAGE:
//   vamp-host-cli --list
//   vamp-host-cli <plugin-id> <input.wav> [--output <output-id>] [--csv <file>]
//                 [--frames] [--json <file>] [--param <name>=<value>]...
//   vamp-host-cli <plugin-id> --params
//
// The `--json` option writes the CONTRACT types (the notes and the pitch
// frames) as JSON — that is the R1-facing view: what the host contributes
// to the song-side note pipeline.
//
// The `--param` option sets one of the plugin's own parameters (R-09).  The
// parameters are applied BEFORE the plugin is initialised, as the Vamp API
// requires, and the value the plugin reports back is written into the JSON
// output — so a parameter that the plugin ignores is visible.

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>

#include "VampHost.h"
#include "WavFile.h"

namespace {

void usage()
{
    std::cout << "usage:\n"
              << "  vamp-host-cli --list\n"
              << "  vamp-host-cli <plugin-id> <input.wav> [--output <output-id>]\n"
              << "                 [--csv <file>] [--frames] [--json <file>]\n";
}

std::string jsonEscape(const std::string& text)
{
    std::string out;
    for (char c : text) {
        if (c == '"' || c == '\\') out += '\\';
        out += c;
    }
    return out;
}

} // namespace

int main(int argc, char** argv)
{
    if (argc < 2) {
        usage();
        return 2;
    }

    if (std::string(argv[1]) == "--list") {
        for (const auto& plugin : pitchnotes::vamp::Host::availablePlugins()) {
            std::cout << plugin.identifier << "\t" << plugin.name << "\t"
                      << plugin.licence << "\t" << plugin.distribution << "\t"
                      << plugin.sourceUrl << "\n";
        }
        return 0;
    }

    if (argc < 3) {
        usage();
        return 2;
    }

    // `--params` lists the plugin's own parameter inputs (R-09) and exits.
    if (std::string(argv[2]) == "--params") {
        const std::string pluginId = argv[1];
        std::string error;
        const auto descriptors =
            pitchnotes::vamp::Host::parameterDescriptors(pluginId, &error);
        if (!error.empty()) {
            std::cerr << "vamp-host-cli: " << error << "\n";
            return 1;
        }
        for (const auto& descriptor : descriptors) {
            std::cout << descriptor.identifier << "\t" << descriptor.name << "\t"
                      << descriptor.minValue << "\t" << descriptor.maxValue << "\t"
                      << descriptor.defaultValue << "\t"
                      << (descriptor.isQuantized ? "quantized" : "continuous") << "\t"
                      << descriptor.unit;
            for (const auto& name : descriptor.valueNames) {
                std::cout << "\t" << name;
            }
            std::cout << "\n";
        }
        return 0;
    }

    const std::string pluginId = argv[1];
    const std::string inputPath = argv[2];
    std::string outputId;
    std::string csvPath;
    std::string jsonPath;
    bool useFrames = false;
    std::vector<pitchnotes::vamp::PluginParameterSetting> parameters;

    for (int i = 3; i < argc; ++i) {
        const std::string argument = argv[i];
        if (argument == "--output" && i + 1 < argc) {
            outputId = argv[++i];
        } else if (argument == "--csv" && i + 1 < argc) {
            csvPath = argv[++i];
        } else if (argument == "--json" && i + 1 < argc) {
            jsonPath = argv[++i];
        } else if (argument == "--param" && i + 1 < argc) {
            const std::string setting = argv[++i];
            const size_t equals = setting.find('=');
            if (equals == std::string::npos) {
                std::cerr << "vamp-host-cli: --param wants <name>=<value>\n";
                return 2;
            }
            pitchnotes::vamp::PluginParameterSetting parameter;
            parameter.identifier = setting.substr(0, equals);
            parameter.value = std::strtof(setting.c_str() + equals + 1, nullptr);
            parameters.push_back(parameter);
        } else if (argument == "--frames") {
            useFrames = true;
        } else {
            std::cerr << "unknown argument: " << argument << "\n";
            usage();
            return 2;
        }
    }

    pitchnotes::wav::Audio audio;
    std::string error;
    if (!pitchnotes::wav::read(inputPath, &audio, &error)) {
        std::cerr << "vamp-host-cli: " << error << "\n";
        return 1;
    }

    pitchnotes::vamp::RunResult result;
    if (!pitchnotes::vamp::Host::run(pluginId, audio.channels, audio.sampleRate,
                                     parameters, &result, &error)) {
        std::cerr << "vamp-host-cli: " << error << "\n";
        return 1;
    }

    const std::string csv = pitchnotes::vamp::Host::featuresToCsv(result, outputId, useFrames);
    if (csvPath.empty()) {
        std::cout << csv;
    } else {
        std::ofstream file(csvPath, std::ios::out | std::ios::binary);
        if (!file) {
            std::cerr << "vamp-host-cli: cannot write " << csvPath << "\n";
            return 1;
        }
        file << csv;
    }

    if (!jsonPath.empty()) {
        std::ofstream file(jsonPath, std::ios::out);
        if (!file) {
            std::cerr << "vamp-host-cli: cannot write " << jsonPath << "\n";
            return 1;
        }
        file << "{\n";
        file << "  \"plugin\": \"" << jsonEscape(pluginId) << "\",\n";
        file << "  \"sample_rate\": " << audio.sampleRate << ",\n";
        file << "  \"block_size\": " << result.blockSize << ",\n";
        file << "  \"step_size\": " << result.stepSize << ",\n";
        file << "  \"elapsed_seconds\": " << result.elapsedSeconds << ",\n";
        file << "  \"applied_parameters\": [";
        for (size_t i = 0; i < result.appliedParameters.size(); ++i) {
            const auto& parameter = result.appliedParameters[i];
            if (i > 0) file << ",";
            file << "\n    {\"identifier\": \"" << jsonEscape(parameter.identifier)
                 << "\", \"value\": " << parameter.value << "}";
        }
        file << (result.appliedParameters.empty() ? "" : "\n  ") << "],\n";
        file << "  \"notes\": [";
        for (size_t i = 0; i < result.notes.size(); ++i) {
            const auto& note = result.notes[i];
            if (i > 0) file << ",";
            file << "\n    {\"start_s\": " << note.start_s
                 << ", \"end_s\": " << note.end_s
                 << ", \"midi\": " << note.midi
                 << ", \"confidence\": " << note.confidence << "}";
        }
        file << (result.notes.empty() ? "" : "\n  ") << "],\n";
        file << "  \"pitch_frames\": [";
        for (size_t i = 0; i < result.pitchFrames.size(); ++i) {
            const auto& frame = result.pitchFrames[i];
            if (i > 0) file << ",";
            file << "\n    {\"t\": " << frame.t
                 << ", \"hz\": " << frame.hz
                 << ", \"confidence\": " << frame.confidence << "}";
        }
        file << (result.pitchFrames.empty() ? "" : "\n  ") << "]\n";
        file << "}\n";
    }

    std::cerr << "vamp-host-cli: " << pluginId << " — " << result.features.size()
              << " features, " << result.notes.size() << " notes, "
              << result.pitchFrames.size() << " pitch frames, "
              << result.elapsedSeconds << " s\n";
    return 0;
}
