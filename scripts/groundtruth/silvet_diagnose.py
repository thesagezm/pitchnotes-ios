#!/usr/bin/env python3
"""R-09 — WHERE does Silvet miss: the PITCH, or the TIMING?

The sweep (`scripts/groundtruth/silvet_sweep.py`) says how many notes Silvet
gets right at the gate's ±100 ms onset tolerance.  This script says **why**,
so R1's next step is aimed rather than guessed:

  1. a TIMING miss — the right MIDI exists, but its onset is outside the
     tolerance.  Measured as recall/precision against a SWEEP of onset
     tolerances (50 … 500 ms) and as the signed onset error of the pairs
     that do match;
  2. a PITCH miss — no estimate note of that MIDI at all, or only an
     octave away (the strict-vs-octave gap);
  3. a DURATION miss — Silvet's own note length against the reference note's
     span (a note that is right but too short to be sung along to).

The conventions are the repo's own: the R-02 annotator proxy (NOT a hand
label — D-71 is open), `scripts/groundtruth/score.py:match_notes`, ±100 ms.

NO SILVET CODE IS IN HERE: this reads Silvet's OWN CSV output (the format the
SDK's reference host writes) and scores it.

USAGE:

    python3 scripts/groundtruth/silvet_diagnose.py \
        --csv <silvet output csv> [--label <name>] \
        --out-json Tests/Spikes/GroundTruth/r09-silvet-diagnosis.json
"""
import argparse
import csv
import json
import math
import re
import sys
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts" / "groundtruth"))
import score as repo_score  # noqa: E402

WINDOW = (90.0, 130.0)
TOL_S = 0.100
MODEL_SAMPLE_RATE = 22050
FRAME_HOP = 256
FPS = MODEL_SAMPLE_RATE / FRAME_HOP

PROXY = REPO / "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv"

LINE = re.compile(r"^\s*([-\d.]+)(?:,\s*([-\d.]+))?:\s*(.*)$")


def load_proxy():
    rows = []
    with PROXY.open() as fh:
        for row in csv.DictReader(fh):
            rows.append({"part": row["part"].upper(),
                         "start_s": float(row["start_s"]),
                         "end_s": float(row["end_s"]),
                         "midi": int(row["midi"])})
    return rows


def parse_silvet(path, offset_s):
    out = []
    for raw in path.read_text().splitlines():
        if not raw.strip():
            continue
        m = LINE.match(raw)
        if not m:
            raise SystemExit(f"unparsed Silvet line: {raw!r}")
        start = float(m.group(1)) + offset_s
        dur = float(m.group(2)) if m.group(2) else 0.0
        bins = m.group(3).split()
        out.append({"start_s": start, "end_s": start + dur,
                    "hz": float(bins[0]),
                    "velocity": int(float(bins[1])) if len(bins) > 1 else None,
                    "label": bins[2] if len(bins) > 2 else ""})
    return out


def hz_to_midi(hz, cents=0.0):
    return 69.0 + 12.0 * math.log2(hz / (440.0 * 2.0 ** (cents / 1200.0)))


def clip(est):
    lo, hi = WINDOW
    return [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
             "midi": n["midi"]}
            for n in est if n["end_s"] > lo and n["start_s"] < hi]


def quantiles(values):
    if not values:
        return {}
    arr = np.asarray(values, dtype=float)
    return {
        "n": int(arr.size),
        "min": float(arr.min()),
        "p10": float(np.percentile(arr, 10)),
        "median": float(np.median(arr)),
        "p75": float(np.percentile(arr, 75)),
        "p90": float(np.percentile(arr, 90)),
        "max": float(arr.max()),
    }


def diagnose(ref, est):
    est_c = clip(est)
    tolerance_sweep = {"strict": {}, "octave": {}}
    for tol_ms in (50, 100, 150, 200, 250, 300, 400, 500):
        tol = tol_ms / 1000.0
        for mode, tol_midi in (("strict", 0), ("octave", 12)):
            hits, _ = repo_score.match_notes(ref, est_c, tol, tol_midi=tol_midi)
            tolerance_sweep[mode][str(tol_ms)] = {
                "hits": hits,
                "recall": hits / len(ref) if ref else 0.0,
                "precision": hits / len(est_c) if est_c else 0.0,
            }

    # the signed onset error of the pairs that DO match at the gate tolerance
    matched = []
    by_midi = {}
    for e in est_c:
        by_midi.setdefault(e["midi"], []).append(e)
    used = set()
    for r in sorted(ref, key=lambda r: r["start_s"]):
        best = None
        for index, c in enumerate(sorted(by_midi.get(r["midi"], []),
                                         key=lambda c: c["start_s"])):
            if index in used:
                continue
            delta = c["start_s"] - r["start_s"]
            if abs(delta) <= TOL_S and (best is None or abs(delta) < abs(best[0])):
                best = (delta, index, c)
        if best is None:
            continue
        used.add(best[1])
        delta, _, c = best
        span = max(1e-9, r["end_s"] - r["start_s"])
        matched.append({
            "onset_error_s": delta,
            "duration_ratio": (c["end_s"] - c["start_s"]) / span,
            "overlap_share": max(0.0, min(c["end_s"], r["end_s"])
                                 - max(c["start_s"], r["start_s"])) / span,
        })

    # how far is the NEAREST same-pitch note from each reference note's onset?
    gaps = []
    for r in ref:
        cands = by_midi.get(r["midi"], [])
        if not cands:
            continue
        gaps.append(min(abs(c["start_s"] - r["start_s"]) for c in cands))

    # the ESTIMATE's voiced-time coverage (the R-04 definition)
    lo, hi = WINDOW
    n_frames = int((hi - lo) * FPS)
    voiced = np.zeros(n_frames, dtype=bool)
    for e in est_c:
        i0 = max(0, int((e["start_s"] - lo) * FPS))
        i1 = min(n_frames, int((e["end_s"] - lo) * FPS))
        if i1 > i0:
            voiced[i0:i1] = True

    return {
        "reference_notes": len(ref),
        "estimate_notes": len(est_c),
        "voiced_time_coverage": float(voiced.mean()) if n_frames else 0.0,
        "recall_vs_onset_tolerance": tolerance_sweep,
        "matched_onset_error_s": quantiles([m["onset_error_s"] for m in matched]),
        "nearest_same_pitch_onset_gap_s": {
            **quantiles(gaps),
            "within_100ms": sum(1 for g in gaps if g <= 0.1),
            "within_200ms": sum(1 for g in gaps if g <= 0.2),
            "within_500ms": sum(1 for g in gaps if g <= 0.5),
        },
        "matched_duration_ratio_est_over_ref": quantiles(
            [m["duration_ratio"] for m in matched]),
        "matched_overlap_share_of_reference_span": {
            **quantiles([m["overlap_share"] for m in matched]),
            "at_least_90pct": sum(1 for m in matched if m["overlap_share"] >= 0.9),
            "at_least_50pct": sum(1 for m in matched if m["overlap_share"] >= 0.5),
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--csv", required=True, help="Silvet's output CSV")
    parser.add_argument("--label", default="", help="the name of this run")
    parser.add_argument("--offset-s", type=float, default=90.0)
    parser.add_argument("--out-json", required=True)
    args = parser.parse_args()

    ref = load_proxy()
    sil = parse_silvet(Path(args.csv), args.offset_s)
    plain = [int(round(hz_to_midi(n["hz"]))) for n in sil]
    shifted = [int(round(hz_to_midi(n["hz"], 16.0))) for n in sil]
    same = sum(1 for a, b in zip(plain, shifted) if a == b)
    est = [dict(n, midi=m) for n, m in zip(sil, plain)]

    record = {
        "stage": "r09-silvet-diagnosis",
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "path": "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv",
            "notes": 346,
        },
        "matcher": ("scripts/groundtruth/score.py:match_notes (same MIDI, onset "
                    "within the stated tolerance, greedy one-to-one in onset order)"),
        "tuning_check": {
            "recording_offset_cents": 16.0,
            "identical_integer_mapping_with_and_without_offset": same == len(sil),
            "notes_with_offset": same,
            "notes_total": len(sil),
        },
        "runs": {},
    }
    out = Path(args.out_json)
    if out.exists():
        # Several runs (the default pack and the best pack) go into ONE
        # record, so an existing file is merged, not overwritten.
        try:
            existing = json.loads(out.read_text())
            if existing.get("runs"):
                record["runs"].update(existing["runs"])
        except (ValueError, OSError):
            pass
    label = args.label or Path(args.csv).stem
    record["runs"][label] = {
        "csv": str(args.csv),
        **diagnose(ref, est),
    }
    print(json.dumps(record["runs"][label], indent=1))
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(record, indent=1) + "\n")
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
