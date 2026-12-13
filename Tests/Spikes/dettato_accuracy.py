#!/usr/bin/env python3
"""R-05 — dettato on the real excerpt: the accuracy proof for the candidate PRIMARY engine.

WHAT THIS IS
    dettato (github.com/kobimusic/dettato, Apache-2.0 code + weights, TIER B per D-45)
    run on the SAME real audio R-03/R-04 used, scored with the SAME matcher and the
    SAME reference as R-04, so its numbers can be put next to Basic Pitch's in one table.

WHAT IT DOES NOT DO
    * It does NOT load the grouper or the drum model.  Those weights are
      NC-encumbered (D-45 / RESEARCH A.1) and must never be downloaded, let alone
      shipped, so this harness pulls only `kobimusic/dettato` (transcriber) and
      `kobimusic/dettato-evidence` (repairer).
    * It does NOT run on device and it does NOT produce accuracies: the reference
      is R-02's ANNOTATOR PROXY (346 notes, 90-130 s), not a hand label (D-71 is
      open).  Every number it prints is a PROXY number.
    * It does NOT put the weights or the audio in git.  The weights come from the
      Hugging Face Hub into the local HF cache; the audio stays on this box.

THE THREE LEVELS REPORTED (the same definitions R-04 used, so the table compares):
    transcriber  — dettato's stage-1 notes, peak-picked from the probability maps
                   (the analogue of R-04's "bridge" level)
    repaired     — after dettato's stage-2 evidence repairer (drop / move / insert)
    app          — after the app's own cleanup (NoteTrackBuilder.applyCleanup): min
                   duration 50 ms, same-pitch merge 30 ms, overlap repair.  dettato
                   has NO per-frame posterior amplitude, so the app's amplitude gate
                   cannot be applied to it; the "app-gate-on-conf" variant applies the
                   shipped 0.30 gate to dettato's own onset probability instead and is
                   reported as a WARNING, not as the headline (the two quantities are
                   not the same thing).

USAGE
    python3 Tests/Spikes/dettato_accuracy.py \
        --input <wav> --label bypass-22050 \
        --reference Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv \
        --window 90 130 --out report.json
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import pathlib
import resource
import sys
import time

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
R04_HARNESS = REPO_ROOT / "Tests" / "Spikes" / "basicpitch_threshold_sweep.py"

# The R-04 constants, so the cleanup applied here is the same cleanup.
CLEANUP_MIN_DURATION_S = 0.050
CLEANUP_MERGE_GAP_S = 0.030
CLEANUP_KEEP_AMPLITUDE = 0.30          # the app's shipped gate (see the module docstring)


def _load_r04():
    """The R-04 harness: its scorer, its matcher and its cleanup — the same code."""
    spec = importlib.util.spec_from_file_location("pitchnotes_r04", R04_HARNESS)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load the R-04 harness: {R04_HARNESS}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def rss_mb() -> float:
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0


def notes_from_dettato(res: dict, scale: float = 1.0) -> list[dict]:
    """dettato's note dict -> the {start_s, end_s, midi, amplitude} shape R-04 scores.

    The transcriber's notes carry `conf` (the onset probability at the onset frame);
    the repairer's notes carry `score` (the repairer's own confidence).  Both land in
    `amplitude` so the app's cleanup can use them — but they are NOT the per-frame
    posterior amplitude the app's gate was written for (see the module docstring).
    """
    amps = res.get("conf")
    if amps is None:
        amps = res.get("score")
    out = []
    for i in range(len(res["onset"])):
        on = float(res["onset"][i]) * scale
        off = float(res["offset"][i]) * scale
        if off <= on:
            continue
        out.append({"start_s": on, "end_s": off, "midi": int(res["pitch"][i]),
                    "amplitude": float(amps[i]) if amps is not None else 1.0})
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--input", required=True, help="the audio the transcriber receives")
    ap.add_argument("--label", required=True, help="the arm's name (bypass, demucs, ...)")
    ap.add_argument("--reference", default=str(REPO_ROOT / "Tests" / "Spikes" / "GroundTruth"
                                                / "spirit_of_god_90-130_proxy.csv"))
    ap.add_argument("--window", nargs=2, type=float, default=(90.0, 130.0),
                    metavar=("START", "END"), help="the scored window (seconds)")
    ap.add_argument("--out", required=True, help="the JSON report")
    ap.add_argument("--notes-out", default=None, help="optional TSV of the notes")
    ap.add_argument("--device", default="cpu")
    ap.add_argument("--threads", type=int, default=0, help="torch threads (0 = leave it)")
    ap.add_argument("--skip-repair", action="store_true",
                    help="stage 1 only (no evidence repairer)")
    args = ap.parse_args(argv)

    import numpy as np
    import torch

    if args.threads:
        torch.set_num_threads(args.threads)

    r04 = _load_r04()

    # ---- dettato's own stages (transcriber + evidence repairer only; the grouper
    # ---- and the drum model are NC-encumbered and are never downloaded)
    from dettato import audio as A
    from dettato.evidence import EvidenceRepairer
    from dettato.transcriber import Transcriber
    from dettato.grouper import retune

    src = pathlib.Path(args.input)
    report = {
        "stage": "r05-dettato",
        "label": args.label,
        "engine": "dettato (transcriber + evidence repairer; NO grouper, NO drums)",
        "source": {
            "path": str(src),
            "sha256": sha256(src),
            "bytes": src.stat().st_size,
        },
        "reference": {
            "path": str(args.reference),
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
        },
        "window_s": list(args.window),
        "device": args.device,
        "torch": torch.__version__,
        "numpy": np.__version__,
    }

    t0 = time.time()
    a = A.load(str(src))
    report["source"]["sample_rate"] = a.rate
    report["source"]["seconds"] = round(a.seconds, 3)
    x = a.at(16000)                       # dettato's front end runs at 16 kHz mono
    report["source"]["samples_16k"] = int(len(x))
    report["load_seconds"] = round(time.time() - t0, 3)

    # ---- tuning: dettato estimates the tuning and retunes when it is clearly off A440
    delta, strength, shift, r = retune.ratio(x)
    y = retune.resample(x, r) if shift else x
    report["tuning"] = {"delta_cents": delta, "strength": strength,
                        "shift_cents": shift, "ratio": r,
                        "retuned": bool(shift)}

    # ---- stage 1: the transcriber
    t1 = time.time()
    T = Transcriber.from_pretrained(args.device)
    report["transcriber_thresholds"] = dict(T.th)
    maps, bufs = T.run(y, hop_frac=0.25, batch=2, taps=("hidden",))
    res = T.notes(maps)
    trans_seconds = time.time() - t1
    report["transcriber_seconds"] = round(trans_seconds, 3)
    report["transcriber_rtf"] = round(trans_seconds / a.seconds, 4)
    report["transcriber_notes"] = int(len(res["onset"]))

    # ---- stage 2: the evidence repairer
    rep = None
    rinfo = None
    if not args.skip_repair:
        t2 = time.time()
        R = EvidenceRepairer.from_pretrained(args.device)
        rep, res2, rinfo = R.from_run(T, maps, bufs.pop("hidden"))
        report["repair_seconds"] = round(time.time() - t2, 3)
        report["repair_info"] = {k: (int(v) if not isinstance(v, float) else v)
                                 for k, v in rinfo.items()}
        report["repair_thresholds"] = {"keep_th": R.keep_th, "insert_th": R.insert_th}
    else:
        bufs.pop("hidden", None)
    del maps, bufs

    # ---- back to the source time axis
    scale = r if r != 1.0 else 1.0
    trans_notes = notes_from_dettato(res, scale)
    rep_notes = notes_from_dettato(rep, scale) if rep is not None else []

    # ---- the app's own cleanup (the amplitude gate has no counterpart in dettato)
    def cleanup(notes, keep_amplitude):
        out = []
        for n in notes:
            out.append({"start_s": n["start_s"], "end_s": n["end_s"], "midi": n["midi"],
                        "amplitude": n["amplitude"]})
        return r04.app_cleanup(out, keep_amplitude=keep_amplitude,
                               min_duration=CLEANUP_MIN_DURATION_S)

    trans_app = cleanup(trans_notes, 0.0)
    rep_app = cleanup(rep_notes, 0.0)
    rep_app_gate = cleanup(rep_notes, CLEANUP_KEEP_AMPLITUDE)

    # ---- the score: R-04's scorer, the repo's matcher, the same window
    ref = r04.load_reference(pathlib.Path(args.reference))
    tol_s = 0.100
    levels = {
        "transcriber": trans_notes,
        "transcriber_app_cleanup": trans_app,
    }
    if rep_notes:
        levels["repaired"] = rep_notes
        levels["repaired_app_cleanup"] = rep_app
        levels["repaired_app_cleanup_gate_on_conf"] = rep_app_gate

    report["levels"] = {}
    for name, notes in levels.items():
        s = r04.score_notes(ref, notes, tol_s, (args.window[0], args.window[1]))
        report["levels"][name] = {
            "notes_in_window": len([n for n in notes
                                    if n["end_s"] > args.window[0] and n["start_s"] < args.window[1]]),
            "notes_total": len(notes),
            "score": s,
        }

    report["peak_rss_mb"] = round(rss_mb(), 1)
    report["total_seconds"] = round(time.time() - t0, 3)
    report["note"] = ("PROXY numbers, not accuracy (D-71 open). The grouper and the drum "
                      "model were never downloaded (NC-encumbered weights). The weights and "
                      "the audio stay out of git.")

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=1))
    print(f"wrote {out}")
    for name, blk in report["levels"].items():
        s = blk["score"]
        print(f"  {name:36s} notes={blk['notes_in_window']:5d} "
              f"R={s['recall']:.4f} P={s['precision']:.4f} F1={s['f1']:.4f} "
              f"C={s['voiced_time_coverage']:.4f}")

    if args.notes_out:
        p = pathlib.Path(args.notes_out)
        p.parent.mkdir(parents=True, exist_ok=True)
        with p.open("w") as fh:
            fh.write("onset_s\tend_s\tmidi\tconf\n")
            for n in rep_notes if rep_notes else trans_notes:
                fh.write(f"{n['start_s']:.4f}\t{n['end_s']:.4f}\t{n['midi']}\t{n['amplitude']:.4f}\n")
        print(f"wrote {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
