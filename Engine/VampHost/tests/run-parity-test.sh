#!/usr/bin/env bash
# R-08's PARITY TEST (LETO's lane, under D-67's solo deviation).
#
# WHAT IT PROVES: the repo's STATIC host and the SDK's OWN BSD reference
# host (`vamp-simple-host`) produce the SAME CSV for the same plugin, the
# same input file and the same parameters — byte for byte.
#
# IT ALSO BUILDS AND RUNS THE C ABI BRIDGE (`VampHostBridge.cpp`) — the file
# the Swift seam calls, and the file ONLY the iOS archive compiled until
# 2026-12-26.  Four archive failures in a row were in the bridge and its
# Swift seam: this job built the CLI, the host and the plugin, but never the
# bridge, so its FIRST compile was a 45-minute macOS job and every error
# behind the first one needed another.  The bridge is now compiled here with
# the app target's own flags, linked, and RUN — plainly, under
# AddressSanitizer + UBSan, and under ThreadSanitizer.  The first time it
# was ever run, AddressSanitizer found a heap use-after-free in it
# (Docs/R1-VAMP-HOST.md).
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
#   VAMP_SDK_DIR            an existing checkout of vamp-plugin-sdk (pinned at
#                           44c2487).  If unset, the script clones it into
#                           the build directory.
#   HOST_TIMEOUT            seconds per program run (default 120).
#   VAMP_PARITY_SANITIZERS  "1" (default) builds and runs the sanitised
#                           bridge proofs; "0" skips them (a loud SKIP line
#                           is printed — the proof did NOT happen).
#   VAMP_PARITY_REQUIRE_TSAN  "1" makes "ThreadSanitizer could not start on
#                           this kernel" a FAILURE instead of a loud SKIP.
#                           A REPORTED race is always a failure.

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

# Every check below ORs its failure into this; the exit code is the verdict.
STATUS=0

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

# --------------------------------------------- the C ABI bridge (R-08/R-09)
# The bridge is what the Swift seam (`VampHostBridge.swift`) calls, and it
# is compiled with the APP TARGET'S OWN flags (project.yml: gnu++17, the
# four header search paths, PERSONAL_RESEARCH_STACK=1) so that what compiles
# here is what the iOS archive compiles.  `tests/bridge-smoke.cpp` then
# drives it the way the seam does: the plugin list, the parameter
# declarations (a quantized knob WITH value names — the path where the
# errors were), a parameterised run, the value the plugin reports back,
# every error path, overlapping runs on eight threads, and release.
BRIDGE_INCLUDES=(
    "-I${REPO}/Engine/VampHost"
    "-I${REPO}/Engine/VampHost/include"
    "-I${REPO}/Engine/VampHost/plugins/PitchTestPlugin"
    "-I${REPO}/vendor/vamp-plugin-sdk"
)

# build_smoke <tag> [extra compiler flags…] -> ${BUILD}/smoke-<tag>/bridge-smoke
build_smoke() {
    local TAG="$1"; shift
    local OUT="${BUILD}/smoke-${TAG}"
    local SOURCE OBJECT
    rm -rf "${OUT}"; mkdir -p "${OUT}"
    for SOURCE in src/VampHost.cpp src/VampPluginRegistry.cpp VampHostBridge.cpp \
                  tools/WavFile.cpp tests/bridge-smoke.cpp; do
        OBJECT="${OUT}/$(echo "${SOURCE}" | tr '/' '_').o"
        "${CXX}" -std=gnu++17 -Wall -Wextra -Wno-unused-parameter \
            -DPERSONAL_RESEARCH_STACK=1 "${BRIDGE_INCLUDES[@]}" "$@" \
            -c "${REPO}/Engine/VampHost/${SOURCE}" -o "${OBJECT}" || return 1
    done
    "${CC}" -std=c99 -Wall -Wextra -DPERSONAL_RESEARCH_STACK=1 \
        "${BRIDGE_INCLUDES[@]}" "$@" \
        -c "${REPO}/Engine/VampHost/plugins/PitchTestPlugin/PitchTestPlugin.c" \
        -o "${OUT}/PitchTestPlugin.o" || return 1
    "${CXX}" "$@" "${OUT}"/*.o -o "${OUT}/bridge-smoke" -pthread -lm
}

echo "-- building the C ABI bridge (the app target's own flags)"
if build_smoke plain -O2; then
    echo "   built: smoke-plain/bridge-smoke"
else
    echo "FAIL: the C ABI bridge did not compile with the app target's flags (the errors above are what the iOS archive would report)"
    STATUS=1
fi

# The COMMERCIAL configuration of the BRIDGE — the same check `build-ipa`
# runs on macOS (D-68 §1/§3): compiled WITHOUT the flag, the bridge must
# carry no `pitchnotes_vamp` symbol at all, so the commercial build cannot
# reach a plugin.
"${CXX}" -std=c++17 -O2 -Wall "${BRIDGE_INCLUDES[@]}" \
    -c "${REPO}/Engine/VampHost/VampHostBridge.cpp" \
    -o "${BUILD}/bridge-commercial.o"
COMMERCIAL_SYMBOLS="$(nm -g "${BUILD}/bridge-commercial.o" | grep -c 'pitchnotes_vamp' || true)"
if [ "${COMMERCIAL_SYMBOLS}" != "0" ]; then
    echo "FAIL: the COMMERCIAL configuration still carries the VAMP bridge (${COMMERCIAL_SYMBOLS} pitchnotes_vamp symbols) — D-68 §1's exclusion is broken"
    STATUS=1
else
    echo "   the commercial configuration of the bridge carries no pitchnotes_vamp symbol (D-68 §1 holds)"
fi

# The sanitised builds are made here too, so a toolchain that cannot build
# them is reported as such BEFORE anything is claimed about them.
SANITIZERS="${VAMP_PARITY_SANITIZERS:-1}"
SANITIZER_BUILT=0
if [ "${SANITIZERS}" = "1" ]; then
    echo "-- building the sanitised bridges"
    if build_smoke asan -fsanitize=address,undefined -fno-sanitize-recover=all \
            -fno-omit-frame-pointer -g -O1 \
        && build_smoke tsan -fsanitize=thread -fno-omit-frame-pointer -g -O1; then
        SANITIZER_BUILT=1
        echo "   built: smoke-asan/bridge-smoke (AddressSanitizer + UBSan), smoke-tsan/bridge-smoke (ThreadSanitizer)"
    else
        echo "FAIL: the sanitised bridges did not build (g++/clang++ with libasan + libtsan is required; VAMP_PARITY_SANITIZERS=0 skips the sanitised proofs explicitly)"
        STATUS=1
    fi
else
    echo "SKIP: the sanitised bridge proofs are DISABLED (VAMP_PARITY_SANITIZERS=0) — they did NOT run"
fi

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

# ------------------------------------------------ the C ABI bridge, RUN
# The same call sequence the Swift seam makes, against the same fixture.
# Each log is kept (and uploaded by CI) so a failure can be read after the
# job log has expired.
if [ ! -x "${BUILD}/smoke-plain/bridge-smoke" ]; then
    echo "SKIP: the plain bridge was not built (see the compile errors above)"
else
    echo "-- running the C ABI bridge (plain)"
    # `|| true`: a failing run must reach the verdict below, not abort here.
    timeout "${HOST_TIMEOUT}" "${BUILD}/smoke-plain/bridge-smoke" \
        "${BUILD}/fixture.wav" pitchtest 2>&1 | tee "${BUILD}/bridge-smoke.log" || true
    if ! grep -q '== bridge smoke test PASSED ==' "${BUILD}/bridge-smoke.log"; then
        echo "FAIL: the C ABI bridge's smoke test did not pass (see above)"
        STATUS=1
    fi
fi

# A helper for the sanitised runs: run, keep the log, print it, and say
# whether a sanitizer REPORTED something.  `setarch -R` turns address-space
# randomisation off for that one child process: ThreadSanitizer cannot map
# its shadow memory under a kernel whose randomisation entropy is higher
# than it expects (it dies with "unexpected memory mapping" before main),
# and this is the unprivileged fix — no sysctl, nothing else is affected.
run_sanitized() {
    local TAG="$1"; shift
    local OPTIONS="$1"; shift
    local BINARY="${BUILD}/smoke-${TAG}/bridge-smoke"
    local LOG="${BUILD}/bridge-smoke-${TAG}.log"
    echo "-- running the C ABI bridge (${TAG})"
    set +e
    env ${OPTIONS} timeout "${HOST_TIMEOUT}" "${BINARY}" "${BUILD}/fixture.wav" pitchtest > "${LOG}" 2>&1
    local CODE=$?
    if grep -q 'unexpected memory mapping' "${LOG}" && command -v setarch >/dev/null 2>&1; then
        echo "   the sanitizer could not map its shadow memory under this kernel's ASLR — retrying with randomisation off for this process only (setarch -R)"
        env ${OPTIONS} timeout "${HOST_TIMEOUT}" setarch "$(uname -m)" -R "${BINARY}" \
            "${BUILD}/fixture.wav" pitchtest > "${LOG}" 2>&1
        CODE=$?
    fi
    set -e
    sed 's/^/   /' "${LOG}"
    grep -q '== bridge smoke test PASSED ==' "${LOG}" && [ "${CODE}" -eq 0 ]
}

if [ "${SANITIZERS}" != "1" ]; then
    echo "SKIP: the sanitised bridge proofs are DISABLED (VAMP_PARITY_SANITIZERS=0) — they did NOT run"
elif [ "${SANITIZER_BUILT}" != "1" ]; then
    echo "SKIP: the sanitised bridge proofs did NOT run (the sanitised builds failed — see above)"
else
    # `halt_on_error` matters: a racy build reports EVERY race, and the flood
    # runs for minutes.  Stop at the first one and keep its report.
    if run_sanitized asan 'ASAN_OPTIONS=detect_leaks=1:halt_on_error=1' \
            && ! grep -qE 'ERROR: (Address|Leak)Sanitizer|runtime error:|UndefinedBehaviorSanitizer' \
                    "${BUILD}/bridge-smoke-asan.log"; then
        echo "   AddressSanitizer + UBSan: nothing to report (no use-after-free, no leak, no undefined behaviour)"
    else
        echo "FAIL: AddressSanitizer/UBSan reported something in the C ABI bridge (see the report above)"
        STATUS=1
    fi
    if run_sanitized tsan 'TSAN_OPTIONS=halt_on_error=1'; then
        echo "   ThreadSanitizer: no data race in 8 threads x 6 rounds of overlapping calls"
    elif grep -qE 'WARNING: ThreadSanitizer|SUMMARY: ThreadSanitizer' "${BUILD}/bridge-smoke-tsan.log"; then
        # TSan stops at the FIRST report, which may be a data race or (as on
        # the pre-fix control) the heap use-after-free it also detects.
        echo "FAIL: ThreadSanitizer reported a race or a use-after-free in the C ABI bridge (see the report above)"
        STATUS=1
    elif [ "${VAMP_PARITY_REQUIRE_TSAN:-0}" = "1" ]; then
        echo "FAIL: ThreadSanitizer could not run here (VAMP_PARITY_REQUIRE_TSAN=1)"
        STATUS=1
    else
        echo "SKIP: ThreadSanitizer could NOT run on this machine (its output is above) — the thread-safety proof did NOT happen"
    fi
fi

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

# The QUANTIZED parameter, with its VALUE NAMES, TOGETHER with the knob it
# scales — against the same oracle.  `bias-unit=1` ("octaves") makes
# `pitch-bias=1` an octave, so both hosts must produce the notes exactly one
# octave up.  This is the parameter shape the real plugins expose (Silvet's
# instrument packs), and the bridge's value-name path is its own code.
for OUTPUT in pitch notes; do
    VAMP_PATH="${BUILD}" timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-simple-host" \
        "pitchtest:pitchtest:${OUTPUT}" "${BUILD}/fixture.wav" \
        -P "bias-unit=1" -P "pitch-bias=1" \
        -o "${BUILD}/reference-param-octave-${OUTPUT}.csv" >/dev/null \
        2>"${BUILD}/reference-param-octave-${OUTPUT}.log" || {
            echo "FAIL: the reference host failed with bias-unit=1 + pitch-bias=1"; STATUS=1; continue; }

    timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
        --output "${OUTPUT}" --param "bias-unit=1" --param "pitch-bias=1" \
        --csv "${BUILD}/ours-param-octave-${OUTPUT}.csv" \
        >/dev/null 2>"${BUILD}/ours-param-octave-${OUTPUT}.log" || {
            echo "FAIL: the static host failed with bias-unit=1 + pitch-bias=1"; STATUS=1; continue; }

    if diff -u "${BUILD}/reference-param-octave-${OUTPUT}.csv" \
               "${BUILD}/ours-param-octave-${OUTPUT}.csv" \
            > "${BUILD}/diff-param-octave-${OUTPUT}.txt"; then
        echo "   bias-unit=1 + pitch-bias=1 on '${OUTPUT}': identical ($(wc -l < "${BUILD}/ours-param-octave-${OUTPUT}.csv") lines)"
    else
        echo "FAIL: the CSVs differ with bias-unit=1 + pitch-bias=1 on '${OUTPUT}'"
        head -20 "${BUILD}/diff-param-octave-${OUTPUT}.txt"
        STATUS=1
    fi
done
timeout "${HOST_TIMEOUT}" "${BUILD}/vamp-host-cli" pitchtest "${BUILD}/fixture.wav" \
    --output notes --param "bias-unit=1" --param "pitch-bias=1" \
    --json "${BUILD}/ours-param-octave.json" >/dev/null 2>&1 || true
python3 - "${BUILD}/ours-param-octave.json" "${BUILD}/ours-param-pitch-bias-12-notes.csv" \
        "${BUILD}/ours-param-octave-notes.csv" <<'PY' || STATUS=1
import json, pathlib, re, sys

data = json.load(open(sys.argv[1]))
applied = {p["identifier"]: p["value"] for p in data.get("applied_parameters", [])}
print("   applied parameters (two knobs):", applied)
# The plugin reports what it TOOK: the quantized knob snaps to its step.
assert applied.get("bias-unit") == 1.0, f"the quantized parameter was not reported: {applied}"
assert applied.get("pitch-bias") == 1.0, f"the second parameter was not reported: {applied}"

def notes(path):
    return [int(m.group(1)) for m in
            (re.search(r":\s*(-?\d+)\s", line) for line in open(path)) if m]

octave, semitones = notes(sys.argv[2]), notes(sys.argv[3])
print("   bias-unit=octaves + pitch-bias=1:", octave, "== pitch-bias=12:", semitones)
assert octave == semitones == [81, 84, 88], f"the quantized unit did not scale the bias: {octave} vs {semitones}"
print("   a quantized parameter with value names reaches the plugin and scales the other knob (identical in both hosts)")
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
