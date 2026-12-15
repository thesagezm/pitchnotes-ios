// The RIFF/WAVE reader's implementation (R-08, LETO's lane, under D-67's
// solo deviation).

#include "WavFile.h"

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace pitchnotes {
namespace wav {

namespace {

uint32_t readU32(const unsigned char* p)
{
    return static_cast<uint32_t>(p[0])
        | (static_cast<uint32_t>(p[1]) << 8)
        | (static_cast<uint32_t>(p[2]) << 16)
        | (static_cast<uint32_t>(p[3]) << 24);
}

uint16_t readU16(const unsigned char* p)
{
    return static_cast<uint16_t>(static_cast<uint32_t>(p[0]) | (static_cast<uint32_t>(p[1]) << 8));
}

bool writeBytes(FILE* file, const void* data, size_t count)
{
    return count == 0 || std::fwrite(data, 1, count, file) == count;
}

} // namespace

bool read(const std::string& path, Audio* audio, std::string* error)
{
    auto fail = [error](const std::string& message) {
        if (error != nullptr) *error = message;
        return false;
    };

    std::FILE* file = std::fopen(path.c_str(), "rb");
    if (file == nullptr) return fail("cannot open " + path);

    unsigned char header[12];
    if (std::fread(header, 1, sizeof(header), file) != sizeof(header)) {
        std::fclose(file);
        return fail("the file is too short to be a WAV");
    }
    if (std::memcmp(header, "RIFF", 4) != 0 || std::memcmp(header + 8, "WAVE", 4) != 0) {
        std::fclose(file);
        return fail("not a RIFF/WAVE file");
    }

    uint16_t format = 0;
    uint16_t channels = 0;
    uint32_t sampleRate = 0;
    uint16_t bitsPerSample = 0;
    bool haveFormat = false;
    const unsigned char* data = nullptr;
    size_t dataSize = 0;

    while (true) {
        unsigned char chunk[8];
        if (std::fread(chunk, 1, sizeof(chunk), file) != sizeof(chunk)) break;
        const uint32_t size = readU32(chunk + 4);
        if (std::memcmp(chunk, "fmt ", 4) == 0) {
            std::vector<unsigned char> fmt(size);
            if (size < 16 || std::fread(fmt.data(), 1, size, file) != size) {
                std::fclose(file);
                return fail("the fmt chunk is malformed");
            }
            format = readU16(fmt.data());
            channels = readU16(fmt.data() + 2);
            sampleRate = readU32(fmt.data() + 4);
            bitsPerSample = readU16(fmt.data() + 14);
            haveFormat = true;
        } else if (std::memcmp(chunk, "data", 4) == 0) {
            data = new unsigned char[size];
            if (size > 0 && std::fread(const_cast<unsigned char*>(data), 1, size, file) != size) {
                delete[] data;
                std::fclose(file);
                return fail("the data chunk is truncated");
            }
            dataSize = size;
        } else {
            std::fseek(file, static_cast<long>(size), SEEK_CUR);
        }
        if (size % 2 == 1) std::fseek(file, 1, SEEK_CUR); // the RIFF pad byte
        if (data != nullptr && haveFormat) break;
    }
    std::fclose(file);

    if (!haveFormat) return fail("no fmt chunk");
    if (data == nullptr) return fail("no data chunk");
    if (channels == 0) {
        delete[] data;
        return fail("the file has no channels");
    }
    if (format != 1 && format != 3 && format != 0xFFFE) {
        delete[] data;
        return fail("unsupported WAV format code " + std::to_string(format));
    }

    const size_t bytesPerSample = bitsPerSample / 8;
    if (bytesPerSample == 0) {
        delete[] data;
        return fail("unsupported bit depth");
    }
    const size_t frameSize = bytesPerSample * channels;
    const size_t frameCount = dataSize / frameSize;

    audio->channels.assign(channels, std::vector<float>());
    audio->channels.clear();
    audio->channels.resize(channels);
    audio->sampleRate = sampleRate;
    audio->frameCount = frameCount;

    for (size_t frame = 0; frame < frameCount; ++frame) {
        for (size_t channel = 0; channel < channels; ++channel) {
            const unsigned char* p = data + frame * frameSize + channel * bytesPerSample;
            float value = 0.0f;
            if (format == 3 && bitsPerSample == 32) {
                float raw = 0.0f;
                std::memcpy(&raw, p, sizeof(raw));
                value = raw;
            } else if (format == 3 && bitsPerSample == 64) {
                double raw = 0.0;
                std::memcpy(&raw, p, sizeof(raw));
                value = static_cast<float>(raw);
            } else if (bitsPerSample == 8) {
                value = (static_cast<float>(p[0]) - 128.0f) / 128.0f;
            } else if (bitsPerSample == 16) {
                const int16_t raw = static_cast<int16_t>(readU16(p));
                value = static_cast<float>(raw) / 32768.0f;
            } else if (bitsPerSample == 24) {
                int32_t raw = (static_cast<int32_t>(p[0]) << 8)
                    | (static_cast<int32_t>(p[1]) << 16)
                    | (static_cast<int32_t>(p[2]) << 24);
                raw >>= 8; // sign-extend
                value = static_cast<float>(raw) / 8388608.0f;
            } else if (bitsPerSample == 32) {
                const int32_t raw = static_cast<int32_t>(readU32(p));
                value = static_cast<float>(raw) / 2147483648.0f;
            } else {
                delete[] data;
                return fail("unsupported bit depth " + std::to_string(bitsPerSample));
            }
            audio->channels[channel].push_back(value);
        }
    }

    delete[] data;
    return true;
}

bool write16(const std::string& path,
             const std::vector<std::vector<float>>& channels,
             double sampleRate,
             std::string* error)
{
    auto fail = [error](const std::string& message) {
        if (error != nullptr) *error = message;
        return false;
    };
    if (channels.empty()) return fail("no channels");
    const size_t frames = channels[0].size();
    const uint16_t channelCount = static_cast<uint16_t>(channels.size());

    std::FILE* file = std::fopen(path.c_str(), "wb");
    if (file == nullptr) return fail("cannot write " + path);

    const uint32_t dataSize = static_cast<uint32_t>(frames * channels.size() * 2);
    const uint32_t sampleRateValue = static_cast<uint32_t>(sampleRate + 0.5);
    const uint32_t byteRate = static_cast<uint32_t>(sampleRate * channels.size() * 2);
    const uint16_t blockAlign = static_cast<uint16_t>(channels.size() * 2);

    unsigned char riff[12] = {'R', 'I', 'F', 'F', 0, 0, 0, 0, 'W', 'A', 'V', 'E'};
    const uint32_t riffSize = 36 + dataSize;
    std::memcpy(riff + 4, &riffSize, 4);

    unsigned char fmt[24] = {'f', 'm', 't', ' ', 16, 0, 0, 0, 1, 0, 0, 0};
    std::memcpy(fmt + 10, &channelCount, 2);
    std::memcpy(fmt + 12, &sampleRateValue, 4);
    std::memcpy(fmt + 16, &byteRate, 4);
    std::memcpy(fmt + 20, &blockAlign, 2);
    fmt[22] = 16;

    unsigned char dataHeader[8] = {'d', 'a', 't', 'a', 0, 0, 0, 0};
    std::memcpy(dataHeader + 4, &dataSize, 4);

    bool ok = writeBytes(file, riff, sizeof(riff))
        && writeBytes(file, fmt, sizeof(fmt))
        && writeBytes(file, dataHeader, sizeof(dataHeader));
    for (size_t frame = 0; ok && frame < frames; ++frame) {
        for (size_t channel = 0; channel < channels.size(); ++channel) {
            float sample = channels[channel][frame];
            if (sample > 1.0f) sample = 1.0f;
            if (sample < -1.0f) sample = -1.0f;
            const int16_t raw = static_cast<int16_t>(std::lround(sample * 32767.0f));
            unsigned char bytes[2];
            std::memcpy(bytes, &raw, 2);
            ok = writeBytes(file, bytes, sizeof(bytes));
        }
    }
    std::fclose(file);
    if (!ok) return fail("the write failed");
    return true;
}

} // namespace wav
} // namespace pitchnotes
