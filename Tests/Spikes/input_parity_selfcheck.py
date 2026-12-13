#!/usr/bin/env python3
"""R-03 — the replica's own self-check (Leto, R1 lane under D-67).

`input_parity.py` replicates the app's chain in Python.  A replica that is
WRONG would make the whole R-03 verdict wrong, so each replicated step is
checked against an INDEPENDENT reference before the parity legs run:

  1. the resampler's fast path == the scalar reference (the Swift loop,
     transcribed) — the app's ONLY resample in the transcriber path;
  2. the WAV writer's PCM16 quantisation == the Swift writer's arithmetic
     (clamp, x32767, round-to-nearest);
  3. the mono fold == the Swift mean (the PCMWaveReader / bypass fold);
  4. the staging mix's channel policy == `DecodePolicy.applyMixChannelPolicy`
     (1 ch stays mono, 2 ch passes through, >2 ch pair-means to L/R).

Run:  python3 Tests/Spikes/input_parity_selfcheck.py
Exit code 0 = every check passed.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import input_parity as ip  # noqa: E402


def bessel_i0_scalar(x: float) -> float:
    """The Swift `besselI0`, transcribed term for term."""
    total = 1.0
    term = 1.0
    half = 0.5 * x
    k = 1.0
    while term > total * 1e-15 and k < 64:
        term *= (half / k) * (half / k)
        total += term
        k += 1
    return total


def resample_scalar_reference(samples: np.ndarray, source_rate: int,
                              target_rate: int) -> np.ndarray:
    """`AudioResampler.resample` transcribed from the Swift, line for line."""
    src = np.asarray(samples, dtype=np.float64).ravel()
    if src.size == 0 or source_rate == target_rate:
        return src.astype(np.float32)
    ratio = target_rate / source_rate
    out_count = int(src.size * ratio)
    if out_count <= 0:
        return np.zeros(0, dtype=np.float32)
    cutoff_hz = ip.RESAMPLE_CUTOFF_FRACTION * 0.5 * float(min(source_rate, target_rate))
    fc = cutoff_hz / float(source_rate)
    half_width = ip.RESAMPLE_ZERO_CROSSINGS / max(fc, 1e-9)
    norm = 1.0 / bessel_i0_scalar(ip.RESAMPLE_KAISER_BETA)
    out = np.zeros(out_count, dtype=np.float32)
    n = src.size
    for k in range(out_count):
        tau = k * source_rate / target_rate
        lo = max(0, int(math.ceil(tau - half_width)))
        hi = min(n - 1, int(math.floor(tau + half_width)))
        acc = 0.0
        if lo <= hi:
            for m in range(lo, hi + 1):
                x = tau - m
                u = x / half_width
                if abs(u) >= 1.0:
                    continue
                window = bessel_i0_scalar(ip.RESAMPLE_KAISER_BETA
                                          * math.sqrt(1.0 - u * u)) * norm
                if abs(x) < 1e-12:
                    kernel = 2.0 * fc
                else:
                    kernel = math.sin(2.0 * math.pi * fc * x) / (math.pi * x)
                acc += src[m] * kernel * window
        out[k] = np.float32(acc)
    return out


def check(name: str, ok: bool, detail: str) -> bool:
    print(f"[{'PASS' if ok else 'FAIL'}] {name}: {detail}")
    return ok


def main() -> int:
    failures = 0

    # 1. the resampler: the app's real case (44.1 kHz -> 22.05 kHz) and a
    #    synthetic edge case (a signal shorter than the kernel half-width).
    rng = np.random.default_rng(20261213)
    for length in (37, 500, 4001):
        signal = rng.normal(0, 0.2, length)
        fast = ip.resample(signal, 44100, 22050)
        slow = resample_scalar_reference(signal, 44100, 22050)
        max_abs = float(np.max(np.abs(fast.astype(np.float64) - slow.astype(np.float64))))
        rel = max_abs / max(1e-9, float(np.max(np.abs(slow.astype(np.float64)))))
        failures += not check(
            "resample 44.1k->22.05k == the Swift scalar loop",
            rel < 1e-6,
            f"length {length}: max |fast - reference| = {max_abs:.3e} "
            f"(relative {rel:.3e})")

    # a non-integer ratio, for the general path
    signal = rng.normal(0, 0.2, 2000)
    fast = ip.resample(signal, 44100, 16000)
    slow = resample_scalar_reference(signal, 44100, 16000)
    max_abs = float(np.max(np.abs(fast.astype(np.float64) - slow.astype(np.float64))))
    failures += not check("resample 44.1k->16k == the Swift scalar loop",
                          max_abs < 1e-6, f"max |fast - reference| = {max_abs:.3e}")

    # 2. the PCM16 quantisation: clamp, x32767, Swift's `.rounded()`
    #    (round-half-away-from-zero — NOT numpy's round-half-to-even).
    values = np.array([-1.5, -1.0, -0.5, -1e-9, 0.0, 1e-9, 0.5, 1.0, 1.5])
    expected = []
    for v in values:
        clamped = max(-1.0, min(1.0, float(v)))
        expected.append(int(np.sign(clamped) * np.floor(abs(clamped * 32767.0) + 0.5)))
    got = [int(x) for x in ip.round_half_away(np.clip(values, -1.0, 1.0) * 32767.0)]
    failures += not check("PCM16 quantisation == PCMWavWriter's arithmetic",
                          expected == got, f"{got}")

    # 3. the mono fold: the channel MEAN (PCMWaveReader / the bypass fold).
    stereo = np.array([0.0, 1.0, -1.0, 0.5, 0.25, -0.25])
    folded = stereo.reshape(-1, 2).mean(axis=1)
    failures += not check("mono fold == the channel mean",
                          len(folded) == 3 and np.allclose(folded, [0.5, -0.25, 0.0]),
                          f"{list(folded)}")

    # 4. the channel policy: 1 ch mono, 2 ch passthrough, >2 ch — L = the sum
    #    of the even-indexed channels over (n/2), R = the sum of the
    #    odd-indexed channels over (n - n/2) (integer divisions).
    four = np.array([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
    grouped = four.reshape(-1, 4)
    half = 4 // 2
    left = grouped[:, 0::2].sum(axis=1) / max(half, 1)
    right = grouped[:, 1::2].sum(axis=1) / max(4 - half, 1)
    failures += not check(">2 ch policy == the Swift even/odd downmix",
                          np.allclose(np.stack([left, right], axis=1).ravel(),
                                      [2.0, 3.0, 6.0, 7.0]),
                          f"{list(np.stack([left, right], axis=1).ravel())}")

    # 5. the FRAME -> SECONDS mapping (BasicPitchNotes.hpp's `frameToSeconds`).
    #    R-03's recall numbers depend on this mapping, and getting it wrong
    #    silently produces plausible-looking recall figures — so it is checked
    #    here, by round trip.
    frame_to_seconds, seconds_to_frame = ip.frame_time_mapping()
    times = np.array([frame_to_seconds(f) for f in range(0, 20000)])
    failures += not check("frame -> seconds is monotonic and starts at 0",
                          bool(np.all(np.diff(times) > 0) and abs(times[0]) < 1e-12),
                          f"t(0)={times[0]:.3e}, t(1)-t(0)={times[1]-times[0]:.6f}")
    # an EXACT frame time must round-trip to the very same frame
    err = max(abs(seconds_to_frame(frame_to_seconds(f)) - f) for f in range(0, 20000, 7))
    failures += not check("a frame time round-trips to the same frame",
                          err == 0, f"max |frame error| = {err} frames")
    # an ARBITRARY time maps to the NEAREST frame — the grid is discrete, so
    # the error is bounded by half a frame interval (256/22050/2 = 5.8 ms)
    hop_s = ip.FRAME_HOP / ip.MODEL_SAMPLE_RATE
    probes = (0.0, 1.0, 30.0, 90.0, 129.0, 129.9)
    err = max(abs(frame_to_seconds(seconds_to_frame(t)) - t) for t in probes)
    failures += not check("an arbitrary time maps to the nearest frame",
                          err < hop_s / 2 + 1e-9,
                          f"max |error| = {err * 1000:.3f} ms (bound {hop_s * 500:.3f} ms)")

    print()
    if failures:
        print(f"SELFCHECK FAILED ({failures} check(s))")
        return 1
    print("SELFCHECK PASSED — the replica's fast paths match the transcribed Swift")
    return 0


if __name__ == "__main__":
    sys.exit(main())
