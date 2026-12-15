// The libsndfile-API shim's implementation (R-08, LETO's lane, under D-67's
// solo deviation).
//
// It implements the four libsndfile calls the SDK's reference host makes, on
// top of the repo's own RIFF/WAVE reader (`Engine/VampHost/tools/WavFile.h`).
// The samples are interleaved on read, exactly as libsndfile does.

#include "sndfile.h"

#include <cstring>
#include <string>
#include <vector>

#include "WavFile.h"

struct SNDFILE_tag {
    std::vector<std::vector<float>> channels;
    sf_count_t position = 0;
    std::string error;
};

extern "C" {

SNDFILE* sf_open(const char* path, int mode, SF_INFO* sfinfo)
{
    if (mode != SFM_READ) return nullptr;
    SNDFILE* file = new SNDFILE_tag();
    pitchnotes::wav::Audio audio;
    std::string error;
    if (!pitchnotes::wav::read(path != nullptr ? path : "", &audio, &error)) {
        file->error = error;
        return file; // an open file with an error — sf_strerror reports it
    }
    file->channels = audio.channels;
    if (sfinfo != nullptr) {
        sfinfo->frames = static_cast<sf_count_t>(audio.frameCount);
        sfinfo->samplerate = static_cast<int>(audio.sampleRate + 0.5);
        sfinfo->channels = static_cast<int>(audio.channels.size());
        sfinfo->format = 0;
        sfinfo->sections = 0;
        sfinfo->seekable = 1;
    }
    return file;
}

sf_count_t sf_readf_float(SNDFILE* sndfile, float* ptr, sf_count_t frames)
{
    if (sndfile == nullptr || ptr == nullptr || frames <= 0) return 0;
    const sf_count_t channelCount = static_cast<sf_count_t>(sndfile->channels.size());
    if (channelCount == 0) return 0;
    const sf_count_t total = static_cast<sf_count_t>(sndfile->channels[0].size());
    sf_count_t available = total - sndfile->position;
    if (available < 0) available = 0;
    const sf_count_t count = (available < frames) ? available : frames;
    for (sf_count_t frame = 0; frame < count; ++frame) {
        for (sf_count_t channel = 0; channel < channelCount; ++channel) {
            ptr[frame * channelCount + channel] =
                sndfile->channels[static_cast<size_t>(channel)]
                                [static_cast<size_t>(sndfile->position + frame)];
        }
    }
    sndfile->position += count;
    return count;
}

int sf_close(SNDFILE* sndfile)
{
    if (sndfile == nullptr) return 0;
    delete sndfile;
    return 0;
}

const char* sf_strerror(SNDFILE* sndfile)
{
    if (sndfile == nullptr) return "null handle";
    return sndfile->error.empty() ? "no error" : sndfile->error.c_str();
}

} // extern "C"
