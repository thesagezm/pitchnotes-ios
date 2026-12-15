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
//                 [--frames] [--json <file>]
//
// The `--json` option writes the CONTRACT types (the notes and the pitch
// frames) as JSON — that is the R1-facing view: what the host contributes
// to the song-side note pipeline.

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

    const std::string pluginId = argv[1];
    const std::string inputPath = argv[2];
    std::string outputId;
    std::string csvPath;
    std::string jsonPath;
    bool useFrames = false;

    for (int i = 3; i < argc; ++i) {
        const std::string argument = argv[i];
        if (argument == "--output" && i + 1 < argc) {
            outputId = argv[++i];
        } else if (argument == "--csv" && i + 1 < argc) {
            csvPath = argv[++i];
        } else if (argument == "--json" && i + 1 < argc) {
            jsonPath = argv[++i];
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
                                     &result, &error)) {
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
