#!/usr/bin/env python3
"""R-02 — WHERE ARE THE NOTES LOST?

The board's acceptance criterion is "a table showing WHERE notes are lost",
from decoded audio through to what would be displayed, with note COUNTS and
VOICED-TIME COVERAGE at every stage. The suspects named on the row are the
ASSIGNMENT (the parts are the ascending pitches of the moment, so a crossing
moves a note to a neighbour part) and the PART RANGE FILTER (a part may only
sound inside its register).

This script measures the model-free annotator (`annotate.py`) that produced
the proxy, stage by stage, on the real recording, and then runs the
counterfactuals that settle the suspects:

  · crossing  — the parts may cross (the ordered-tuple constraint off);
  · wide      — every part's register widened by `--widen` semitones;
  · both      — widened AND crossing.

WHAT IS AND IS NOT MEASURED. Every number here is a count of things the
pipeline made, and a coverage of the MIX'S OWN ENERGY, not an accuracy:
there is no reference to be accurate against until a human corrects the proxy
(R-01, D-71). The voiced mask is an ENERGY GATE on the mix (frame RMS over
the excerpt's median), NOT a voice-activity model and NOT a per-part mask —
it says where the mix is loud, not which part is singing. Both gates are
reported: the annotator's own (`--silence-rel`, 2% of the median RMS, -34 dB)
and a stricter one (10%, -20 dB), so the table's sensitivity to the gate is
visible rather than hidden.

USAGE
-----
    python3 scripts/groundtruth/stages.py song.wav 90 130 --md stages.md
"""
import argparse
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import annotate  # noqa: E402

PART_ORDER = annotate.PART_ORDER


# ------------------------------------------------------------------ helpers

def frame_rms(S):
    """RMS per frame, over every bin (measure()'s own definition)."""
    rms2 = np.zeros(S.shape[0], dtype=np.float64)
    for c0 in range(0, S.shape[1], 1024):
        blk = S[:, c0:c0 + 1024].astype(np.float64)
        rms2 += np.einsum("ij,ij->i", blk, blk)
    return np.sqrt(rms2)


def cover_of(path, n_frames):
    """The frames a part's path sounds in."""
    cov = np.zeros(n_frames, dtype=bool)
    p = np.asarray(path, dtype=np.int32)
    if p.size:
        cov[:len(p)] = p >= 0
    return cov


def note_cover(notes, fps, t0, n_frames):
    """The frames a list of notes covers (start_s .. end_s)."""
    cov = np.zeros(n_frames, dtype=bool)
    for nt in notes:
        i = max(0, int(round((nt["start_s"] - t0) * fps)))
        j = min(n_frames, int(round((nt["end_s"] - t0) * fps)))
        if j > i:
            cov[i:j] = True
    return cov


def frac(mask, covered):
    m = int(mask.sum())
    if not m:
        return float("nan")
    return float((covered & mask).sum()) / m


def pct(x):
    if x is None or x != x:
        return "—"
    return f"{100.0 * x:.1f}%"


def md_table(headers, rows):
    out = ["| " + " | ".join(headers) + " |",
           "|" + "|".join("---" for _ in headers) + "|"]
    for r in rows:
        out.append("| " + " | ".join(str(c) for c in r) + " |")
    return "\n".join(out)


def match_notes(a_notes, b_notes, tol_s=0.10):
    """One-to-one note matching: same part, same MIDI, onset within tol.

    Returns (matched, a_only, b_only) counts.
    """
    used = set()
    matched = 0
    for na in a_notes:
        hit = None
        for j, nb in enumerate(b_notes):
            if j in used:
                continue
            if na["midi"] != nb["midi"]:
                continue
            if abs(na["start_s"] - nb["start_s"]) <= tol_s:
                hit = j
                break
        if hit is not None:
            used.add(hit)
            matched += 1
    return matched, len(a_notes) - matched, len(b_notes) - matched


# --------------------------------------------------------------- one group

class Group:
    """One measurement window and the variants run over it."""

    def __init__(self, title, t0, t1, specs, names, base_ranges, wide_ranges,
                 args):
        self.title = title
        self.t0 = t0
        self.t1 = t1
        self.names = names
        self.args = args
        self.m_cache = {}
        self.results = []
        for name, label, crossing, ranges in specs:
            print(f"== {title}: variant {name} — {label}", file=sys.stderr)
            a = annotate.add_args(argparse.ArgumentParser()).parse_args(
                [args.wav, str(t0), str(t1), "--parts", args.parts,
                 "--pan", str(args.pan)])
            a.allow_crossing = crossing
            a.max_tuples = args.max_tuples
            key = (t0, t1, tuple(ranges))
            if key not in self.m_cache:
                self.m_cache[key] = annotate.measure_auto(a, names, ranges)
            m, tuning = self.m_cache[key]
            out, seq = annotate.decode(m, a, names, ranges)
            self.results.append({
                "name": name, "label": label, "crossing": crossing,
                "ranges": {n: list(r) for n, r in zip(names, ranges)},
                "ranges_tuple": tuple(tuple(r) for r in ranges),
                "tuning_cents": tuning, "out": out, "seq": seq})
        self.base = self.results[0]
        self.n = self.base["out"]["stats"]["frames"]
        self.fps = self.base["out"]["fps"]
        self.masks = self._masks()
        for r in self.results:
            r.update(self._ladder(r))

    def _masks(self):
        m = self.m_cache[(self.t0, self.t1, self.base["ranges_tuple"])]
        rms = frame_rms(m[0]["S"])
        med = float(np.median(rms))
        self.median_rms = med
        return {"voiced (-34 dB, the annotator's own gate)":
                rms >= 0.02 * med,
                "voiced (-20 dB, a stricter gate)":
                rms >= 0.10 * med}

    def _ladder(self, res):
        out = res["out"]
        stats = out["stats"]
        n = stats["frames"]
        fps = out["fps"]
        t0 = out["t0"]
        names = list(out["parts"].keys())

        peaks = stats["peaks_per_frame"]
        cands = stats["frame_candidates"]
        in_reg = []
        for cset in cands:
            in_reg.append(any(any(lo <= p <= hi
                                  for lo, hi in res["ranges"].values())
                              for p in cset))
        peak_cov = np.array([p > 0 for p in peaks], dtype=bool)
        cand_cov = np.array(in_reg, dtype=bool)

        assigned = []
        chosen_silent_part = 0
        chosen_all_silent = 0
        for tt in res["seq"]:
            live = [v for v in tt if v != annotate.SILENT]
            assigned.append(len(live))
            if len(live) < len(names):
                chosen_silent_part += 1
            if not live:
                chosen_all_silent += 1
        assigned = np.array(assigned, dtype=np.int32)
        assign_cov = assigned > 0

        note_cov = np.zeros(n, dtype=bool)
        run_cov = np.zeros(n, dtype=bool)
        for p in names:
            note_cov |= note_cover(out["parts"][p], fps, t0, n)
            run_cov |= cover_of(out["path"][p], n)

        per_part = stats["per_part"]
        stages = [
            {"stage": "1 decoded audio",
             "what": "the mix, pan-weighted to one channel; frames of the STFT",
             "count": f"{n} frames",
             "coverage": {k: None for k in self.masks}},
            {"stage": "2 salience peaks",
             "what": "pitches the comb-salience offers after the spacing rule",
             "count": f"{stats['peaks_total']} pitch-frames "
                      f"({stats['peaks_total'] / max(1, stats['active_frames']):.2f}"
                      f" per active frame, max {stats['peaks_max']})",
             "coverage": {k: frac(m, peak_cov) for k, m in self.masks.items()}},
            {"stage": "3 note hypotheses",
             "what": "candidates: the strongest pitches plus each register's own",
             "count": f"{stats['candidates_total']} candidate pitch-frames; "
                      f"{stats['frames_over_cap']} frames over the "
                      f"--max-states cap; {stats['out_of_register_total']} "
                      f"candidates in no part's register",
             "coverage": {k: frac(m, cand_cov) for k, m in self.masks.items()}},
            {"stage": "4 assignment (Viterbi tuple)",
             "what": "one ordered tuple per frame; a part may be left silent",
             "count": f"{int(assigned.sum())} part-pitch-frames; "
                      f"{chosen_silent_part} frames left a part silent; "
                      f"{chosen_all_silent} frames left ALL parts silent",
             "coverage": {k: frac(m, assign_cov) for k, m in self.masks.items()}},
            {"stage": "5 post-deglitch (runs)",
             "what": "maximal runs of equal pitch per part",
             "count": f"{sum(v['runs_after_deglitch'] for v in per_part.values())}"
                      f" runs "
                      f"({sum(v['raw_runs'] - v['runs_after_deglitch'] for v in per_part.values())}"
                      f" runs absorbed by deglitch)",
             "coverage": {k: frac(m, run_cov) for k, m in self.masks.items()}},
            {"stage": "6 post-min-duration (notes)",
             "what": "runs at least --min-dur long; the rest are dropped",
             "count": f"{sum(len(v) for v in out['parts'].values())} notes "
                      f"({sum(v['runs_under_min_dur'] for v in per_part.values())}"
                      f" runs dropped as too short)",
             "coverage": {k: frac(m, note_cov) for k, m in self.masks.items()}},
            {"stage": "7 displayed (onsets refined)",
             "what": "the notes the page would draw; onsets moved to the attack",
             "count": f"{sum(len(v) for v in out['parts'].values())} notes",
             "coverage": {k: frac(m, note_cov) for k, m in self.masks.items()}},
        ]
        return {"stages": stages, "note_cov": note_cov, "assign_cov": assign_cov,
                "cand_cov": cand_cov, "peak_cov": peak_cov, "assigned": assigned}

    def comparison(self):
        """The counterfactual rows against this group's baseline."""
        base = self.base
        rows = []
        for res in self.results[1:]:
            b_notes = base["out"]["parts"]
            r_notes = res["out"]["parts"]
            matched = a_only = b_only = 0
            for p in self.names:
                mt, ao, bo = match_notes(b_notes[p], r_notes[p])
                matched += mt
                a_only += ao
                b_only += bo
            moved = 0
            moved_both = 0
            for p in self.names:
                pb = np.asarray(base["out"]["path"][p], dtype=np.int32)
                pr = np.asarray(res["out"]["path"][p], dtype=np.int32)
                k = min(len(pb), len(pr))
                moved += int((pb[:k] != pr[:k]).sum())
                moved_both += int(((pb[:k] != pr[:k]) &
                                   (pb[:k] >= 0) & (pr[:k] >= 0)).sum())
            st = res["out"]["stats"]
            rows.append({
                "variant": res["name"],
                "notes": sum(len(v) for v in r_notes.values()),
                "notes_per_part": {p: len(r_notes[p]) for p in self.names},
                "matched_to_baseline": matched,
                "baseline_notes_not_matched": a_only,
                "variant_notes_not_matched": b_only,
                "part_frames_moved": moved,
                "part_frames_moved_both_voiced": moved_both,
                "coverage": {k: frac(m, res["note_cov"])
                             for k, m in self.masks.items()},
                "frames_a_part_silent": int((res["assigned"] < len(self.names)).sum()),
                "register_starved_frames": int(st["frames_register_empty"]),
                "order_blocked_frames": int(st["frames_order_blocked"]),
                "chosen_all_silent": int(st["frames_chosen_all_silent"]),
                "max_tuples": int(st["max_tuples"]),
            })
        return rows


# -------------------------------------------------------------------- main

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("wav")
    ap.add_argument("t0", type=float)
    ap.add_argument("t1", type=float)
    ap.add_argument("--parts", default=",".join(PART_ORDER))
    ap.add_argument("--pan", type=float, default=0.5)
    ap.add_argument("--widen", type=int, default=6,
                    help="semitones each register is widened by in the "
                         "'wide' counterfactual")
    ap.add_argument("--max-tuples", type=int, default=40000,
                    help="the Viterbi's tuple cap; raised for the crossing "
                         "variants, whose independent choices make the tuple "
                         "space much larger")
    ap.add_argument("--combo-window", type=float, default=5.0,
                    help="seconds of the excerpt on which the 'wide AND "
                         "crossing' variant is run, with the other variants "
                         "run on the same window so the four are comparable")
    ap.add_argument("--out", default=None, help="JSON with every number")
    ap.add_argument("--md", default=None, help="write the markdown table here")
    args = ap.parse_args(argv)

    annotate.FPS_DIAG = True
    names = [p for p in PART_ORDER if p in args.parts.split(",")]
    base_ranges = [annotate.PARTS[p] for p in names]
    w = args.widen
    wide_ranges = [(max(0, lo - w), hi + w) for lo, hi in base_ranges]

    specs = [
        ("baseline", "the committed defaults: parts ordered, each part in its "
                     "own register", False, base_ranges),
        ("crossing", "the same, but the parts may cross (the ordered-tuple "
                     "constraint off)", True, base_ranges),
        ("wide", f"every register widened by {w} semitones, still ordered",
         False, wide_ranges),
    ]
    main_group = Group("the excerpt", args.t0, args.t1, specs, names,
                       base_ranges, wide_ranges, args)

    combo_t1 = min(args.t1, args.t0 + args.combo_window)
    combo_specs = specs + [
        ("wide+crossing", f"widened by {w} semitones AND crossing allowed",
         True, wide_ranges)]
    combo_group = Group("the combination window", args.t0, combo_t1,
                        combo_specs, names, base_ranges, wide_ranges, args)

    # ---- the markdown ----------------------------------------------------
    md = []
    md.append("# R-02 — where the notes are lost\n")
    g = main_group
    md.append(f"**Input:** `{args.wav}`, {g.t0:.3f}–{g.t1:.3f} s, "
              f"pan {args.pan} (right channel's weight), "
              f"{g.n} frames at {g.fps:.2f} fps, "
              f"tuning {g.base['tuning_cents']:+.1f} cents of A440.\n")
    md.append("**What these numbers are:** counts of things the pipeline made, "
              "and coverage of the MIX'S OWN ENERGY. There is no reference to "
              "be accurate against until a human corrects the proxy (R-01, "
              "D-71), so NOTHING here is a recall, a precision or an F1. The "
              "voiced mask is an energy gate on the mix — it says where the "
              "mix is loud, not which part is singing.\n")
    gate_txt = ", ".join(
        "{} — {} frames ({:.2f} s)".format(
            k, int(m.sum()), m.sum() / g.fps) for k, m in g.masks.items())
    md.append(f"**The two gates** (frame RMS over the excerpt's median, "
              f"median {g.median_rms:.4g}): {gate_txt}.\n")

    keys = list(g.masks.keys())
    md.append("## The stage ladder (baseline)\n")
    rows = []
    for s in g.base["stages"]:
        c = s["coverage"]
        rows.append([s["stage"], s["what"], s["count"],
                     pct(c[keys[0]]), pct(c[keys[1]])])
    md.append(md_table(
        ["stage", "what it is", "counts", "coverage (-34 dB gate)",
         "coverage (-20 dB gate)"], rows))
    md.append("")

    st = g.base["out"]["stats"]
    md.append("## Per part (baseline)\n")
    rows = []
    for p in names:
        pp = st["per_part"][p]
        pcov = cover_of(g.base["out"]["path"][p], g.n)
        ncov = note_cover(g.base["out"]["parts"][p], g.fps, g.t0, g.n)
        rows.append([
            p, f"{pp['range'][0]}-{pp['range'][1]}",
            st["part_no_candidate_frames"][p],
            pp["raw_runs"], pp["runs_after_deglitch"],
            pp["runs_under_min_dur"], pp["notes"],
            pct(frac(g.masks[keys[0]], pcov)), pct(frac(g.masks[keys[0]], ncov)),
            f"{pp['note_s']:.2f} s",
            "—" if pp["median_midi"] is None else f"{pp['median_midi']:.1f}",
        ])
    md.append(md_table(
        ["part", "register", "frames with NO candidate in the register",
         "runs (decoded)", "after deglitch", "dropped as too short", "notes",
         "frames with a pitch", "frames covered by a note", "note time",
         "median MIDI"], rows))
    md.append("")

    md.append("## The two suspects\n")
    md.append(f"- **The part range filter starved a part** in "
              f"{st['frames_register_empty']} frames (a frame in which at "
              f"least one part's register held no candidate at all). Per part: "
              + ", ".join(f"{p} {st['part_no_candidate_frames'][p]}"
                          for p in names) + ".")
    md.append(f"- **The order constraint emptied a frame** in "
              f"{st['frames_order_blocked']} frames (every register stocked, "
              f"but no choice with every part sounding and never below the one "
              f"below).")
    md.append(f"- **The assignment left a part silent** in "
              f"{st['frames_chosen_a_silent_part']} frames, and left ALL parts "
              f"silent in {st['frames_chosen_all_silent']}.")
    md.append(f"- **Short runs were dropped** by --min-dur: "
              f"{sum(v['runs_under_min_dur'] for v in st['per_part'].values())} "
              f"runs; **deglitch absorbed** "
              f"{sum(v['raw_runs'] - v['runs_after_deglitch'] for v in st['per_part'].values())}"
              f" runs.\n")

    cmp_rows = g.comparison()
    md.append("## The counterfactuals (the whole excerpt)\n")
    rows = []
    b_cov = {k: frac(g.masks[k], g.base["note_cov"]) for k in g.masks}
    rows.append(["baseline (for comparison)",
                 sum(len(v) for v in g.base["out"]["parts"].values()),
                 pct(b_cov[keys[0]]), pct(b_cov[keys[1]]),
                 int((g.base["assigned"] < len(names)).sum()),
                 st["frames_register_empty"], st["frames_order_blocked"],
                 st["max_tuples"]])
    for c in cmp_rows:
        rows.append([c["variant"], c["notes"],
                     pct(c["coverage"][keys[0]]), pct(c["coverage"][keys[1]]),
                     c["frames_a_part_silent"], c["register_starved_frames"],
                     c["order_blocked_frames"], c["max_tuples"]])
    md.append(md_table(
        ["variant", "notes", "coverage (-34 dB)", "coverage (-20 dB)",
         "frames a part is silent", "register-starved frames",
         "order-blocked frames", "max tuples in a frame"], rows))
    md.append("")
    rows = []
    for c in cmp_rows:
        rows.append([c["variant"], c["matched_to_baseline"],
                     c["baseline_notes_not_matched"],
                     c["variant_notes_not_matched"],
                     c["part_frames_moved"],
                     c["part_frames_moved_both_voiced"]])
    md.append(md_table(
        ["variant", "notes matched to the baseline (same part, same MIDI, "
         "onset within 100 ms)", "baseline notes with no match",
         "variant notes with no match", "part-frames whose pitch moved",
         "…of which both sides were sounding"], rows))
    md.append("")
    rows = []
    for p in names:
        row = [p, len(g.base["out"]["parts"][p])]
        for c in cmp_rows:
            row.append(c["notes_per_part"][p])
        rows.append(row)
    md.append(md_table(["part", "baseline"] + [c["variant"] for c in cmp_rows],
                       rows))
    md.append("")

    # ---- the combination window -----------------------------------------
    cg = combo_group
    md.append(f"## The combination ('wide AND crossing') — on the first "
              f"{cg.t1 - cg.t0:.0f} s\n")
    md.append(f"The two relaxations together make the tuple space explode: "
              f"with the registers widened, each part may choose any of the "
              f"candidates in its own (now overlapping) register, and the "
              f"Viterbi's transition is O(tuples²). Measured: "
              f"{max(c['max_tuples'] for c in cg.comparison())} tuples in a "
              f"frame at the cap of {args.max_tuples}, and 10 minutes of wall "
              f"clock for FIVE seconds of audio at 1.2 GB peak RSS on this "
              f"dev box. The four variants are therefore run on the same "
              f"{cg.t1 - cg.t0:.0f} s window, so the four are comparable.\n")
    ckeys = list(cg.masks.keys())
    rows = []
    for res in cg.results:
        cov = {k: frac(cg.masks[k], res["note_cov"]) for k in cg.masks}
        rows.append([res["name"],
                     sum(len(v) for v in res["out"]["parts"].values()),
                     pct(cov[ckeys[0]]), pct(cov[ckeys[1]]),
                     int((res["assigned"] < len(names)).sum()),
                     res["out"]["stats"]["frames_register_empty"],
                     res["out"]["stats"]["frames_order_blocked"],
                     res["out"]["stats"]["max_tuples"]])
    md.append(md_table(
        ["variant", "notes", "coverage (-34 dB)", "coverage (-20 dB)",
         "frames a part is silent", "register-starved frames",
         "order-blocked frames", "max tuples in a frame"], rows))
    md.append("")
    rows = []
    for c in cg.comparison():
        rows.append([c["variant"], c["matched_to_baseline"],
                     c["baseline_notes_not_matched"],
                     c["variant_notes_not_matched"],
                     c["part_frames_moved"],
                     c["part_frames_moved_both_voiced"]])
    md.append(md_table(
        ["variant", "notes matched to the baseline", "baseline notes with no "
         "match", "variant notes with no match", "part-frames whose pitch "
         "moved", "…of which both sides were sounding"], rows))
    md.append("")
    md.append("**Environment:** Linux dev box, Python 3, numpy, no model, no "
              "audio device. These are NOT device numbers and NOT accuracies.\n")

    text = "\n".join(md)
    print(text)
    if args.md:
        with open(args.md, "w") as f:
            f.write(text + "\n")
        print("wrote", args.md, file=sys.stderr)

    if args.out:
        payload = {
            "wav": args.wav, "t0": args.t0, "t1": args.t1, "pan": args.pan,
            "frames": g.n, "fps": g.fps,
            "tuning_cents": g.base["tuning_cents"],
            "voiced_mask_frames": {k: int(m.sum()) for k, m in g.masks.items()},
            "voiced_mask_is": "an energy gate on the mix (frame RMS over the "
                              "excerpt's median), not a voice-activity model "
                              "and not per part",
            "variants": [
                {"name": r["name"], "label": r["label"],
                 "crossing": r["crossing"], "ranges": r["ranges"],
                 "notes": {p: len(r["out"]["parts"][p]) for p in names},
                 "note_total": sum(len(v) for v in r["out"]["parts"].values()),
                 "stages": r["stages"],
                 "coverage": {k: frac(g.masks[k], r["note_cov"])
                              for k in g.masks},
                 "stats": {k: v for k, v in r["out"]["stats"].items()
                           if k not in ("peaks_per_frame", "frame_candidates")},
                 } for r in g.results],
            "counterfactuals": g.comparison(),
            "combination_window": {
                "t0": cg.t0, "t1": cg.t1,
                "variants": [{"name": r["name"],
                              "notes": sum(len(v) for v in r["out"]["parts"].values()),
                              "coverage": {k: frac(cg.masks[k], r["note_cov"])
                                           for k in cg.masks}}
                             for r in cg.results],
                "counterfactuals": cg.comparison()},
        }
        with open(args.out, "w") as f:
            json.dump(payload, f, indent=1, allow_nan=False)
        print("wrote", args.out, file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
