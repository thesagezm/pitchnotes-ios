#!/usr/bin/env python3
"""R-03 — the CHANNEL question (Leto, R1 lane under D-67).

THE SUSPECT: the app's BYPASS arm folds the staged mix to mono with the
CHANNEL MEAN (`SourceOnlySeparator.run` — "the channel fold is the plain mean
of the interleaved channels"), and so does `PCMWaveReader` for every stem.  If
the two channels of a recording are NOT the same signal, the mean can cancel
energy that is present in BOTH channels (opposite phase) — and the model then
sees a mix with holes in it.  On an a cappella recording panned across the
stereo field this is a real possibility.

WHAT THIS MEASURES (on the source WAV, without any model):
  · the correlation of L and R;
  · the energy that SURVIVES the mean fold, as a fraction of the sum of the
    per-channel energies (the fold's "cancellation loss");
  · the same per second, so a passage where the channels drift apart is
    visible.

The app's own numbers for comparison: the bypass stem's RMS is the mean
fold's RMS, and the transcriber input's RMS is that stem resampled.

Usage:  python3 input_parity_channels.py <stereo-wav> [--json out.json]
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import input_parity as ip  # noqa: E402


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("wav")
    parser.add_argument("--json")
    args = parser.parse_args(argv)

    frames, rate, channels, _ = ip.read_wav(Path(args.wav))
    if channels != 2:
        print(f"{args.wav}: not a stereo file ({channels} ch) — nothing to compare")
        return 2
    grouped = frames.reshape(-1, 2)
    left = grouped[:, 0]
    right = grouped[:, 1]

    corr = float(np.corrcoef(left, right)[0, 1]) if left.std() > 0 and right.std() > 0 else 0.0
    energy_l = float(np.mean(left ** 2))
    energy_r = float(np.mean(right ** 2))
    energy_sum = energy_l + energy_r
    energy_mean = float(np.mean(((left + right) / 2.0) ** 2))
    # The fold's loss: the mean's energy vs what the two channels carried
    # separately.  0 dB = the fold lost nothing (identical channels).
    loss_db = 10.0 * math.log10(energy_mean / (energy_sum / 2.0)) if energy_sum > 0 else None
    loss_pct = (1.0 - (2.0 * energy_mean / energy_sum)) * 100.0 if energy_sum > 0 else None

    # Per second: where the two channels drift apart.
    seconds = left.size // rate
    per_second = []
    for s in range(seconds):
        sl = left[s * rate:(s + 1) * rate]
        sr = right[s * rate:(s + 1) * rate]
        e = float(np.mean(sl ** 2) + np.mean(sr ** 2))
        if e <= 0:
            continue
        m = float(np.mean(((sl + sr) / 2.0) ** 2))
        per_second.append({
            "second": s,
            "fold_loss_pct": (1.0 - (2.0 * m / e)) * 100.0,
            "corr": float(np.corrcoef(sl, sr)[0, 1]) if sl.std() > 0 and sr.std() > 0 else 0.0,
        })
    losses = [p["fold_loss_pct"] for p in per_second]
    worst = sorted(per_second, key=lambda p: -p["fold_loss_pct"])[:10]

    payload = {
        "source": {"path": str(args.wav), "sha256": ip.sha256_of(Path(args.wav))},
        "sample_rate": rate,
        "channels": channels,
        "duration_s": seconds,
        "l_r_correlation": corr,
        "energy_left_rms": math.sqrt(energy_l),
        "energy_right_rms": math.sqrt(energy_r),
        "fold_energy_loss_pct": loss_pct,
        "fold_energy_loss_db": loss_db,
        "per_second_loss_pct": {
            "min": min(losses) if losses else None,
            "median": float(np.median(losses)) if losses else None,
            "max": max(losses) if losses else None,
            "seconds_over_10pct": sum(1 for x in losses if x > 10.0),
        },
        "worst_seconds": worst,
    }
    text = json.dumps(payload, indent=2, sort_keys=True)
    if args.json:
        Path(args.json).parent.mkdir(parents=True, exist_ok=True)
        Path(args.json).write_text(text + "\n")
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
