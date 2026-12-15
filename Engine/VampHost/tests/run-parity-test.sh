#!/usr/bin/env bash
# R-08's PARITY TEST (LETO's lane, under D-67's solo deviation).
#
# WHAT IT PROVES: the repo's STATIC host and the SDK's OWN BSD reference
# host (`vamp-simple-host`) produce the SAME CSV for the same plugin, the
# same input file and the same parameters — byte for byte.
#
# WHY THE REFERENCE HOST AND NOT SONIC ANNOTATOR: Sonic Annotator is a Qt
# application that is not installed on the build machines (and is GPL), and
# its feature list comes from the same SDK host adapter this test uses.  The
# SDK's reference host is the BSD, buildable, scriptable oracle — and the
# honest statement of what was compared is recorded in Docs/R1-VAMP-HOST.md.
#
# THE ORACLE IS BUILT OUT OF TREE: the SDK is checked out (or cloned) into a
# scratch directory at the PINNED upstream commit, and only its header and
# its BSD sources are used.  Nothing of it is copied into this repository
# except the public header (vendor/vamp-plugin-sdk/, BSD) — see that
# directory's README.
#
# USAGE:
#   Engine/VampHost/tests/run-parity-test.sh [build-directory]
#
# ENVIRONMENT:
#   VAMP_SDK_DIR  an existing checkout of vamp-plugin-sdk (pinned at
#                 44c2487).  If unset, the script clones it into the build
#                 directory.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "${HERE}/../../.." && pwd)"
BUILD="${1:-${TMPDIR:-/tmp}/pitchnotes-vamp-parity}"
SDK_PIN="44c2487"

mkdir -p "${BUILD}"

CXX="${CXX:-g++}"
CC="${CC:-gcc}"

echo "== R-08 parity test =="
echo "repo:  ${REPO}"
echo "build: ${BUILD}"

# ---------------------------------------------------------------- the SDK
if [ -n "${VAMP_SDK_DIR:-}" ] && [ -d "${VAMP_SDK_DIR}" ]; then
    SDK="${VAMP_SDK_DIR}"
else
    SDK="${BUILD}/vamp-plugin-sdk"
    if [ ! -d "${SDK}/.git" ]; then
        git clone --quiet https://github.com/vamp-plugins/vamp-plugin-sdk "${SDK}"
    fi
    git -C "${SDK}" fetch --quiet --all || true
    git -C "${SDK}" checkout --quiet "${SDK_PIN}"
fi
echo "sdk:   ${SDK} ($(git -C "${SDK}" rev-parse --short HEAD 2>/dev/null || echo unknown))"

# ------------------------------------------------- our host, CLI and plugin
echo "-- building the static host"
# The plugin is ALSO built as a shared object, but ONLY for the SDK's
# reference host, which loads plugins with dlopen.  Our own host links the
# plugin's source in STATICALLY — that is the whole point of the static
# registry (iOS cannot dlopen).
# The file is named `pitchtest.so` (no `lib` prefix) because the SDK's
# loader strips the extension from the file name and matches it against
# the library name in the plugin key.
"${CC}" -std=c99 -O2 -Wall -fPIC -shared \
    "${REPO}/Engine/VampHost/plugins/PitchTestPlugin/PitchTestPlugin.c" \
    -I"${REPO}/vendor/vamp-plugin-sdk" \
    -I"${REPO}/Engine/VampHost/plugins/PitchTestPlugin" \
    -o "${BUILD}/pitchtest.so" -lm

"${CXX}" -std=c++17 -O2 -Wall \
    -I"${REPO}/vendor/vamp-plugin-sdk" \
    -I"${REPO}/Engine/VampHost/include" \
    -I"${REPO}/Engine/VampHost/plugins/PitchTestPlugin" \
    -I"${REPO}/Engine/VampHost/tools" \
    "${REPO}/Engine/VampHost/src/VampHost.cpp" \
    "${REPO}/Engine/VampHost/src/VampPluginRegistry.cpp" \
    "${REPO}/Engine/VampHost/plugins/PitchTestPlugin/PitchTestPlugin.c" \
    "${REPO}/Engine/VampHost/tools/WavFile.cpp" \
    "${REPO}/Engine/VampHost/tools/vamp-host-cli.cpp" \
    -o "${BUILD}/vamp-host-cli" -lm

"${CXX}" -std=c++17 -O2 -Wall \
    -I"${REPO}/Engine/VampHost/tools" \
    "${REPO}/Engine/VampHost/tools/WavFile.cpp" \
    "${REPO}/Engine/VampHost/tools/make-test-wav.cpp" \
    -o "${BUILD}/make-test-wav" -lm

# --------------------------------------------- the SDK's reference host
echo "-- building the SDK's reference host (out of tree, BSD)"
"${CC}" -std=c99 -O2 -Wall -c "${SDK}/src/vamp-hostsdk/acsymbols.c" \
    -I"${SDK}" -o "${BUILD}/hostsdk-acsymbols.o"

"${CXX}" -std=c++11 -O2 -w \
    -I"${SDK}" \
    -I"${SDK}/vamp" \
    -I"${SDK}/vamp-hostsdk" \
    -I"${SDK}/src" \
    -I"${SDK}/src/vamp-hostsdk" \
    -I"${SDK}/host" \
    -I"${HERE}/reference-host/sndfile-shim" \
    -I"${REPO}/Engine/VampHost/tools" \
    "${SDK}/host/vamp-simple-host.cpp" \
    "${SDK}/src/vamp-hostsdk/Files.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginBufferingAdapter.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginChannelAdapter.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginHostAdapter.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginInputDomainAdapter.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginLoader.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginSummarisingAdapter.cpp" \
    "${SDK}/src/vamp-hostsdk/PluginWrapper.cpp" \
    "${SDK}/src/vamp-hostsdk/RealTime.cpp" \
    "${SDK}/src/vamp-hostsdk/host-c.cpp" \
    "${HERE}/reference-host/sndfile-shim/sndfile-shim.cpp" \
    "${REPO}/Engine/VampHost/tools/WavFile.cpp" \
    "${BUILD}/hostsdk-acsymbols.o" \
    -ldl -lm -o "${BUILD}/vamp-simple-host"

# ---------------------------------------------------------------- the run
# Every host invocation is bounded: a host that does not terminate must
# FAIL the test, not hang the machine.
HOST_TIMEOUT="${HOST_TIMEOUT:-120}"

echo "-- making the synthetic fixture"
timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" --list
timeout "${HOST_TIMEOUT}" "${BUILD}/make-test-wav" "${BUILD}/fixture.wav"

STATUS=0
for OUTPUT in pitch notes; do
    echo "-- comparing the '${OUTPUT}' output"
    VAMP_PATH="${BUILD}" timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-simple-host" \
        "pitchtest:pitchtest:${OUTPUT}" "${BUILD}/fixture.wav" \
        -o "${BUILD}/reference-${OUTPUT}.csv" >/dev/null 2>"${BUILD}/reference-${OUTPUT}.log" || {
            echo "FAIL: the reference host failed"; cat "${BUILD}/reference-${OUTPUT}.log"; STATUS=1; continue; }

    timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
        --output "${OUTPUT}" --csv "${BUILD}/ours-${OUTPUT}.csv" \
        >/dev/null 2>"${BUILD}/ours-${OUTPUT}.log" || {
            echo "FAIL: the static host failed"; cat "${BUILD}/ours-${OUTPUT}.log"; STATUS=1; continue; }

    if diff -u "${BUILD}/reference-${OUTPUT}.csv" "${BUILD}/ours-${OUTPUT}.csv" \
        > "${BUILD}/diff-${OUTPUT}.txt"; then
        echo "   identical ($(wc -l < "${BUILD}/ours-${OUTPUT}.csv") lines)"
    else
        echo "FAIL: the CSVs differ"
        head -40 "${BUILD}/diff-${OUTPUT}.txt"
        STATUS=1
    fi
done

# ------------------------------------------------- the contract conversion
echo "-- checking the contract conversion (the JSON notes)"
timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
    --output notes --json "${BUILD}/ours.json" >/dev/null 2>&1

python3 - "${BUILD}/ours.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
notes = data["notes"]
midi = [n["midi"] for n in notes]
print("   notes:", [(round(n["start_s"], 3), round(n["end_s"], 3), n["midi"]) for n in notes])
assert midi == [69, 72, 76], f"expected the synthetic A4/C5/E5 (69/72/76), got {midi}"
for note in notes:
    assert note["end_s"] > note["start_s"], "a note must have a duration"
print("   the contract conversion is correct (A4, C5, E5)")
PY

if [ "${STATUS}" -eq 0 ]; then
    echo "== R-08 parity test PASSED =="
else
    echo "== R-08 parity test FAILED =="
fi
exit "${STATUS}"
