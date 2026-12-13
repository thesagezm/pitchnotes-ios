#!/usr/bin/env python3
"""R-05 — put dettato's numbers next to Basic Pitch's, in one record.

The comparison is only meaningful because both sides were measured the SAME way:
the same real excerpt, the same matcher (`scripts/groundtruth/score.py:match_notes`,
+-100 ms), the same reference (R-02's annotator proxy, 346 notes, 90-130 s; D-71
open) and the same metric definitions (R-04's `score_notes`).  This script does
not measure anything — it only reads the two records and writes the table.

USAGE
    python3 Tests/Spikes/dettato_compare.py \
        --basicpitch Tests/Spikes/GroundTruth/r04-threshold-sweep.json \
        --dettato r05-bypass-22050.json [r05-demucs-22050.json ...] \
        --out Tests/Spikes/GroundTruth/r05-dettato-accuracy.json
"""
from __future__ import annotations

import argparse
import json
import pathlib

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]

GATE_RECALL = 0.80
GATE_COVERAGE = 0.90


def _row(label: str, blk: dict, level_name: str) -> dict:
    s = blk["score"]
    return {
        "row": label,
        "level": level_name,
        "notes_in_window": blk["notes_in_window"],
        "hits": s["hits"],
        "reference_notes": s["reference_notes"],
        "recall": s["recall"],
        "precision": s["precision"],
        "f1": s["f1"],
        "voiced_time_coverage": s["voiced_time_coverage"],
        "meets_recall_gate": s["recall"] >= GATE_RECALL,
        "meets_coverage_gate": s["voiced_time_coverage"] >= GATE_COVERAGE,
        "per_part_recall": {p: v["recall"] for p, v in s.get("per_part", {}).items()},
        "pitch_presence": s.get("pitch_presence", {}),
    }


def basic_pitch_rows(bp: dict) -> list[dict]:
    """Basic Pitch: the shipped setting, its best setting (bridge) and its best
    setting after the app's cleanup with the amplitude gate repaired to 0.15."""
    rows = []
    ship = bp["shipped_row"]["bypass"]["bridge"]
    rows.append({
        "row": "basic-pitch shipped setting (onset 0.50 / frame 0.30 / min 127.7 ms)",
        "level": "bridge",
        "notes_in_window": ship["estimate_notes_in_window"],
        "hits": ship["hits"],
        "reference_notes": ship["reference_notes"],
        "recall": ship["recall"], "precision": ship["precision"], "f1": ship["f1"],
        "voiced_time_coverage": ship["voiced_time_coverage"],
        "meets_recall_gate": ship["recall"] >= GATE_RECALL,
        "meets_coverage_gate": ship["voiced_time_coverage"] >= GATE_COVERAGE,
        "per_part_recall": {p: v["recall"] for p, v in ship.get("per_part", {}).items()},
        "pitch_presence": ship.get("pitch_presence", {}),
    })
    best = bp["arms"]["bypass"]["melodia_on"]["best_by_f1"]
    rows.append({
        "row": "basic-pitch BEST setting (onset 0.50 / frame 0.15 / min 60 ms / melodia on / band 65-1100 Hz)",
        "level": "bridge",
        "notes_in_window": best["bridge"]["estimate_notes_in_window"],
        "hits": best["bridge"]["hits"],
        "reference_notes": best["bridge"]["reference_notes"],
        "recall": best["bridge"]["recall"], "precision": best["bridge"]["precision"],
        "f1": best["bridge"]["f1"],
        "voiced_time_coverage": best["bridge"]["voiced_time_coverage"],
        "meets_recall_gate": best["bridge"]["recall"] >= GATE_RECALL,
        "meets_coverage_gate": best["bridge"]["voiced_time_coverage"] >= GATE_COVERAGE,
        "per_part_recall": {p: v["recall"] for p, v in best["bridge"].get("per_part", {}).items()},
        "pitch_presence": best["bridge"].get("pitch_presence", {}),
    })
    # the app level with the amplitude gate repaired to 0.15 (R-04 §6's gate sweep)
    gate = bp.get("app_cleanup_gate_sweep", {})
    for name, rep in gate.items():
        if "best-on" not in name:
            continue
        for row in rep.get("rows", []):
            if abs(float(row["keep_amplitude"]) - 0.15) > 1e-9:
                continue
            rows.append({
                "row": "basic-pitch BEST setting, app cleanup, amplitude gate 0.15 (repaired)",
                "level": "app",
                "notes_in_window": row["notes"],
                "hits": row["hits"],
                "reference_notes": row.get("reference_notes", 346),
                "recall": row["recall"], "precision": row["precision"], "f1": row["f1"],
                "voiced_time_coverage": row["voiced_time_coverage"],
                "meets_recall_gate": row["recall"] >= GATE_RECALL,
                "meets_coverage_gate": row["voiced_time_coverage"] >= GATE_COVERAGE,
                "per_part_recall": {},
                "pitch_presence": {},
            })
    return rows


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--basicpitch", required=True)
    ap.add_argument("--dettato", nargs="+", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args(argv)

    bp = json.load(open(args.basicpitch))
    record = {
        "stage": "r05-dettato",
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "path": bp["reference"]["path"],
            "notes": bp["reference"]["notes"],
        },
        "matcher": bp["matcher"],
        "window_s": bp["window_s"],
        "gate_targets": {"note_recall": GATE_RECALL, "voiced_time_coverage": GATE_COVERAGE},
        "metric_definitions": bp["levels"],
        "basic_pitch": basic_pitch_rows(bp),
        "dettato": [],
        "arms": [],
        "note": ("PROXY numbers, not accuracy (D-71 open). Both engines measured on the "
                 "same excerpt with the same matcher and the same reference; the "
                 "voiced-time-coverage metric is the R-04 one (the estimate's voiced "
                 "share of the window), NOT score.py's frame-level coverage, which "
                 "needs a per-part frame track that a part-agnostic engine has not got."),
    }

    for path in args.dettato:
        d = json.load(open(path))
        arm = {
            "label": d["label"],
            "source": d["source"],
            "tuning": d.get("tuning"),
            "transcriber_seconds": d.get("transcriber_seconds"),
            "transcriber_rtf": d.get("transcriber_rtf"),
            "repair_seconds": d.get("repair_seconds"),
            "repair_info": d.get("repair_info"),
            "peak_rss_mb": d.get("peak_rss_mb"),
            "rows": [],
        }
        for level_name, blk in d["levels"].items():
            arm["rows"].append(_row(f"dettato {d['label']} — {level_name}", blk, level_name))
        record["dettato"].extend(arm["rows"])
        record["arms"].append(arm)

    # the verdict: the best dettato row, and whether it beats Basic Pitch's best
    best_dettato = max(record["dettato"], key=lambda r: r["f1"]) if record["dettato"] else None
    best_bp = max(record["basic_pitch"], key=lambda r: r["f1"])
    record["best"] = {
        "basic_pitch": {"row": best_bp["row"], "level": best_bp["level"],
                        "recall": best_bp["recall"], "precision": best_bp["precision"],
                        "f1": best_bp["f1"], "voiced_time_coverage": best_bp["voiced_time_coverage"]},
        "dettato": ({"row": best_dettato["row"], "level": best_dettato["level"],
                     "recall": best_dettato["recall"], "precision": best_dettato["precision"],
                     "f1": best_dettato["f1"], "voiced_time_coverage": best_dettato["voiced_time_coverage"]}
                    if best_dettato else None),
    }
    if best_dettato:
        record["best"]["dettato_beats_basic_pitch"] = {
            "recall": best_dettato["recall"] > best_bp["recall"],
            "f1": best_dettato["f1"] > best_bp["f1"],
            "precision": best_dettato["precision"] > best_bp["precision"],
        }

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(record, indent=1))
    print(f"wrote {out}")
    print(f"{'row':64s} {'notes':>6s} {'recall':>7s} {'prec':>7s} {'F1':>7s} {'cover':>7s}")
    for r in record["basic_pitch"] + record["dettato"]:
        print(f"{r['row'][:64]:64s} {r['notes_in_window']:6d} {r['recall']:7.3f} "
              f"{r['precision']:7.3f} {r['f1']:7.3f} {r['voiced_time_coverage']:7.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
