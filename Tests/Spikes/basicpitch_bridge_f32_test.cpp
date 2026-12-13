// The C ABI bridge proof on a FLOAT32 input (R-03, LETO lane under D-67).
//
// WHY THIS FILE EXISTS: `basicpitch_bridge_test.cpp` (P-301, Paul's lane)
// reads a PCM16 22.05 kHz WAV.  The APP, however, does NOT feed the bridge
// PCM16: `BasicPitchTranscriber.modelRateSamples` reads the PCM16 stem with
// `PCMWaveReader` (int16 / 32768 -> float), RESAMPLES it to 22.05 kHz with
// `AudioResampler`, and hands the C ABI FLOAT samples.  R-03 needs the port
// to run on the EXACT samples the app produces, so this driver reads a
// float32 (WAVE_FORMAT_IEEE_FLOAT) WAV — the dump of the app's own input —
// and calls the same `pitchnotes_basicpitch_transcribe`.
//
// The output format is IDENTICAL to `basicpitch_bridge_test.cpp` (NOTE lines)
// so the two are comparable line for line.
//
// Usage:
//   basicpitch_bridge_f32_test <model-onnx> <input-wav-f32-22050-mono>
//                              [salience-out.f32]
// stdout (one note per line):
//   NOTE\t<start_s>\t<end_s>\t<midi>\t<amplitude>

#include "BasicPitchBridge.h"

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>

namespace {

[[noreturn]] void die(const char *msg) {
    std::fprintf(stderr, "basicpitch_bridge_f32_test: %s\n", msg);
    std::exit(2);
}

struct Wav {
    std::vector<float> samples; // mono
    int sample_rate = 0;
    int channels = 0;
    int audio_format = 0;
};

Wav read_wav(const char *path) {
    std::ifstream f(path, std::ios::binary);
    if (!f) die("cannot open wav");
    auto read_u32 = [&f]() {
        std::uint32_t v = 0;
        f.read(reinterpret_cast<char *>(&v), 4);
        return v;
    };
    auto read_u16 = [&f]() {
        std::uint16_t v = 0;
        f.read(reinterpret_cast<char *>(&v), 2);
        return v;
    };
    auto read_i16 = [&f]() {
        std::int16_t v = 0;
        f.read(reinterpret_cast<char *>(&v), 2);
        return v;
    };
    auto read_f32 = [&f]() {
        float v = 0;
        f.read(reinterpret_cast<char *>(&v), 4);
        return v;
    };
    char tag[5] = {0};
    f.read(tag, 4);
    if (std::string(tag) != "RIFF") die("not RIFF");
    read_u32();
    f.read(tag, 4);
    if (std::string(tag) != "WAVE") die("not WAVE");
    bool have_fmt = false;
    bool have_data = false;
    std::uint16_t bits = 0;
    std::uint16_t fmt = 0;
    std::uint16_t channels = 0;
    std::uint32_t sample_rate = 0;
    std::vector<float> raw;
    while (f) {
        f.read(tag, 4);
        if (!f) break;
        const std::uint32_t sz = read_u32();
        if (std::string(tag) == "fmt ") {
            fmt = read_u16();
            channels = read_u16();
            sample_rate = read_u32();
            read_u32();
            read_u16();
            bits = read_u16();
            if (sz > 16) f.ignore(sz - 16);
            have_fmt = true;
        } else if (std::string(tag) == "data") {
            const std::size_t n = sz / (bits / 8);
            raw.resize(n);
            if (fmt == 3 && bits == 32) {
                for (std::size_t i = 0; i < n; ++i) raw[i] = read_f32();
            } else if (fmt == 1 && bits == 16) {
                for (std::size_t i = 0; i < n; ++i) raw[i] = read_i16() / 32768.0f;
            } else {
                die("unsupported wav format (need float32 fmt 3, or PCM16 fmt 1)");
            }
            have_data = true;
        } else {
            f.ignore(sz & 1 ? sz + 1 : sz);
        }
    }
    if (!have_fmt || !have_data) die("missing fmt or data chunk");
    if (channels < 1) die("no channels");
    Wav wav;
    wav.sample_rate = static_cast<int>(sample_rate);
    wav.channels = static_cast<int>(channels);
    wav.audio_format = static_cast<int>(fmt);
    const std::size_t frames = raw.size() / static_cast<std::size_t>(channels);
    wav.samples.resize(frames);
    for (std::size_t i = 0; i < frames; ++i) {
        float sum = 0;
        for (std::size_t c = 0; c < static_cast<std::size_t>(channels); ++c) {
            sum += raw[i * static_cast<std::size_t>(channels) + c];
        }
        wav.samples[i] = sum / static_cast<float>(channels);
    }
    return wav;
}

} // namespace

int main(int argc, char **argv) {
    if (argc < 3) {
        std::fprintf(stderr, "usage: basicpitch_bridge_f32_test <model-onnx> "
                             "<input-wav-f32-22050-mono> [salience-out.f32]\n");
        return 2;
    }
    const Wav wav = read_wav(argv[2]);
    if (wav.sample_rate != 22050) {
        std::fprintf(stderr, "basicpitch_bridge_f32_test: the input must be 22050 Hz "
                             "(the model's native rate), got %d\n", wav.sample_rate);
        return 2;
    }
    std::printf("INPUT\t%d\t%d\t%d\n", wav.sample_rate, wav.channels,
                static_cast<int>(wav.samples.size()));

    PitchnotesBasicPitchResult result;
    const int32_t rc = pitchnotes_basicpitch_transcribe(
        wav.samples.data(), static_cast<std::int32_t>(wav.samples.size()), argv[1], &result);
    if (rc != PITCHNOTES_BASIC_PITCH_OK) {
        std::fprintf(stderr, "basicpitch_bridge_f32_test: transcribe failed (%d): %s\n",
                     rc, pitchnotes_basicpitch_last_error());
        return 3;
    }
    for (size_t i = 0; i < result.count; ++i) {
        std::printf("NOTE\t%.9f\t%.9f\t%d\t%.9f\n", result.notes[i].start_s,
                    result.notes[i].end_s,
                    static_cast<int>(result.notes[i].midi),
                    static_cast<double>(result.notes[i].amplitude));
    }
    std::printf("BRIDGE_NOTES\t%zu\n", result.count);
    std::printf("BRIDGE_RTF\t%.4f\n", result.rtf);
    std::printf("BRIDGE_SALIENCE\t%zu\t%zu\n", result.frame_count, result.bin_count);
    if (argc >= 4 && result.salience != nullptr) {
        std::ofstream f(argv[3], std::ios::binary);
        if (!f) die("cannot write the salience dump");
        f.write(reinterpret_cast<const char *>(result.salience),
                static_cast<std::streamsize>(result.frame_count * result.bin_count *
                                             sizeof(float)));
    }
    pitchnotes_basicpitch_result_free(&result);
    return 0;
}
