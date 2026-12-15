// A minimal RIFF/WAVE reader (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHY IT EXISTS: the static host's CLI needs to read a WAV file, and the
// SDK's reference host reads one through libsndfile.  This reader is the
// repo's own — it keeps the shipped code free of a third-party audio
// dependency, and it lets the parity test use ONE file on both sides.
//
// WHAT IT READS: RIFF/WAVE with a `fmt ` chunk (PCM 8/16/24/32-bit and
// IEEE float 32/64-bit) and a `data` chunk.  Everything is read into
// memory; the files this reads are the test fixtures and the user's own
// local recordings, never files in git (the copyrighted audio stays out of
// the repository).

#ifndef PITCHNOTES_VAMP_WAV_FILE_H
#define PITCHNOTES_VAMP_WAV_FILE_H

#include <string>
#include <vector>

namespace pitchnotes {
namespace wav {

/// A decoded WAV file: one vector of samples per channel.
struct Audio {
    std::vector<std::vector<float>> channels;
    double sampleRate = 0.0;
    /// The frames per channel.
    size_t frameCount = 0;
};

/// Read a WAV file.
///
/// - Returns: true on success; on failure `error` says why.
bool read(const std::string& path, Audio* audio, std::string* error);

/// Write a WAV file (16-bit PCM) — used by the test to build its fixture.
bool write16(const std::string& path,
             const std::vector<std::vector<float>>& channels,
             double sampleRate,
             std::string* error);

} // namespace wav
} // namespace pitchnotes

#endif // PITCHNOTES_VAMP_WAV_FILE_H
