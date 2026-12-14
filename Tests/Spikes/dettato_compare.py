#!/usr/bin/env python3
"""R-05 — put dettato's numbers next to Basic Pitch's, in one record.

The comparison is only meaningful because both sides were measured the SAME way:
the same real excerpt, the same matcher (`scripts/groundtruth/score.py:match_notes`,
+-100 ms), the same reference (R-02's annotator proxy, 346 notes, 90-130 s; D-71
open) and the same metric definitions (R-04's `score_notes`).  This script does
not measure anything — it only reads the records and writes the table.

TWO MATCHING MODES ARE REPORTED, on purpose
    strict — the repo's matcher at tol_midi = 0 (the same MIDI)
    octave — the repo's matcher at tol_midi = 12 (octave equivalence)
The spectral check (`reference_support_check.py`) says the reference proxy's
upper parts are NOT supported by the audio, so the strict number and the octave
number are two bounds on the truth, not one number.  Neither is an accuracy
number: there is still no hand label (D-71).

USAGE
    python3 Tests/Spikes/dettato_compare.py \
        --basicpitch Tests/Spikes/GroundTruth/r04-threshold-sweep.json \
        --basicpitch-tensors /local/path/python_bypass_tensors.npz \
        --dettato r05-bypass-22050.json r05-demucs-22050.json \
        --dettato-notes r05-bypass-22050.tsv r05-demucs-22050.tsv \
        --sweep r05-sweep-bypass.json \
        --support r05-reference-support.json \
        --out Tests/Spikes/GroundTruth/r05-dettato-accuracy.json
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import pathlib

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
R04_HARNESS = REPO_ROOT / "Tests" / "Spikes" / "basicpitch_threshold_sweep.py"

GATE_RECALL = 0.80
GATE_COVERAGE = 0.90


def _load_r04():
    spec = importlib.util.spec_from_file_location("pitchnotes_r04", R04_HARNESS)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load the R-04 harness: {R04_HARNESS}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _row(label: str, blk: dict, level_name: str, octave: dict | None = None) -> dict:
    s = blk["score"]
    row = {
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
    if octave is not None:
        row["octave"] = octave
    return row


def _octave(r04, ref, notes, window, tol_s=0.100) -> dict:
    """The repo's matcher at tol_midi = 12 (octave equivalence).

    The aggregate numbers come from the repo's own matcher (score.match_notes);
    the per-part breakdown comes from _match_pairs, which is the SAME greedy
    one-to-one algorithm, so the two agree note for note.
    """
    score = r04._load_score_module()
    lo, hi = window
    est_in = [n for n in notes if n["end_s"] > lo and n["start_s"] < hi]
    est_clip = [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
                 "midi": n["midi"]} for n in est_in]
    hits, _ = score.match_notes(ref, est_clip, tol_s, 12)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est_clip) if est_clip else 0.0
    f1 = (2 * recall * precision / (recall + precision)) if (recall + precision) else 0.0
    hit_ref = {ri for ri, _ in _match_pairs(ref, est_clip, tol_s, 12)}
    per_part = {}
    for part in sorted({n.get("part", "?") for n in ref}):
        idx = [i for i, n in enumerate(ref) if n.get("part", "?") == part]
        hit = len([i for i in idx if i in hit_ref])
        per_part[part] = {"notes": len(idx), "hits": hit,
                          "recall": (hit / len(idx)) if idx else 0.0}
    return {"hits": hits, "recall": recall, "precision": precision, "f1": f1,
            "estimate_notes_in_window": len(est_clip), "per_part": per_part}


def _score_distribution(notes) -> dict:
    """The distribution of dettato's own note scores.

    The app's release trim gates notes on a per-frame posterior amplitude
    (0.30).  dettato's note scores are a DIFFERENT quantity (the repairer's
    own note-level confidence), so the gate is not directly applicable — this
    block is the measurement that says so instead of an assertion.
    """
    vals = sorted(float(n.get("amplitude", 0.0)) for n in notes)
    if not vals:
        return {"n": 0}
    mid = len(vals) // 2
    median = vals[mid] if len(vals) % 2 else (vals[mid - 1] + vals[mid]) / 2.0
    return {
        "n": len(vals),
        "min": vals[0],
        "max": vals[-1],
        "median": median,
        "below_0.30": len([v for v in vals if v < 0.30]),
        "below_0.40": len([v for v in vals if v < 0.40]),
        "note": ("dettato's note score is NOT a per-frame posterior amplitude; the "
                 "app's 0.30 amplitude gate has no counterpart in it"),
    }


def _read_tsv(path: str) -> list[dict]:
    out = []
    with open(path) as fh:
        next(fh)
        for line in fh:
            parts = line.split()
            if len(parts) < 4:
                continue
            on, off, midi, conf = parts[:4]
            out.append({"start_s": float(on), "end_s": float(off), "midi": int(midi),
                        "amplitude": float(conf)})
    return out


def _diagnostics(r04, ref, notes, window) -> dict:
    """Is dettato's miss a TIMING artefact, a PITCH artefact, or a tolerance effect?

    Three sweeps over the SAME note list (the BYPASS arm's repaired notes):
      * a constant onset offset (ms)
      * a constant pitch offset (semitones)
      * the matcher's onset tolerance (ms)
    If the best offset is 0 and the best pitch offset is 0, dettato's low recall
    is NOT a systematic shift — it is missing notes.
    """
    def sc(shift_s=0.0, pitch=0, tol_s=0.100):
        est = [{"start_s": n["start_s"] + shift_s, "end_s": n["end_s"] + shift_s,
                "midi": n["midi"] + pitch, "amplitude": n.get("amplitude", 0.0)}
               for n in notes]
        s = r04.score_notes(ref, est, tol_s, window)
        return {"recall": s["recall"], "precision": s["precision"], "f1": s["f1"],
                "hits": s["hits"]}

    onset = []
    for ms in (-300, -200, -150, -100, -80, -60, -40, -20, 0, 20, 40, 60, 80, 100,
               150, 200, 300):
        onset.append({"offset_ms": ms, **sc(ms / 1000.0)})
    pitch = []
    for semi in (-24, -12, -5, -2, -1, 0, 1, 2, 5, 12, 24):
        pitch.append({"offset_semitones": semi, **sc(0.0, semi)})
    tolerance = []
    for tol_ms in (50, 100, 150, 200, 300, 500, 1000):
        tolerance.append({"tolerance_ms": tol_ms, **sc(0.0, 0, tol_ms / 1000.0)})
    best_onset = max(onset, key=lambda r: r["f1"])
    best_pitch = max(pitch, key=lambda r: r["f1"])
    best_tol = max(tolerance, key=lambda r: r["f1"])
    return {
        "baseline": sc(),
        "onset_offset_sweep": onset,
        "pitch_offset_sweep": pitch,
        "tolerance_sweep": tolerance,
        "best_onset_offset_ms": best_onset["offset_ms"],
        "best_pitch_offset_semitones": best_pitch["offset_semitones"],
        "note": ("the gate's tolerance is 100 ms; the sweeps above are DIAGNOSTICS, "
                 "not legal settings (R-04's gate is +-100 ms)"),
    }


def _match_pairs(ref, est, tol_s, tol_midi):
    """The SAME greedy one-to-one algorithm as scripts/groundtruth/score.py:match_notes,
    but it also returns WHICH reference notes were hit (that is what the overlap
    analysis needs)."""
    order = sorted(range(len(est)), key=lambda i: est[i]["start_s"])
    used = [False] * len(est)
    out = []
    for ri in sorted(range(len(ref)), key=lambda j: ref[j]["start_s"]):
        r = ref[ri]
        for i in order:
            if used[i]:
                continue
            if abs(est[i]["midi"] - r["midi"]) > tol_midi:
                continue
            if abs(est[i]["start_s"] - r["start_s"]) <= tol_s:
                used[i] = True
                out.append((ri, i))
                break
    return out


def overlap_analysis(ref, bp_notes, dt_notes, window, tol_s=0.100) -> dict:
    """Do the two engines find the SAME notes?

    If dettato's hits were a subset of Basic Pitch's, dettato would add nothing
    and the bake-off (R-22) would have no union to try.  If they are partly
    DISJOINT, a union chain is worth a row.  This is the measurement that says
    which — on the same notes, the same matcher and the same reference.
    """
    lo, hi = window

    def clip(notes):
        return [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
                 "midi": n["midi"]} for n in notes
                if n["end_s"] > lo and n["start_s"] < hi]

    bp_c, dt_c = clip(bp_notes), clip(dt_notes)
    out = {"window_s": list(window), "modes": {}}
    for tol_midi, label in ((0, "strict"), (12, "octave")):
        bp_pairs = _match_pairs(ref, bp_c, tol_s, tol_midi)
        dt_pairs = _match_pairs(ref, dt_c, tol_s, tol_midi)
        bp_hits = {p[0] for p in bp_pairs}
        dt_hits = {p[0] for p in dt_pairs}
        union = bp_c + dt_c
        u_pairs = _match_pairs(ref, union, tol_s, tol_midi)
        u_hits = len(u_pairs)
        r, p = (u_hits / len(ref) if ref else 0.0), (u_hits / len(union) if union else 0.0)
        f1 = (2 * r * p / (r + p)) if (r + p) else 0.0
        missed = [i for i in range(len(ref)) if i not in bp_hits and i not in dt_hits]
        per_part = {}
        for part in sorted({n.get("part", "?") for n in ref}):
            idx = [i for i, n in enumerate(ref) if n.get("part", "?") == part]
            per_part[part] = {
                "notes": len(idx),
                "missed_by_both": len([i for i in idx if i in set(missed)]),
            }
        out["modes"][label] = {
            "basic_pitch_hits": len(bp_hits),
            "dettato_hits": len(dt_hits),
            "both": len(bp_hits & dt_hits),
            "dettato_only": len(dt_hits - bp_hits),
            "basic_pitch_only": len(bp_hits - dt_hits),
            "neither": len(missed),
            "reference_notes": len(ref),
            "union_chain": {"notes": len(union), "hits": u_hits, "recall": r,
                            "precision": p, "f1": f1},
            "per_part_missed_by_both": per_part,
        }
    out["note"] = ("the union chain is a DIAGNOSTIC (both note lists concatenated, "
                   "no de-duplication, no part assignment) — a real union chain is R-22's row")
    return out


def basic_pitch_rows(bp: dict, r04=None, tensors: str | None = None,
                      ref=None, window=(90.0, 130.0)) -> list[dict]:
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
                "hits": row.get("hits"),
                "reference_notes": row.get("reference_notes", 346),
                "recall": row["recall"], "precision": row["precision"], "f1": row["f1"],
                "voiced_time_coverage": row["voiced_time_coverage"],
                "meets_recall_gate": row["recall"] >= GATE_RECALL,
                "meets_coverage_gate": row["voiced_time_coverage"] >= GATE_COVERAGE,
                "per_part_recall": {},
                "pitch_presence": {},
            })

    # the octave-equivalence rows for the two bridge levels (the tensors are a
    # LOCAL artifact: the same reference tensors R-04's sweep used)
    if r04 is not None and tensors and ref:
        notes_t, onsets_t = r04.read_tensors(pathlib.Path(tensors))
        for label, (onset, frame, length, melodia, band) in {
            "basic-pitch shipped setting (onset 0.50 / frame 0.30 / min 127.7 ms)": (
                0.50, 0.30, 127.70, 1, None),
            "basic-pitch BEST setting (onset 0.50 / frame 0.15 / min 60 ms / melodia on / band 65-1100 Hz)": (
                0.50, 0.15, 60.0, 1, (65.0, 1100.0)),
        }.items():
            est = r04.decode(notes_t, onsets_t, onset, frame, length, melodia, band)
            oc = _octave(r04, ref, est, window)
            for row in rows:
                if row["row"] == label:
                    row["octave"] = oc
    return rows


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--basicpitch", required=True)
    ap.add_argument("--basicpitch-tensors", default=None)
    ap.add_argument("--dettato", nargs="+", required=True)
    ap.add_argument("--dettato-notes", nargs="*", default=None,
                    help="the arms' note TSVs, in the same order as --dettato")
    ap.add_argument("--sweep", default=None)
    ap.add_argument("--support", default=None)
    ap.add_argument("--out", required=True)
    args = ap.parse_args(argv)

    r04 = _load_r04()
    bp = json.load(open(args.basicpitch))
    ref_path = pathlib.Path(bp["reference"]["path"])
    if not ref_path.is_absolute() and not ref_path.exists():
        ref_path = REPO_ROOT / ref_path          # the record stores a repo-relative path
    ref = r04.load_reference(ref_path)
    window = tuple(bp["window_s"])

    record = {
        "stage": "r05-dettato",
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "path": bp["reference"]["path"],
            "notes": bp["reference"]["notes"],
        },
        "matcher": bp["matcher"],
        "window_s": list(window),
        "gate_targets": {"note_recall": GATE_RECALL, "voiced_time_coverage": GATE_COVERAGE},
        "metric_definitions": bp["levels"],
        "matching_modes": {
            "strict": "the repo's matcher at tol_midi = 0 (the same MIDI)",
            "octave": "the repo's matcher at tol_midi = 12 (octave equivalence)",
            "why_both": ("the spectral reference-support check says the proxy's upper "
                         "parts are NOT supported by the audio, so the two modes bracket "
                         "the truth; neither is an accuracy number (D-71 is open)"),
        },
        "basic_pitch": basic_pitch_rows(bp, r04, args.basicpitch_tensors, ref, window),
        "dettato": [],
        "arms": [],
        "sweep": None,
        "reference_support": None,
        "note": ("PROXY numbers, not accuracy (D-71 open). Both engines measured on the "
                 "same excerpt with the same matcher and the same reference; the "
                 "voiced-time-coverage metric is the R-04 one (the estimate's voiced "
                 "share of the window), NOT score.py's frame-level coverage, which "
                 "needs a per-part frame track that a part-agnostic engine has not got."),
    }

    notes_paths = args.dettato_notes or []
    for i, path in enumerate(args.dettato):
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
        arm_notes = _read_tsv(notes_paths[i]) if i < len(notes_paths) else None
        if arm_notes is not None:
            arm["score_distribution"] = _score_distribution(arm_notes)
            if i == 0:
                # the diagnostics run on the FIRST arm only (the BYPASS arm —
                # the one the doc's §5.4 quotes)
                arm["diagnostics"] = _diagnostics(r04, ref, arm_notes, window)
        for level_name, blk in d["levels"].items():
            row = _row(f"dettato {d['label']} — {level_name}", blk, level_name)
            if arm_notes is not None and level_name.startswith("repaired"):
                row["octave"] = _octave(r04, ref, arm_notes, window)
            arm["rows"].append(row)
            record["dettato"].append(row)
        record["arms"].append(arm)

    if args.sweep:
        sw = json.load(open(args.sweep))
        record["sweep"] = {
            "label": sw["label"],
            "source": sw["source"],
            "grid": sw["grid"],
            "best_strict_f1": sw.get("best_strict_f1"),
            "best_octave_f1": sw.get("best_octave_f1"),
        }
        for p in sw["grid"]:
            for lvl, blk in p["levels"].items():
                row = {
                    "row": f"dettato sweep {p['name']} — {lvl}",
                    "level": lvl,
                    "setting": p["name"],
                    "thresholds": p["thresholds"],
                    "notes_in_window": blk["notes_in_window"],
                    "recall": blk["strict"]["recall"],
                    "precision": blk["strict"]["precision"],
                    "f1": blk["strict"]["f1"],
                    "voiced_time_coverage": blk["strict"]["voiced_time_coverage"],
                    "octave": blk["octave"],
                    "meets_recall_gate": blk["strict"]["recall"] >= GATE_RECALL,
                    "meets_coverage_gate": blk["strict"]["voiced_time_coverage"] >= GATE_COVERAGE,
                    "per_part_recall": blk.get("per_part_recall", {}),
                }
                record["dettato"].append(row)

    if args.support:
        sup = json.load(open(args.support))
        record["reference_support"] = {
            "definition": sup["definition"],
            "per_part": sup["per_part"],
            "per_band": sup["per_band"],
            "unsupported_notes": len(sup.get("unsupported_notes", [])),
            "note": sup["note"],
        }

    # the overlap analysis: are the two engines' hits the SAME notes?  (R-22's
    # union chain needs this, and the record should carry it, not a scratch file)
    if args.basicpitch_tensors and notes_paths:
        notes_t, onsets_t = r04.read_tensors(pathlib.Path(args.basicpitch_tensors))
        bp_best = r04.decode(notes_t, onsets_t, 0.50, 0.15, 60.0, 1, (65.0, 1100.0))
        bp_ship = r04.decode(notes_t, onsets_t, 0.50, 0.30, 127.70, 1, None)
        dt_notes = _read_tsv(notes_paths[0])
        record["overlap"] = {
            "dettato_arm": json.load(open(args.dettato[0]))["label"],
            "basic_pitch_best": overlap_analysis(ref, bp_best, dt_notes, window),
            "basic_pitch_shipped": overlap_analysis(ref, bp_ship, dt_notes, window),
        }

    # the verdict: the best row of each engine, in each matching mode
    def best_of(rows, key, mode=None):
        cands = []
        for r in rows:
            if mode is None:
                cands.append((r.get("f1", 0.0), r))
            else:
                oc = r.get("octave")
                if oc:
                    cands.append((oc["f1"], r))
        return max(cands, key=lambda c: c[0])[1] if cands else None

    bp_rows = record["basic_pitch"]
    dt_rows = record["dettato"]
    best_bp = best_of(bp_rows, "f1")
    best_dt = best_of(dt_rows, "f1")
    best_bp_oct = best_of(bp_rows, "f1", "octave")
    best_dt_oct = best_of(dt_rows, "f1", "octave")
    record["best"] = {
        "basic_pitch": {k: best_bp.get(k) for k in
                        ("row", "level", "recall", "precision", "f1", "voiced_time_coverage")},
        "dettato": ({k: best_dt.get(k) for k in
                     ("row", "level", "recall", "precision", "f1", "voiced_time_coverage")}
                    if best_dt else None),
        "basic_pitch_octave": ({k: best_bp_oct.get(k) for k in
                                ("row", "level", "recall", "precision", "f1")}
                               | {"octave": best_bp_oct.get("octave")} if best_bp_oct else None),
        "dettato_octave": ({k: best_dt_oct.get(k) for k in
                            ("row", "level", "recall", "precision", "f1")}
                           | {"octave": best_dt_oct.get("octave")} if best_dt_oct else None),
    }
    if best_dt and best_bp:
        record["best"]["dettato_beats_basic_pitch"] = {
            "strict": {"recall": best_dt["recall"] > best_bp["recall"],
                       "f1": best_dt["f1"] > best_bp["f1"],
                       "precision": best_dt["precision"] > best_bp["precision"]},
        }
    if best_dt_oct and best_bp_oct:
        record["best"]["dettato_beats_basic_pitch"]["octave"] = {
            "recall": best_dt_oct["octave"]["recall"] > best_bp_oct["octave"]["recall"],
            "f1": best_dt_oct["octave"]["f1"] > best_bp_oct["octave"]["f1"],
            "precision": best_dt_oct["octave"]["precision"] > best_bp_oct["octave"]["precision"],
        }

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(record, indent=1))
    print(f"wrote {out}")
    print(f"{'row':66s} {'notes':>6s} {'recall':>7s} {'prec':>7s} {'F1':>7s} {'cover':>7s}")
    for r in bp_rows + dt_rows:
        print(f"{r['row'][:66]:66s} {r['notes_in_window']:6d} {r['recall']:7.3f} "
              f"{r['precision']:7.3f} {r['f1']:7.3f} {r['voiced_time_coverage']:7.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
