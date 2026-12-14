#!/usr/bin/env python3
"""Is the REFERENCE's pitch supported by the audio? (a spectral check)

WHY
    R-01 (the hand label) is still BLOCKED on the human's ear and D-71 is open;
    the reference every R1 number is scored against is R-02's ANNOTATOR PROXY.
    R-05 found that the two engines disagree sharply on the upper parts, and a
    spectral check says why: for a large share of the proxy's high notes there
    is MORE energy at the note's SUB-harmonics (an octave or two below the
    label) than at the note's own harmonic series.  That is the signature of a
    reference that labels a harmonic as if it were the fundamental.

WHAT IT DOES
    For every reference note it measures, in the note's own time span, from
    the given audio:
      own = the energy at the note's harmonic series (f0, 2f0, 3f0)
      sub = the energy at its sub-harmonics (f0/2, f0/4)
    and reports, per part and per MIDI band, how often own > sub.

WHAT IT IS NOT
    It is NOT a label and NOT a transcription.  It says what energy is there.
    It cannot tell a harmonic from a real high voice — only the human's ear
    (R-01/D-71) can.  What it CAN do is say which reference notes the audio
    does not support, so the human's ear can be spent on the ones that matter.

USAGE
    python3 Tests/Spikes/reference_support_check.py \
        --audio <wav> --reference Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv \
        --window 90 130 --out report.json
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import pathlib

import numpy as np

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
R04_HARNESS = REPO_ROOT / "Tests" / "Spikes" / "basicpitch_threshold_sweep.py"


def _load_r04():
    spec = importlib.util.spec_from_file_location("pitchnotes_r04", R04_HARNESS)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load the R-04 harness: {R04_HARNESS}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def band_energy(sig: np.ndarray, sr: int, f: float) -> float:
    """The magnitude at frequency f (linear interpolation of the rfft)."""
    if f <= 0 or f >= sr / 2:
        return 0.0
    spec = np.abs(np.fft.rfft(sig * np.hanning(len(sig))))
    freqs = np.fft.rfftfreq(len(sig), 1.0 / sr)
    return float(np.interp(f, freqs, spec))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--audio", required=True, help="the audio the reference annotates")
    ap.add_argument("--reference", default=str(REPO_ROOT / "Tests" / "Spikes" / "GroundTruth"
                                                / "spirit_of_god_90-130_proxy.csv"))
    ap.add_argument("--window", nargs=2, type=float, default=(90.0, 130.0))
    ap.add_argument("--out", required=True)
    ap.add_argument("--parts", nargs="*",
                    default=["T1", "T2", "BARITENOR", "BARITONE", "BASS"])
    args = ap.parse_args(argv)

    try:
        import soundfile as sf
    except ImportError as exc:  # pragma: no cover
        raise SystemExit(f"soundfile is required (pip install soundfile): {exc}")

    r04 = _load_r04()
    ref = r04.load_reference(pathlib.Path(args.reference))
    x, sr = sf.read(args.audio)
    if x.ndim > 1:
        x = x.mean(axis=1)
    x = x.astype(np.float64)

    lo, hi = args.window
    notes = []
    for n in ref:
        t0, t1 = max(n["start_s"], lo), min(n["end_s"], hi)
        a = int(t0 * sr) + int(0.02 * sr)
        b = min(len(x), int(t1 * sr) - int(0.02 * sr))
        if b - a < 1024:
            continue
        f0 = 440.0 * 2 ** ((n["midi"] - 69) / 12.0)
        if f0 > 2000:
            continue
        seg = x[a:b]
        own = sum(band_energy(seg, sr, f0 * h) for h in (1, 2, 3)) / 3.0
        sub = sum(band_energy(seg, sr, f0 / h) for h in (2, 4)) / 2.0
        notes.append({
            "part": n.get("part", "?"),
            "midi": n["midi"],
            "start_s": n["start_s"],
            "end_s": n["end_s"],
            "own": own,
            "sub": sub,
            "supported": own > sub,
            "ratio": (own / sub) if sub > 0 else None,
        })

    def agg(rows):
        if not rows:
            return {"n": 0}
        ratios = [min(r["ratio"], 999.0) for r in rows if r["ratio"] is not None]
        return {
            "n": len(rows),
            "supported_fraction": round(sum(1 for r in rows if r["supported"]) / len(rows), 4),
            "median_own_over_sub": round(float(np.median(ratios)), 4) if ratios else None,
        }

    report = {
        "stage": "r05-reference-support",
        "audio": {"path": str(args.audio), "sample_rate": int(sr), "seconds": round(len(x) / sr, 3)},
        "reference": {"path": str(args.reference),
                      "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
                      "notes": len(ref)},
        "window_s": list(args.window),
        "definition": {
            "own": "the mean magnitude at f0, 2f0, 3f0 in the note's own time span",
            "sub": "the mean magnitude at f0/2, f0/4 in the note's own time span",
            "supported": "own > sub",
            "caveat": ("a spectral check, NOT a label: it cannot tell a harmonic from a "
                       "real high voice. Only the human's ear (R-01/D-71) can settle it. "
                       "It says which reference notes the audio does not support, so the "
                       "ear can be spent there."),
        },
        "per_part": {p: agg([n for n in notes if n["part"] == p]) for p in args.parts},
        "per_band": {},
        "unsupported_notes": [n for n in notes if not n["supported"]],
        "note": ("the 'unsupported' list is where the human's ear should go first (R-01); "
                 "it is a pointer, not a correction."),
    }
    for blo, bhi in ((36, 48), (48, 55), (55, 62), (62, 67), (67, 72), (72, 90)):
        report["per_band"][f"{blo}-{bhi}"] = agg([n for n in notes if blo <= n["midi"] < bhi])

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=1))
    print(f"wrote {out}")
    print(f"{'part':10s} {'n':>4s} {'supported':>10s} {'median own/sub':>16s}")
    for p, a in report["per_part"].items():
        if a.get("n"):
            print(f"{p:10s} {a['n']:4d} {a['supported_fraction']:10.3f} "
                  f"{a['median_own_over_sub']:16.2f}")
    print()
    for band, a in report["per_band"].items():
        if a.get("n"):
            print(f"  MIDI {band:8s} n={a['n']:4d} supported={a['supported_fraction']:.3f} "
                  f"median own/sub={a['median_own_over_sub']:.2f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
