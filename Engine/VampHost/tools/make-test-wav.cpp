// The parity test's fixture generator (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHAT IT IS: a tiny tool that writes a SYNTHETIC WAV — three short tones
// with silences between them — so the parity test has one file to feed to
// both hosts (ours and the SDK's reference host).
//
// IT IS SYNTHETIC, and it is labelled as such everywhere: the real audio
// stays out of git (the brief's rule), and a synthetic fixture is never
// called "real audio".  The pitch values are exact so the test can also
// check the CONTRACT conversion (the note MIDI numbers, the durations).

#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

#include "WavFile.h"

int main(int argc, char** argv)
{
    if (argc < 2) {
        std::fprintf(stderr, "usage: make-test-wav <output.wav> [sample-rate]\n");
        return 2;
    }
    const std::string path = argv[1];
    const double sampleRate = (argc > 2) ? std::atof(argv[2]) : 44100.0;

    // tone frequency, duration in seconds (0 = silence)
    struct Tone { double hz; double seconds; };
    const Tone tones[] = {
        {440.0, 0.60},    // A4
        {0.0, 0.15},      // a rest
        {523.25, 0.60},   // C5
        {0.0, 0.15},      // a rest
        {659.25, 0.80},   // E5
        {0.0, 0.30},      // a rest
    };

    std::vector<float> samples;
    for (const Tone& tone : tones) {
        const size_t count = static_cast<size_t>(tone.seconds * sampleRate);
        for (size_t i = 0; i < count; ++i) {
            const double t = static_cast<double>(i) / sampleRate;
            // a short fade at each end, so the edges are not clicks
            const double fade = 0.01;
            double envelope = 1.0;
            const double position = t;
            if (position < fade) envelope = position / fade;
            if (position > tone.seconds - fade) envelope = (tone.seconds - position) / fade;
            const double value = (tone.hz > 0.0)
                ? 0.4 * envelope * std::sin(2.0 * M_PI * tone.hz * t)
                : 0.0;
            samples.push_back(static_cast<float>(value));
        }
    }

    std::vector<std::vector<float>> channels;
    channels.push_back(samples);

    std::string error;
    if (!pitchnotes::wav::write16(path, channels, sampleRate, &error)) {
        std::fprintf(stderr, "make-test-wav: %s\n", error.c_str());
        return 1;
    }
    std::fprintf(stderr, "make-test-wav: wrote %s (%.2f s, %.0f Hz, synthetic)\n",
                 path.c_str(), samples.size() / sampleRate, sampleRate);
    return 0;
}
