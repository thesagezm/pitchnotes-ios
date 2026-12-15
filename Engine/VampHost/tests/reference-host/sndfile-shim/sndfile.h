/* A minimal libsndfile-API SHIM (R-08, LETO's lane, under D-67's solo
 * deviation).
 *
 * WHY IT EXISTS: the SDK's own BSD reference host (`vamp-simple-host`) reads
 * its input through libsndfile.  R-08's parity test builds that reference
 * host OUT OF TREE (from the pinned upstream SDK) and compares its CSV with
 * ours — but libsndfile's DEVELOPMENT package is not installed on the build
 * machines, and installing system packages in CI is a dependency this test
 * does not need.
 *
 * So the reference host is compiled against THIS header and THIS
 * implementation: the handful of libsndfile calls it makes (`sf_open`,
 * `sf_readf_float`, `sf_close`, `sf_strerror`) over the repo's own RIFF/WAVE
 * reader.  The reference host's own code is untouched — it is the SDK's,
 * compiled from the pinned upstream checkout.
 *
 * THIS IS NOT LIBSNDFILE and does not pretend to be: it reads WAV only (no
 * FLAC, no OGG), and it exists to make the oracle runnable.  The licence of
 * libsndfile itself (LGPL) is irrelevant here because no libsndfile code is
 * copied or linked — this is an independent implementation of a documented
 * API subset.
 */

#ifndef PITCHNOTES_SNDFILE_SHIM_H
#define PITCHNOTES_SNDFILE_SHIM_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef int64_t sf_count_t;

typedef struct SNDFILE_tag SNDFILE;

typedef struct SF_INFO {
    sf_count_t frames;
    int samplerate;
    int channels;
    int format;
    int sections;
    int seekable;
} SF_INFO;

#define SFM_READ 0x10

SNDFILE* sf_open(const char* path, int mode, SF_INFO* sfinfo);
sf_count_t sf_readf_float(SNDFILE* sndfile, float* ptr, sf_count_t frames);
int sf_close(SNDFILE* sndfile);
const char* sf_strerror(SNDFILE* sndfile);

#ifdef __cplusplus
}
#endif

#endif /* PITCHNOTES_SNDFILE_SHIM_H */
