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
SDK_PIN="44c2487763eb248a933e9eff9169cfadee375009"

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
    # The pin is the FULL commit sha, so the checkout never depends on a
    # short sha resolving in a shallow clone.
    git -C "${SDK}" fetch --quiet origin "${SDK_PIN}" 2>/dev/null || git -C "${SDK}" fetch --quiet --all || true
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
#
# `PERSONAL_RESEARCH_STACK` is defined here because the registry only
# registers a plugin in that configuration (D-68 §1) — this Linux build IS
# the personal/research configuration.
"${CC}" -std=c99 -O2 -Wall -fPIC -shared -DPERSONAL_RESEARCH_STACK=1 \
    "${REPO}/Engine/VampHost/plugins/PitchTestPlugin/PitchTestPlugin.c" \
    -I"${REPO}/vendor/vamp-plugin-sdk" \
    -I"${REPO}/Engine/VampHost/plugins/PitchTestPlugin" \
    -o "${BUILD}/pitchtest.so" -lm

"${CXX}" -std=c++17 -O2 -Wall -DPERSONAL_RESEARCH_STACK=1 \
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

# The COMMERCIAL configuration (D-68 §1): the same sources, compiled WITHOUT
# `PERSONAL_RESEARCH_STACK`.  No plugin may be registered — that is the
# "flip, not a rip-out" the ruling asks for, and this build is the proof
# that the flip excludes the stack.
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
    -o "${BUILD}/vamp-host-cli-commercial" -lm

# --------------------------------------------- the SDK's reference host
echo "-- building the SDK's reference host (out of tree, BSD)"
"${CC}" -std=c99 -O2 -Wall -c "${SDK}/src/vamp-hostsdk/acsymbols.c" \
    -I"${SDK}" -o "${BUILD}/hostsdk-acsymbols.o"

# R-09: the reference host as upstream ships it cannot set a plugin's
# PARAMETERS, so the parameterised parity check needs an oracle that can.
# The SDK is BSD, so we may modify it — but we do NOT copy its code into
# this repository: the patch below is applied to the scratch checkout, and
# the patched file lives only in the build directory.
mkdir -p "${BUILD}/host"
cp "${SDK}/host/vamp-simple-host.cpp" "${BUILD}/host/vamp-simple-host.cpp"
patch --quiet -p0 -d "${BUILD}" \
    < "${HERE}/reference-host/parameter-support.patch"

"${CXX}" -std=c++11 -O2 -w \
    -I"${SDK}" \
    -I"${SDK}/vamp" \
    -I"${SDK}/vamp-hostsdk" \
    -I"${SDK}/src" \
    -I"${SDK}/src/vamp-hostsdk" \
    -I"${SDK}/host" \
    -I"${HERE}/reference-host/sndfile-shim" \
    -I"${REPO}/Engine/VampHost/tools" \
    "${BUILD}/host/vamp-simple-host.cpp" \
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

# -------------------------------------------- the PARAMETERS (R-09)
# The plugin's parameters are set BEFORE the plugin is initialised (the
# Vamp API's rule), and both hosts must then produce the SAME CSV — so the
# parameterised run is proved against the same oracle as the default run.
echo "-- checking the plugin's parameters (R-09)"
PARAMETERS="$(timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest --params || true)"
echo "${PARAMETERS}" | sed 's/^/   /'
if ! echo "${PARAMETERS}" | grep -q "pitch-bias"; then
    echo "FAIL: the host does not report the plugin's parameters"
    STATUS=1
fi

for PARAM in "pitch-bias=12" "confidence-scale=0.5"; do
    NAME="$(echo "${PARAM}" | tr '=' '-')"
    for OUTPUT in pitch notes; do
        VAMP_PATH="${BUILD}" timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-simple-host" \
            "pitchtest:pitchtest:${OUTPUT}" "${BUILD}/fixture.wav" \
            -P "${PARAM}" \
            -o "${BUILD}/reference-param-${NAME}-${OUTPUT}.csv" >/dev/null \
            2>"${BUILD}/reference-param-${NAME}-${OUTPUT}.log" || {
                echo "FAIL: the reference host failed with ${PARAM}"; STATUS=1; continue; }

        timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
            --output "${OUTPUT}" --param "${PARAM}" \
            --csv "${BUILD}/ours-param-${NAME}-${OUTPUT}.csv" \
            >/dev/null 2>"${BUILD}/ours-param-${NAME}-${OUTPUT}.log" || {
                echo "FAIL: the static host failed with ${PARAM}"; STATUS=1; continue; }

        if diff -u "${BUILD}/reference-param-${NAME}-${OUTPUT}.csv" \
                   "${BUILD}/ours-param-${NAME}-${OUTPUT}.csv" \
            > "${BUILD}/diff-param-${NAME}-${OUTPUT}.txt"; then
            echo "   ${PARAM} on '${OUTPUT}': identical ($(wc -l < "${BUILD}/ours-param-${NAME}-${OUTPUT}.csv") lines)"
        else
            echo "FAIL: the CSVs differ with ${PARAM} on '${OUTPUT}'"
            head -20 "${BUILD}/diff-param-${NAME}-${OUTPUT}.txt"
            STATUS=1
        fi
    done
done

# The parameter must actually CHANGE the output — otherwise the parity above
# would prove nothing (two identical runs would match, parameter or not).
if diff -q "${BUILD}/ours-pitch.csv" "${BUILD}/ours-param-confidence-scale-0.5-pitch.csv" >/dev/null; then
    echo "FAIL: the confidence-scale parameter did not change the output"
    STATUS=1
else
    echo "   the confidence-scale parameter changed the output, as it must"
fi

# The SHIFT must reach the NOTE conversion too: `pitch-bias=12` must move
# every note up by exactly an octave in OUR output (and, by the parity
# above, in the reference host's).  A parameter that only reached the pitch
# frames would leave the notes untouched.
python3 - "${BUILD}/ours-notes.csv" "${BUILD}/ours-param-pitch-bias-12-notes.csv" <<'PY'
import re, sys

def notes(path):
    out = []
    for line in open(path):
        m = re.search(r":\s*(-?\d+)\s", line)
        if m:
            out.append(int(m.group(1)))
    return out

default = notes(sys.argv[1])
shifted = notes(sys.argv[2])
print("   default notes:", default, "-> pitch-bias=12:", shifted)
assert default == [69, 72, 76], f"the default notes changed: {default}"
assert shifted == [n + 12 for n in default], f"the parameter did not reach the notes: {shifted}"
print("   the parameter reached the note conversion (an exact octave)")
PY

# The host reports the value the PLUGIN took, not the value it was asked for.
timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
    --output notes --param "pitch-bias=7" --json "${BUILD}/ours-param.json" >/dev/null 2>&1
python3 - "${BUILD}/ours-param.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
applied = {p["identifier"]: p["value"] for p in data.get("applied_parameters", [])}
print("   applied parameters:", applied)
assert applied.get("pitch-bias") == 7.0, f"the plugin did not report the parameter: {applied}"
print("   the plugin reports the parameter the host applied")
PY

# -------------------------------------------- the commercial exclusion
echo "-- checking the commercial exclusion (D-68 §1)"
COMMERCIAL_PLUGINS="$(timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli-commercial" --list || true)"
if [ -n "${COMMERCIAL_PLUGINS}" ]; then
    echo "FAIL: a plugin is registered without PERSONAL_RESEARCH_STACK:"
    echo "${COMMERCIAL_PLUGINS}"
    STATUS=1
else
    echo "   no plugin is registered without PERSONAL_RESEARCH_STACK"
fi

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
