#!/usr/bin/env python3
"""R-05 — dettato's OWN threshold sweep.

WHY THIS EXISTS
    R-04 gave Basic Pitch a 2240-point threshold sweep and that is the number
    dettato has to beat.  Measuring dettato at its DEFAULT thresholds only
    would not be a like-for-like comparison: R-04's own lesson is that the
    default thresholds are what cost Basic Pitch two thirds of its recall
    (0.205 -> 0.451 at its best setting).  So dettato gets the same treatment:
    the same decoder, the same thresholds swept, the same matcher, the same
    reference proxy, the same window.

WHAT IT REPORTS, PER SETTING AND PER LEVEL
    strict        — the repo's matcher at tol_midi = 0 (same MIDI)
    octave        — the repo's matcher at tol_midi = 12 (octave equivalence)
    Both are reported because a SPECTRAL diagnostic (see the doc) says the
    reference proxy's upper parts are not supported by the audio, so the
    strict number and the octave number can be read as two bounds.

NOTHING IS INVENTED
    The grouper and the drum model are never downloaded (NC weights, D-45).
    The weights and the audio stay out of git.  Every number is a PROXY
    number: the reference is R-02's annotator proxy, not a hand label (D-71).

USAGE
    python3 Tests/Spikes/dettato_threshold_sweep.py \
        --input <wav> --label bypass-90-130 \
        --window 90 130 --offset-s 90 \
        --out Tests/Spikes/GroundTruth/r05-dettato-sweep.json \
        --csv Tests/Spikes/GroundTruth/r05-dettato-sweep.csv
"""
from __future__ import annotations

import argparse
import csv
import json
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from dettato_accuracy import REPO_ROOT, _load_r04, parse_thresholds, run_arm  # noqa: E402

# The grid.  dettato's defaults are on_th 0.25 / v2_th 0.30 / off_th 0.30 /
# fr_th 0.40 / fr_low_frames 2 / on_nms 3.  The names are the grid points; the
# values are the overrides ("" = keep dettato's default for that key).
DEFAULT_GRID = [
    ("default", ""),
    ("fr30", "fr=0.30"),
    ("fr25_on20_v225", "fr=0.25,on=0.20,v2=0.25"),
    ("fr20_on15_v220", "fr=0.20,on=0.15,v2=0.20"),
    ("fr15_on10_v215_off20", "fr=0.15,on=0.10,v2=0.15,off=0.20"),
    ("fr30_on15_v215_nms1", "fr=0.30,on=0.15,v2=0.15,nms=1"),
    ("fr20_on15_v215_nms1_off20", "fr=0.20,on=0.15,v2=0.15,nms=1,off=0.20"),
    ("floor_fr10_on10_v210_off15_nms1",
     "fr=0.10,on=0.10,v2=0.10,off=0.15,nms=1"),
]


# The app's own cleanup constants (NoteTrackBuilder.applyCleanup, mirrored in
# the R-04 replica).  dettato's notes carry a NOTE SCORE where Basic Pitch
# carries an amplitude posterior, so the amplitude gate has no counterpart in
# them (R-05 measured 0 of 360 notes below 0.30) — the levels below keep the
# gate at 0.0, exactly like the R-05 'repaired_app_cleanup' level.
CLEANUP_MIN_DURATION_S = 0.050
CLEANUP_MERGE_GAP_S = 0.030


def app_cleanup_switchable(notes, min_duration=CLEANUP_MIN_DURATION_S,
                            merge_gap=CLEANUP_MERGE_GAP_S,
                            keep_amplitude=0.0, do_merge=True, do_overlap=True):
    """The app's cleanup with each stage switchable.

    Mirrors `basicpitch_threshold_sweep.py:app_cleanup` (which mirrors
    `NoteTrackBuilder.applyCleanup`) and lets the caller turn the same-pitch
    merge and the overlap repair off.  `as_shipped` is checked against the
    R-04 replica at run time, so this copy cannot silently drift from it.
    """
    working = [n for n in notes
               if (n["end_s"] - n["start_s"]) >= min_duration]
    working = [n for n in working if n["amplitude"] >= keep_amplitude]
    if do_merge:
        ordered = sorted(working, key=lambda n: (n["midi"], n["start_s"]))
        merged = []
        for note in ordered:
            if (merged and merged[-1]["midi"] == note["midi"]
                    and note["start_s"] - merged[-1]["end_s"] <= merge_gap):
                last = merged[-1]
                merged[-1] = {"start_s": last["start_s"],
                              "end_s": max(last["end_s"], note["end_s"]),
                              "midi": last["midi"],
                              "amplitude": (last["amplitude"] + note["amplitude"]) / 2.0}
                continue
            merged.append(dict(note))
        working = merged
    ordered = sorted(working, key=lambda n: (n["start_s"], n["midi"]))
    if not do_overlap:
        return [dict(n) for n in ordered]
    result = []
    for note in ordered:
        if result and note["start_s"] < result[-1]["end_s"]:
            last = result[-1]
            truncated = {"start_s": last["start_s"], "end_s": note["start_s"],
                         "midi": last["midi"], "amplitude": last["amplitude"]}
            if truncated["end_s"] - truncated["start_s"] > 0:
                result[-1] = truncated
            else:
                result.pop()
        result.append(dict(note))
    return result


CLEANUP_VARIANTS = [
    # (name, description, kwargs)
    ("as_shipped", "min duration + same-pitch merge + overlap repair (the app's "
     "cleanup as it ships, amplitude gate at 0.0 because dettato has no "
     "amplitude posterior)", {}),
    ("no_overlap_repair", "as shipped, but the overlap repair is OFF",
     {"do_overlap": False}),
    ("no_same_pitch_merge", "as shipped, but the same-pitch merge is OFF",
     {"do_merge": False}),
    ("no_merge_no_overlap", "as shipped, but both the merge and the overlap "
     "repair are OFF", {"do_merge": False, "do_overlap": False}),
]


def _octave_metrics(r04, ref, notes, window, tol_s):
    """The repo's matcher at tol_midi = 12 (octave equivalence)."""
    score = r04._load_score_module()
    lo, hi = window
    est_in = [n for n in notes if n["end_s"] > lo and n["start_s"] < hi]
    est_clip = [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
                 "midi": n["midi"]} for n in est_in]
    hits, _ = score.match_notes(ref, est_clip, tol_s, 12)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est_clip) if est_clip else 0.0
    f1 = (2 * recall * precision / (recall + precision)) if (recall + precision) else 0.0
    return {"hits": hits, "recall": recall, "precision": precision, "f1": f1,
            "estimate_notes_in_window": len(est_clip)}


def _cleanup_variant_scores(r04, ref, notes_by_level, window):
    """Score the APP's cleanup with each stage switchable.

    The R-06 grid shows the app's cleanup removing notes that dettato found
    (157 -> 85 at the floor point).  This measures WHERE they go: the
    same-pitch merge, the overlap repair, or the amplitude gate.  The
    `as_shipped` variant is checked against the R-04 replica at run time, so
    the switchable copy cannot silently drift from the app's behaviour.
    """
    out = {}
    for level in ("transcriber", "repaired"):
        notes = notes_by_level.get(level) or []
        if not notes:
            continue
        replica = r04.app_cleanup([{"start_s": n["start_s"], "end_s": n["end_s"],
                                    "midi": n["midi"], "amplitude": n["amplitude"]}
                                   for n in notes],
                                  keep_amplitude=0.0,
                                  min_duration=CLEANUP_MIN_DURATION_S)
        mine = app_cleanup_switchable(notes)
        same = (len(replica) == len(mine)
                and all(abs(a["start_s"] - b["start_s"]) < 1e-9
                        and abs(a["end_s"] - b["end_s"]) < 1e-9
                        and a["midi"] == b["midi"]
                        for a, b in zip(replica, mine)))
        block = {"self_check_matches_r04_replica": same, "variants": {}}
        for name, desc, kwargs in CLEANUP_VARIANTS:
            cleaned = app_cleanup_switchable(notes, **kwargs)
            s = r04.score_notes(ref, cleaned, 0.100, window)
            oc = _octave_metrics(r04, ref, cleaned, window, 0.100)
            block["variants"][name] = {
                "description": desc,
                "notes_in_window": len([n for n in cleaned
                                        if n["end_s"] > window[0] and n["start_s"] < window[1]]),
                "notes_total": len(cleaned),
                "strict": {"hits": s["hits"], "recall": s["recall"],
                           "precision": s["precision"], "f1": s["f1"],
                           "voiced_time_coverage": s["voiced_time_coverage"]},
                "octave": oc,
                "per_part_recall": {p: v["recall"] for p, v in s.get("per_part", {}).items()},
            }
        out[level] = block
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--input", required=True)
    ap.add_argument("--label", required=True)
    ap.add_argument("--reference", default=str(REPO_ROOT / "Tests" / "Spikes" / "GroundTruth"
                                                / "spirit_of_god_90-130_proxy.csv"))
    ap.add_argument("--window", nargs=2, type=float, default=(90.0, 130.0))
    ap.add_argument("--offset-s", type=float, default=0.0)
    ap.add_argument("--hop-frac", type=float, default=0.25)
    ap.add_argument("--out", required=True)
    ap.add_argument("--csv", default=None)
    ap.add_argument("--threads", type=int, default=0)
    ap.add_argument("--device", default="cpu")
    ap.add_argument("--grid", nargs="*", default=None,
                    help="the grid points as name:key=val,key=val (default: the built-in grid)")
    ap.add_argument("--arm-reports", nargs="*", default=None,
                    help="already-measured arm reports to fold in (json)")
    ap.add_argument("--resume", action="store_true",
                    help="skip the grid points already present in --out (this box can "
                         "be killed mid-sweep; the record is written after every point)")
    ap.add_argument("--cleanup-variants", action="store_true",
                    help="also score the APP's cleanup with its same-pitch merge and "
                         "its overlap repair switched off (R-06: the app's cleanup is "
                         "where dettato's notes go)")
    args = ap.parse_args(argv)

    r04 = _load_r04()
    ref = r04.load_reference(pathlib.Path(args.reference))
    window = (args.window[0], args.window[1])

    grid = DEFAULT_GRID
    if args.grid:
        grid = []
        for item in args.grid:
            name, _, spec = item.partition(":")
            grid.append((name, spec))

    record = {
        "stage": "r05-dettato-sweep",
        "label": args.label,
        "engine": "dettato (transcriber + evidence repairer; NO grouper, NO drums)",
        "source": {
            "path": str(args.input),
            "sha256": None,
            "offset_s": args.offset_s,
            "hop_frac": args.hop_frac,
        },
        "reference": {
            "path": str(args.reference),
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "notes": len(ref),
        },
        "window_s": list(window),
        "matcher": ("scripts/groundtruth/score.py:match_notes — same MIDI, onset within "
                    "+-100 ms, greedy one-to-one in onset order; the octave rows use the "
                    "SAME matcher with tol_midi = 12"),
        "levels": {
            "transcriber": "dettato's stage-1 notes (the analogue of R-04's bridge level)",
            "repaired": "after dettato's stage-2 evidence repairer",
            "*_app_cleanup": "after the app's own cleanup (min duration 50 ms, same-pitch "
                             "merge 30 ms, overlap repair; NO amplitude gate — dettato has "
                             "no per-frame posterior amplitude)",
        },
        "grid": [],
        "note": ("PROXY numbers, not accuracy (D-71 open). The grouper and the drum model "
                 "were never downloaded (NC weights). The weights and the audio stay out "
                 "of git."),
    }

    rows = []
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)

    if args.resume and out.exists():
        try:
            prev = json.load(open(out))
            prev_grid = prev.get("grid", [])
            if prev_grid:
                record["grid"] = prev_grid
                record["source"].update({k: v for k, v in prev.get("source", {}).items()
                                         if v is not None})
                print(f"resume: {len(prev_grid)} point(s) already measured "
                      f"({', '.join(p['name'] for p in prev_grid)})")
        except (OSError, ValueError, KeyError) as exc:
            print(f"resume: could not read {out} ({exc}); starting fresh")

    done = {p.get("name") for p in record["grid"]}
    for name, spec in grid:
        if name in done:
            print(f"== {name}  (already measured — skipped)")
            continue
        thresholds = parse_thresholds(spec)
        t0 = time.time()
        rep = run_arm(args.input, name, args.reference, window=window,
                      thresholds=thresholds, offset_s=args.offset_s,
                      hop_frac=args.hop_frac, device=args.device, threads=args.threads)
        notes_by_level = rep.pop("_notes")
        record["source"]["sha256"] = rep["source"]["sha256"]
        record["source"]["seconds"] = rep["source"]["seconds"]
        point = {
            "name": name,
            "thresholds": rep["transcriber_thresholds"],
            "overrides": thresholds,
            "transcriber_seconds": rep["transcriber_seconds"],
            "transcriber_rtf": rep["transcriber_rtf"],
            "repair_seconds": rep["repair_seconds"],
            "repair_info": rep.get("repair_info"),
            "peak_rss_mb": rep["peak_rss_mb"],
            "wall_seconds": round(time.time() - t0, 1),
            "levels": {},
        }
        for level, blk in rep["levels"].items():
            s = blk["score"]
            oct_ = _octave_metrics(r04, ref, notes_by_level.get(level, []), window, 0.100)
            point["levels"][level] = {
                "notes_in_window": blk["notes_in_window"],
                "strict": {"hits": s["hits"], "recall": s["recall"],
                           "precision": s["precision"], "f1": s["f1"],
                           "voiced_time_coverage": s["voiced_time_coverage"]},
                "octave": oct_,
                "per_part_recall": {p: v["recall"] for p, v in s.get("per_part", {}).items()},
                "pitch_presence": s.get("pitch_presence", {}),
            }
            rows.append({
                "setting": name,
                "level": level,
                "notes_in_window": blk["notes_in_window"],
            })
        if args.cleanup_variants:
            point["cleanup_variants"] = _cleanup_variant_scores(r04, ref, notes_by_level,
                                                                window)
        record["grid"].append(point)
        # write after EVERY point: this box can be killed mid-sweep (memory
        # pressure from other work), and a lost point is 4 minutes of compute.
        out.write_text(json.dumps(record, indent=1))
        print(f"== {name}  ({point['wall_seconds']} s)")
        for level, blk in point["levels"].items():
            st, oc = blk["strict"], blk["octave"]
            print(f"   {level:34s} n={blk['notes_in_window']:5d} "
                  f"strict R={st['recall']:.4f} P={st['precision']:.4f} F1={st['f1']:.4f} | "
                  f"octave R={oc['recall']:.4f} P={oc['precision']:.4f} F1={oc['f1']:.4f}")

    # the best point, by strict F1 and by octave F1
    def best(kind):
        cands = [(p["name"], lvl, blk) for p in record["grid"]
                 for lvl, blk in p["levels"].items()]
        return max(cands, key=lambda c: c[2][kind]["f1"])

    record["best_strict_f1"] = {"setting": best("strict")[0], "level": best("strict")[1],
                                **{k: v for k, v in best("strict")[2]["strict"].items()}}
    record["best_octave_f1"] = {"setting": best("octave")[0], "level": best("octave")[1],
                                **{k: v for k, v in best("octave")[2]["octave"].items()}}

    if args.arm_reports:
        record["arm_reports"] = []
        for p in args.arm_reports:
            d = json.load(open(p))
            record["arm_reports"].append({
                "label": d.get("label"), "path": p,
                "source": d.get("source"), "tuning": d.get("tuning"),
                "transcriber_seconds": d.get("transcriber_seconds"),
                "transcriber_rtf": d.get("transcriber_rtf"),
                "repair_seconds": d.get("repair_seconds"),
                "repair_info": d.get("repair_info"),
                "peak_rss_mb": d.get("peak_rss_mb"),
                "levels": {k: {"notes_in_window": v["notes_in_window"],
                               "strict": {kk: v["score"][kk] for kk in
                                          ("hits", "recall", "precision", "f1",
                                           "voiced_time_coverage")},
                               "per_part_recall": {p2: v2["recall"] for p2, v2 in
                                                   v["score"].get("per_part", {}).items()}}
                           for k, v in d.get("levels", {}).items()},
            })

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(record, indent=1))
    print(f"wrote {out}")
    print(f"best strict F1: {record['best_strict_f1']}")
    print(f"best octave F1: {record['best_octave_f1']}")

    if args.csv:
        # the CSV is rebuilt from the GRID (not from the in-memory rows), so a
        # resumed sweep still writes every point it has.
        csv_rows = []
        for p in record["grid"]:
            th = p.get("thresholds", {})
            for level, blk in p["levels"].items():
                st, oc = blk["strict"], blk["octave"]
                csv_rows.append({
                    "setting": p["name"],
                    "level": level,
                    "on_th": th.get("on_th"),
                    "v2_th": th.get("v2_th"),
                    "off_th": th.get("off_th"),
                    "fr_th": th.get("fr_th"),
                    "fr_low_frames": th.get("fr_low_frames"),
                    "on_nms": th.get("on_nms"),
                    "notes_in_window": blk["notes_in_window"],
                    "strict_recall": st["recall"], "strict_precision": st["precision"],
                    "strict_f1": st["f1"],
                    "voiced_time_coverage": st["voiced_time_coverage"],
                    "octave_recall": oc["recall"], "octave_precision": oc["precision"],
                    "octave_f1": oc["f1"],
                    "transcriber_rtf": p.get("transcriber_rtf"),
                    "peak_rss_mb": p.get("peak_rss_mb"),
                })
        p = pathlib.Path(args.csv)
        p.parent.mkdir(parents=True, exist_ok=True)
        with p.open("w", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=list(csv_rows[0].keys()))
            w.writeheader()
            w.writerows(csv_rows)
        print(f"wrote {p} ({len(csv_rows)} rows)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
