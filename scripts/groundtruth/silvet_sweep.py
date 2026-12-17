#!/usr/bin/env python3
"""R-09 — the Silvet PARAMETER SWEEP on the real excerpt.

WHAT THIS IS: the measurement driver for R-09 ("SILVET PLUGIN — integrate +
tune templates for voices/choir").  Silvet's own README says it contains NO
vocal template, so the "voice/choir-ish template" the task asks for has to be
searched for among the instrument packs Silvet DOES ship — and this script
measures every pack, in both processing modes, against the repo's own
reference and the repo's own matcher, so the choice is made by numbers
instead of by taste.

NO SILVET CODE IS IN HERE, AND NONE IS IN THE REPOSITORY.  Silvet is GPL-2.0
(D-73), so it is **study-only**: it is built OUT OF TREE (a scratch
checkout), run by an out-of-tree Vamp host (the SDK's BSD reference host,
patched out of tree to accept `-P name=value`), and only its NUMBERS come
back into the repository.  This script contains no Silvet code, no Silvet
weights and no Silvet data — it names the plugin's identifier and its
parameter identifiers, and measures what comes out.

THE CONVENTIONS ARE THE REPO'S OWN, so Silvet's row is comparable with the
basic-pitch and dettato rows in
`Tests/Spikes/GroundTruth/r05-dettato-accuracy.json`:

  · reference: `Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv`
    (the R-02 ANNOTATOR PROXY — **NOT a hand label**; D-71 is open),
    flattened to a part-agnostic union (346 notes);
  · matcher:  `scripts/groundtruth/score.py:match_notes` — same MIDI, onset
    within ±100 ms, greedy one-to-one in onset order;
  · modes:    strict (tol_midi = 0) and octave (tol_midi = 12);
  · voiced-time coverage: the R-04 one — the ESTIMATE's voiced share of the
    40 s window.  (A part-agnostic engine has no per-part frame track, so
    `score.py`'s per-part frame coverage is not available for it.)

THE TUNING: the recording sings +16 cents sharp of A440 and the proxy's MIDI
is reported RELATIVE to that ("as sung").  Silvet reports the frequency of
the equal-tempered A440 semitone it detected, so the semitone index is read
off Silvet's Hz at A440; the +16 cents is checked both ways (applied / not
applied) and the integer mapping is the same either way, which the script
records.

USAGE:

    python3 scripts/groundtruth/silvet_sweep.py \
        --host <out-of-tree host binary> \
        --plugin-dir <scratch checkout of silvet> \
        --wav <the 90-130 s window> \
        --out-json Tests/Spikes/GroundTruth/r09-silvet-accuracy.json \
        --out-csv  Tests/Spikes/GroundTruth/r09-silvet-sweep.csv

`--host` must accept `-P name=value` before the input file, which is the
SDK's reference host plus the scratch patch the parity test applies
(`Engine/VampHost/tests/reference-host/parameter-support.patch`).
"""
import argparse
import csv
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import time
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

# Silvet's OWN pack names, in the order its descriptor declares them.
PACKS = ["Multiple or unknown instruments", "Piano", "Guitar", "Violin", "Viola",
         "Cello", "Horn", "Flute", "Oboe", "Clarinet", "Tenor Sax", "Bassoon",
         "String quartet", "Wind ensemble"]

# The parameter IDENTIFIERS Silvet declares (its descriptor, not ours).
P_MODE = "mode"        # 0 = live, 1 = intensive
P_INSTRUMENT = "instrument"
P_FINETUNE = "finetune"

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
    """`<start>, <duration>: <hz> <velocity> <label>` → notes."""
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
        hz = float(bins[0])
        vel = int(float(bins[1])) if len(bins) > 1 else None
        label = bins[2] if len(bins) > 2 else ""
        out.append({"start_s": start, "end_s": start + dur, "hz": hz,
                    "velocity": vel, "label": label})
    return out


def hz_to_midi(hz, cents=0.0):
    """Equal-tempered MIDI at A440, optionally shifted by `cents`."""
    return 69.0 + 12.0 * math.log2(hz / (440.0 * 2.0 ** (cents / 1200.0)))


def clip(est):
    lo, hi = WINDOW
    return [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
             "midi": n["midi"]}
            for n in est if n["end_s"] > lo and n["start_s"] < hi]


def score_notes(ref, est, tol_midi):
    est_c = clip(est)
    if tol_midi == 0:
        hits, _ = repo_score.match_notes(ref, est_c, TOL_S)
    else:
        hits, _ = repo_score.match_notes(ref, est_c, TOL_S, tol_midi=tol_midi)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est_c) if est_c else 0.0
    f1 = 2 * recall * precision / (recall + precision) if (recall + precision) else 0.0

    # the R-04 voiced-time coverage: the ESTIMATE's voiced share of the window
    lo, hi = WINDOW
    n_frames = int((hi - lo) * FPS)
    voiced = np.zeros(n_frames, dtype=bool)
    for e in est_c:
        i0 = max(0, int((e["start_s"] - lo) * FPS))
        i1 = min(n_frames, int((e["end_s"] - lo) * FPS))
        if i1 > i0:
            voiced[i0:i1] = True
    coverage = float(voiced.mean()) if n_frames else 0.0

    per_part = {}
    for p in sorted({r["part"] for r in ref}):
        sub = [r for r in ref if r["part"] == p]
        h, _ = repo_score.match_notes(sub, est_c, TOL_S, tol_midi=tol_midi)
        per_part[p] = {"reference_notes": len(sub), "hits": h,
                       "recall": h / len(sub) if sub else 0.0}

    by_midi = {}
    for e in est_c:
        by_midi.setdefault(e["midi"], []).append(e)
    overlapping = no_overlap = never = 0
    sustain_full = sustain_partial = 0
    for r in ref:
        cand = by_midi.get(r["midi"], [])
        if not cand:
            never += 1
            continue
        span = max(1e-9, r["end_s"] - r["start_s"])
        best = 0.0
        for c in cand:
            lo_o = max(r["start_s"], c["start_s"])
            hi_o = min(r["end_s"], c["end_s"])
            best = max(best, (hi_o - lo_o) / span)
        if best >= 0.9:
            sustain_full += 1
        else:
            sustain_partial += 1
        if any(c["start_s"] < r["end_s"] and c["end_s"] > r["start_s"] for c in cand):
            overlapping += 1
        else:
            no_overlap += 1

    return {
        "reference_notes": len(ref),
        "estimate_notes_in_window": len(est_c),
        "hits": hits,
        "recall": recall,
        "precision": precision,
        "f1": f1,
        "voiced_time_coverage": coverage,
        "per_part": per_part,
        "pitch_presence": {
            "same_pitch_and_overlapping": overlapping,
            "same_pitch_no_overlap": no_overlap,
            "pitch_never_emitted": never,
        },
        "reference_note_sustain": {
            "covered_90pct_of_span": sustain_full,
            "covered_but_short": sustain_partial,
            "never_covered": never,
        },
    }


def run_host(host, plugin_dir, wav, params, csv_path, timeout):
    """One parameterised run of the out-of-tree host; returns the wall time."""
    env = dict(os.environ)
    env["VAMP_PATH"] = str(plugin_dir)
    cmd = [str(host), "silvet:silvet", str(wav), "-o", str(csv_path)]
    for p in params:
        cmd += ["-P", p]
    started = time.time()
    proc = subprocess.run(cmd, env=env, stdout=subprocess.DEVNULL,
                          stderr=subprocess.PIPE, timeout=timeout)
    wall = time.time() - started
    if proc.returncode != 0:
        raise SystemExit(f"the host failed for {params}: "
                         f"{proc.stderr.decode('utf-8', 'replace')[-400:]}")
    return wall


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--host", required=True,
                        help="the out-of-tree Vamp host (accepts -P name=value)")
    parser.add_argument("--plugin-dir", required=True,
                        help="the scratch checkout of silvet (VAMP_PATH)")
    parser.add_argument("--wav", required=True, help="the 90-130 s window")
    parser.add_argument("--work", default="/tmp/r09-silvet-sweep",
                        help="where the per-run CSVs are written")
    parser.add_argument("--out-json", required=True)
    parser.add_argument("--out-csv", required=True)
    parser.add_argument("--timeout", type=float, default=3600.0)
    parser.add_argument("--offset-s", type=float, default=90.0)
    parser.add_argument("--only", default="",
                        help="a comma-separated list of labels to run (default: all)")
    args = parser.parse_args()

    work = Path(args.work)
    work.mkdir(parents=True, exist_ok=True)
    proxy = load_proxy()
    wav = Path(args.wav)

    # The grid: both processing modes × every pack, plus the two finetune
    # arms (finetune=1 is Silvet's "fine-tune the template" mode).
    grid = []
    for mode, mode_name in ((1, "intensive"), (0, "live")):
        for pack in range(len(PACKS)):
            grid.append((f"{mode_name}-pack{pack}", [f"{P_MODE}={mode}",
                                                     f"{P_INSTRUMENT}={pack}"]))
    grid.append(("intensive-finetune-pack0", [f"{P_MODE}=1", f"{P_INSTRUMENT}=0",
                                               f"{P_FINETUNE}=1"]))
    grid.append(("intensive-finetune-pack13", [f"{P_MODE}=1", f"{P_INSTRUMENT}=13",
                                                f"{P_FINETUNE}=1"]))

    only = {s for s in args.only.split(",") if s}
    rows = []
    for label, params in grid:
        if only and label not in only:
            continue
        csv_path = work / f"{label}.csv"
        wall = run_host(args.host, args.plugin_dir, wav, params, csv_path,
                        args.timeout)
        sil = parse_silvet(csv_path, args.offset_s)
        plain = [int(round(hz_to_midi(n["hz"]))) for n in sil]
        shifted = [int(round(hz_to_midi(n["hz"], 16.0))) for n in sil]
        same = sum(1 for a, b in zip(plain, shifted) if a == b)
        quantised = 0
        for n in sil:
            m = hz_to_midi(n["hz"])
            ideal = 440.0 * 2.0 ** ((int(round(m)) - 69) / 12.0)
            if abs(n["hz"] - ideal) < 0.02:
                quantised += 1
        est = [dict(n, midi=m) for n, m in zip(sil, plain)]
        strict = score_notes(proxy, est, 0)
        octave = score_notes(proxy, est, 12)
        rows.append({
            "label": label,
            "params": params,
            "wall_seconds": round(wall, 3),
            "rtf": round(wall / (WINDOW[1] - WINDOW[0]), 4),
            "notes": len(sil),
            "strict": strict,
            "octave": octave,
            "tuning_check": {
                "identical_integer_mapping_with_and_without_offset": same == len(sil),
                "notes_with_offset": same,
                "notes_total": len(sil),
                "silvet_hz_are_equal_tempered_a440_grid_points": quantised,
            },
        })
        print(f"{label:32} notes={len(sil):4d} "
              f"R={strict['recall']:.3f} P={strict['precision']:.3f} "
              f"F1={strict['f1']:.3f} cov={strict['voiced_time_coverage']:.3f} "
              f"| octR={octave['recall']:.3f} octF1={octave['f1']:.3f} "
              f"| {wall:.1f}s", flush=True)

    best_strict = max(rows, key=lambda r: r["strict"]["f1"])
    best_recall = max(rows, key=lambda r: r["strict"]["recall"])
    best_octave = max(rows, key=lambda r: r["octave"]["f1"])
    best_coverage = max(rows, key=lambda r: r["strict"]["voiced_time_coverage"])

    record = {
        "stage": "r09-silvet",
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "path": "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv",
            "notes": 346,
        },
        "matcher": ("scripts/groundtruth/score.py:match_notes (same MIDI, onset "
                    "within +-100 ms, greedy one-to-one in onset order)"),
        "window_s": list(WINDOW),
        "gate_targets": {"note_recall": 0.8, "voiced_time_coverage": 0.9},
        "metric_definitions": {
            "voiced_time_coverage": ("the R-04 one - the ESTIMATE's voiced share "
                                     "of the 40 s window (a part-agnostic engine "
                                     "has no per-part frame track, so score.py's "
                                     "per-part frame coverage is not available)"),
            "strict": "the repo's matcher at tol_midi = 0 (the same MIDI)",
            "octave": "the repo's matcher at tol_midi = 12 (octave equivalence)",
            "rtf": "wall seconds / 40 s of audio, on the Linux dev box",
        },
        "input": {
            "path": str(wav),
            "sha256": sha256(wav),
            "sample_rate": MODEL_SAMPLE_RATE,
            "seconds": WINDOW[1] - WINDOW[0],
            "offset_s": args.offset_s,
            "why": ("the same 90-130 s window of the same mix that the "
                    "basic-pitch and dettato rows were measured on, so the "
                    "numbers are comparable"),
        },
        "plugin": {
            "name": "Silvet",
            "upstream": "https://github.com/cannam/silvet",
            "licence": "GNU GPL v2",
            "verdict": ("study-only (D-73) - built OUT OF TREE, measured out of "
                        "tree, never vendored, never committed, never linked"),
            "vocal_template": ("NONE - the upstream README says so; the upstream "
                                "template trainer is MATLAB-only, so a vocal "
                                "template would have to be trained by us, on our "
                                "own data, in our own code (D-73)"),
            "packs": PACKS,
        },
        "environment": {
            "where": "Linux dev box",
            "not_a_device_number": True,
            "host": ("the SDK's BSD reference host, patched OUT OF TREE with "
                     "Engine/VampHost/tests/reference-host/parameter-support.patch "
                     "so it can set parameters"),
        },
        "sweep": rows,
        "best": {
            "strict_f1": best_strict["label"],
            "strict_recall": best_recall["label"],
            "octave_f1": best_octave["label"],
            "voiced_time_coverage": best_coverage["label"],
        },
        "note": ("PROXY numbers, not accuracy (D-71 open). The recording is a "
                 "five-part a cappella MIX: a polyphonic note estimator has no "
                 "per-part answer to give, so these rows say how much of the "
                 "MIX's note structure was recovered, not how many notes of each "
                 "PART were found."),
    }

    out_json = Path(args.out_json)
    out_json.parent.mkdir(parents=True, exist_ok=True)
    out_json.write_text(json.dumps(record, indent=1) + "\n")

    out_csv = Path(args.out_csv)
    out_csv.parent.mkdir(parents=True, exist_ok=True)
    with out_csv.open("w", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(["label", "params", "notes", "strict_hits", "strict_recall",
                         "strict_precision", "strict_f1", "voiced_time_coverage",
                         "octave_hits", "octave_recall", "octave_precision",
                         "octave_f1", "wall_seconds", "rtf"])
        for r in rows:
            writer.writerow([
                r["label"], " ".join(r["params"]), r["notes"],
                r["strict"]["hits"], f"{r['strict']['recall']:.6f}",
                f"{r['strict']['precision']:.6f}", f"{r['strict']['f1']:.6f}",
                f"{r['strict']['voiced_time_coverage']:.6f}",
                r["octave"]["hits"], f"{r['octave']['recall']:.6f}",
                f"{r['octave']['precision']:.6f}", f"{r['octave']['f1']:.6f}",
                f"{r['wall_seconds']:.3f}", f"{r['rtf']:.4f}"])
    print(f"wrote {out_json} and {out_csv}")


if __name__ == "__main__":
    main()
