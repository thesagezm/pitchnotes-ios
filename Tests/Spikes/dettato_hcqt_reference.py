#!/usr/bin/env python3
"""The numpy reference of the Swift front end (R-07).

This is the SAME algorithm as Engine/Sources/EngineCore/Transcription/DettatoFrontEnd.swift
— the sparse filterbank rows, the centred zero-padded STFT, the log, the
harmonic shifts — so that the Swift port can be validated against upstream's
torch HCQT BEFORE it runs on a device (and so that the golden vector the Swift
test reads is produced by the same arithmetic the Swift code performs).

Validated by `dettato_frontend_validation.py` against upstream's own torch
front end (dettato @097b0bd, Apache-2.0): <= 9.3e-4 absolute in the log
domain and 100 % argmax-bin agreement, on a synthetic signal and on a real
8 s excerpt.  It also CAUGHT the Swift's first framing, which cut the frames
a whole window (2048 samples = 128 ms) late.

numpy only — no torch here (the torch comparison lives in the validation
script).
"""
from __future__ import annotations

import numpy as np

SR = 16000
HOP = 160
N_BINS = 288
BPS = 3
FMIN = 27.5
LOG_EPS = 1e-5


def filterbank_row(index: int, n_fft: int, fmin: float, bps: float = BPS,
                   min_width_bins: float = 2.0):
    """One triangular row, sparse (start bin + weights) — the Swift `Row`."""
    n_freq = n_fft // 2 + 1
    step = SR / n_fft
    centre = fmin * 2.0 ** (index / (12.0 * bps))
    half_lo = centre * 2.0 ** (-1.0 / (12.0 * bps))
    half_hi = centre * 2.0 ** (1.0 / (12.0 * bps))
    width = max(half_hi - half_lo, min_width_bins * SR / n_fft)
    lo = centre - width / 2.0
    hi = centre + width / 2.0

    freqs = np.arange(n_freq) * step
    inside = np.nonzero((freqs > lo) & (freqs < hi))[0]
    if inside.size == 0:
        return 0, np.zeros(0, np.float32)
    start = int(inside[0])
    end = int(inside[-1])
    f = freqs[start:end + 1]
    up = (f - lo) / max(centre - lo, 1e-9)
    down = (hi - f) / max(hi - centre, 1e-9)
    values = np.maximum(0.0, np.minimum(up, down))
    total = values.sum()
    if total <= 0:
        return 0, np.zeros(0, np.float32)
    return start, (values / total).astype(np.float32)


def filterbank(n_bins: int, n_fft: int, fmin: float, bps: float = BPS):
    return [filterbank_row(i, n_fft, fmin, bps) for i in range(n_bins)]


def hann_window(n: int) -> np.ndarray:
    """torch.hann_window(n) — PERIODIC."""
    i = np.arange(n)
    return (0.5 - 0.5 * np.cos(2.0 * np.pi * i / n)).astype(np.float32)


def power_spectrum(audio: np.ndarray, n_fft: int, window: np.ndarray) -> np.ndarray:
    """The centred, zero-padded STFT's power — (frames, n_fft//2 + 1)."""
    frames = len(audio) // HOP
    half = n_fft // 2
    padded = np.zeros(half + len(audio) + half, np.float64)
    padded[half:half + len(audio)] = audio
    out = np.zeros((frames, n_fft // 2 + 1), np.float64)
    for t in range(frames):
        # torch.stft's centre=True framing: the frame starts at t·hop in the
        # PADDED signal, i.e. at t·hop − n_fft/2 in the original one.
        base = t * HOP
        frame = padded[base:base + n_fft] * window
        spectrum = np.fft.rfft(frame)
        out[t] = spectrum.real ** 2 + spectrum.imag ** 2
    return out


def hcqt(audio: np.ndarray, n_fft: int = 2048,
         harmonics=(0.5, 1, 2, 3, 4, 5, 6, 7), extra_nffts=(512,)) -> np.ndarray:
    """The front end's output — (channels, frames, bins), channel-major."""
    audio = np.asarray(audio, np.float64)
    frames = len(audio) // HOP
    shifts = [int(round(12 * BPS * np.log2(h))) for h in harmonics]
    low = min(0, min(shifts))
    high = max(0, max(shifts))
    bank = filterbank(N_BINS + high - low, n_fft, FMIN * 2.0 ** (low / (12.0 * BPS)))

    power = power_spectrum(audio, n_fft, hann_window(n_fft))
    log_freq = np.full((frames, len(bank)), np.log(LOG_EPS), np.float64)
    for b, (start, weights) in enumerate(bank):
        if weights.size == 0:
            # an EMPTY filterbank row (no FFT bin inside the triangle) is still
            # logged by upstream: matmul -> 0, log(0 + eps) = log(eps).
            continue
        log_freq[:, b] = np.log((power[:, start:start + weights.size] * weights).sum(axis=1)
                                + LOG_EPS)

    channels = []
    for shift in shifts:
        start = shift - low
        channel = np.full((frames, N_BINS), np.log(LOG_EPS), np.float64)
        take = min(N_BINS, len(bank) - start)
        if take > 0:
            channel[:, :take] = log_freq[:, start:start + take]
        channels.append(channel)

    for nf in extra_nffts:
        power_x = power_spectrum(audio, nf, hann_window(nf))
        bank_x = filterbank(N_BINS, nf, FMIN)
        channel = np.full((frames, N_BINS), np.log(LOG_EPS), np.float64)
        for b, (start, weights) in enumerate(bank_x):
            if weights.size == 0:
                continue
            channel[:, b] = np.log((power_x[:, start:start + weights.size] * weights).sum(axis=1)
                                   + LOG_EPS)
        channels.append(channel)

    return np.stack(channels, axis=0)


def synthetic(seconds: float = 1.0, seed: int = 20261214) -> np.ndarray:
    """A deterministic test signal — NOT real audio, and never called real audio."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    signal = np.zeros(n, np.float64)
    for k, amp in enumerate((1.0, 0.5, 0.25, 0.125), start=1):
        signal += amp * np.sin(2.0 * np.pi * 220.0 * k * t)
    signal += 0.3 * np.sin(2.0 * np.pi * 1000.0 * t)
    # a short fade so the edges are not a click
    fade = min(int(0.02 * SR), n // 2)
    envelope = np.ones(n)
    envelope[:fade] = np.linspace(0, 1, fade)
    envelope[-fade:] = np.linspace(1, 0, fade)
    return (signal * envelope * 0.25).astype(np.float32)
