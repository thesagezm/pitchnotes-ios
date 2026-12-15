#!/usr/bin/env python3
"""Emit the R-07 golden vector for the Swift front-end test.

The vector is produced by the numpy mirror (validated against upstream's torch
HCQT to <= 9.3e-4 absolute in the log domain, 100 % argmax agreement — see
dettato_frontend_validation.py and
Tests/Spikes/GroundTruth/r07-front-end-validation.json) and is checked into
the repo so the Swift port is verified on CI without a device, a model or a
network.

The signal is the mirror's deterministic SYNTHETIC test tone (NOT real audio —
the copyrighted excerpt never enters git); the Swift test regenerates it from
the parameters below.

  python3 -I Tests/Spikes/dettato_frontend_golden.py
"""
from __future__ import annotations

import json
import pathlib
import sys

import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import dettato_hcqt_reference as ref  # noqa: E402

OUT = HERE / "Fixtures/dettato_frontend_golden.json"

SAMPLE_FRAMES = [0, 30, 60, 99]
BIN_STRIDE = 4


def main() -> int:
    audio = ref.synthetic(1.0)
    spec = ref.hcqt(audio)  # (C, frames, bins)

    channels = []
    for c in range(spec.shape[0]):
        values = {}
        for frame in SAMPLE_FRAMES:
            row = spec[c, frame, ::BIN_STRIDE]
            values[str(frame)] = [round(float(v), 6) for v in row]
        argmax = [int(spec[c, f].argmax()) for f in range(spec.shape[1])]
        channels.append({"values": values, "argmax_bins": argmax})

    payload = {
        "label": "dettato HCQT front end — the golden vector for the Swift port (R-07)",
        "source": ("produced by the numpy mirror of EngineCore's DettatoFrontEnd, which "
                   "was validated against upstream's torch HCQT (dettato @097b0bd, "
                   "Apache-2.0) to <= 9.3e-4 absolute in the log domain, with 100 % "
                   "argmax-bin agreement on both a synthetic signal and the real 8 s "
                   "excerpt"),
        "licence_note": ("derived from the Apache-2.0 upstream's ALGORITHM (not from its "
                         "weights and not from any audio); the signal is synthetic"),
        "signal": {
            "kind": "synthetic",
            "sample_rate": ref.SR,
            "samples": int(audio.shape[0]),
            "seconds": 1.0,
            "parts": [{"frequency_hz": 220.0 * k, "amplitude": 2.0 ** -(k - 1)}
                      for k in (1, 2, 3, 4)],
            "extra_tone_hz": 1000.0,
            "extra_tone_amplitude": 0.3,
            "gain": 0.25,
            "fade_seconds": 0.02,
            "seed_note": "deterministic — no RNG",
        },
        "front_end": {
            "sample_rate": ref.SR,
            "hop": ref.HOP,
            "n_bins": ref.N_BINS,
            "bins_per_semitone": ref.BPS,
            "fmin": ref.FMIN,
            "log_epsilon": ref.LOG_EPS,
            "n_fft": 2048,
            "extra_nffts": [512],
            "harmonics": [0.5, 1, 2, 3, 4, 5, 6, 7],
            "shifts": [-36, 0, 36, 57, 72, 84, 93, 101],
        },
        "layout": {
            "sampled_frames": SAMPLE_FRAMES,
            "bin_stride": BIN_STRIDE,
            "bins_per_channel_per_frame": len(spec[0, 0, ::BIN_STRIDE]),
        },
        "tolerance": {
            "absolute_log_domain": 5e-3,
            "why": ("the Swift port accumulates the filterbank in Float32 and the mirror "
                    "in float64; the log domain near log(1e-5) = -11.5 amplifies the "
                    "absolute error, so the tolerance is stated in the log domain"),
        },
        "channels": channels,
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(payload, indent=1) + "\n")
    print("wrote", OUT, OUT.stat().st_size, "bytes")
    print("channels", len(channels), "frames", spec.shape[1])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
