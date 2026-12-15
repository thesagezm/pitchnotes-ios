#!/usr/bin/env python3
"""Validate the Swift front end's ALGORITHM against upstream's torch HCQT (R-07).

This is the evidence behind the golden vector that EngineCore's
DettatoFrontEndTests reads: `dettato_hcqt_reference.py` (in this directory) is
a numpy mirror of the Swift front end, and this script compares that mirror
against upstream's OWN torch front end (dettato @097b0bd, Apache-2.0).

It needs TWO things that are deliberately NOT in the repository:

  · a checkout of upstream dettato (the code) at the pin, and
  · an audio excerpt (the REAL one is the user's own copyrighted recording —
    it stays out of git; a synthetic signal works too and is the default).

Usage:
  python3 -I Tests/Spikes/dettato_frontend_validation.py \
      --dettato-src /path/to/dettato/src \
      [--audio /path/to/excerpt.wav] \
      [--out Tests/Spikes/GroundTruth/r07-front-end-validation.json]

The numbers it prints are the ones recorded in the R-07 record: the max
absolute difference in the log domain and the argmax-bin agreement, for a
synthetic signal and for a real excerpt.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import pathlib
import sys

import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import dettato_hcqt_reference as ref  # noqa: E402

REPO_ROOT = HERE.parents[1]
DEFAULT_OUT = REPO_ROOT / "Tests/Spikes/GroundTruth/r07-front-end-validation.json"


def load_upstream(dettato_src: pathlib.Path):
    """Import upstream's frontend.py from a checkout (no install needed)."""
    path = dettato_src / "dettato/transcriber/frontend.py"
    if not path.exists():
        raise SystemExit(f"upstream frontend not found: {path}")
    spec = importlib.util.spec_from_file_location("dettato_frontend", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules["dettato_frontend"] = module
    spec.loader.exec_module(module)
    return module


def read_wav(path: pathlib.Path):
    """Read a wav file as float32 mono (the scipy reader handles IEEE float)."""
    from scipy.io import wavfile
    rate, data = wavfile.read(str(path))
    data = np.asarray(data)
    if data.ndim > 1:
        data = data.mean(axis=1)
    if not np.issubdtype(data.dtype, np.floating):
        data = data.astype(np.float32) / 32768.0
    return int(rate), data.astype(np.float32)


def compare(name: str, audio: np.ndarray, frontend, note: str) -> dict:
    import torch
    upstream = frontend.HCQT()
    with torch.no_grad():
        out = upstream(torch.from_numpy(audio[None, :]))
    torch_spec = out[0].numpy()  # (C, T, F)
    mirror = ref.hcqt(audio)        # (C, T, F)

    if tuple(torch_spec.shape) != tuple(mirror.shape):
        raise SystemExit(f"[{name}] SHAPE MISMATCH torch={torch_spec.shape} mirror={mirror.shape}")

    diff = np.abs(torch_spec.astype(np.float64) - mirror)
    per_channel = diff.max(axis=(1, 2)).tolist()
    argmax_agreement = float((torch_spec.argmax(axis=2) == mirror.argmax(axis=2)).mean())

    print(f"[{name}] frames={torch_spec.shape[1]} bins={torch_spec.shape[2]} "
          f"max|Δ|={diff.max():.6g} mean|Δ|={diff.mean():.6g} "
          f"argmax agreement={argmax_agreement * 100:.3f}%")
    print("        per-channel max|Δ|: " + " ".join(f"{v:.2e}" for v in per_channel))

    return {
        "case": name,
        "note": note,
        "frames": int(torch_spec.shape[1]),
        "bins": int(torch_spec.shape[2]),
        "max_abs_diff_log_domain": float(diff.max()),
        "mean_abs_diff_log_domain": float(diff.mean()),
        "per_channel_max_abs_diff": per_channel,
        "argmax_bin_agreement": argmax_agreement,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dettato-src", required=True,
                        help="upstream checkout's src/ directory (dettato @097b0bd)")
    parser.add_argument("--audio", default=None,
                        help="a wav excerpt (the default: the deterministic synthetic signal)")
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    args = parser.parse_args()

    frontend = load_upstream(pathlib.Path(args.dettato_src))

    results = []
    results.append(compare("synthetic-1s", ref.synthetic(1.0), frontend,
                           "the deterministic synthetic signal (NOT real audio)"))

    if args.audio:
        rate, data = read_wav(pathlib.Path(args.audio))
        window = data[:128000].astype(np.float64)
        results.append(compare("excerpt-8s-window", window, frontend,
                               f"the first 8 s of {pathlib.Path(args.audio).name} "
                               f"({rate} Hz, fed to the 16 kHz front end AS IS — the "
                               f"comparison is between two implementations of the same "
                               f"front end on the same samples)"))

    payload = {
        "stage": "r07-dettato-front-end",
        "label": "the Swift front end's ALGORITHM vs upstream's torch HCQT",
        "mirror": "Tests/Spikes/dettato_hcqt_reference.py (a numpy mirror of "
                  "Engine/Sources/EngineCore/Transcription/DettatoFrontEnd.swift)",
        "upstream": {
            "repo": "https://github.com/kobimusic/dettato",
            "pin": "097b0bd3061ff367e36d4f9a1b9970aa0a62ae1a",
            "file": "src/dettato/transcriber/frontend.py",
            "license": "Apache-2.0",
        },
        "why": ("the exported ONNX graph starts AFTER the front end (torch.stft has "
                "no ONNX equivalent), so the front end is ported natively — this "
                "record is the proof that the port computes upstream's spectrogram"),
        "bug_caught": ("the first Swift framing cut the frames at `nFFT/2 + t·hop`, a "
                       "whole window (2048 samples = 128 ms) late; torch.stft's "
                       "centre=True frames start at `t·hop - nFFT/2` in the original "
                       "signal — the mirror caught it"),
        "cases": results,
    }
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, indent=2) + "\n")
    print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
