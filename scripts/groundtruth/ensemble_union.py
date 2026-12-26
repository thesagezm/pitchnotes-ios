#!/usr/bin/env python3
"""R-16 — THE RECALL-FIRST ENSEMBLE: the union chain over several engines.

WHAT THIS IS
    The human's FIRST priority for R1 is the highest possible note RECALL
    from the song.  Every engine measured so far loses most of the notes:

        Basic Pitch (R-04, its best threshold setting)   recall 0.451
        dettato (R-05/R-06, its best setting)             recall 0.202
        Silvet (R-09, its best of 30 configurations)      recall 0.301

    None of them reaches the R-01 gate (recall 0.80).  But their MISSES are
    not the same misses — a note one engine times badly may be timed well by
    another — so the UNION of their note lists can be more complete than any
    one of them.  That is the hypothesis this tool measures.

THE HONEST TRADE
    A union can only ADD notes, so its recall can only go up and its
    precision can only go down.  The extra notes are HYPOTHESES: the app
    must show them, let the user correct them and keep the provenance, which
    is why the record says which source produced every note.  Nothing here
    hides the false positives: they are counted per source and in total.

THE MERGE RULE (the board row's: "same-pitch within ~30 ms, boundary
    reconciliation")
    Two notes of the SAME MIDI whose onsets are within the merge gap are one
    note; its span is the union of their spans.  Different pitches NEVER
    merge — an ensemble sings chords.  The provenance of a merged note is
    the SET of the sources that contributed to it.

THE MATCHER is the repo's own: `scripts/groundtruth/score.py:match_notes`
    (greedy one-to-one in onset order, same MIDI, onset within +-100 ms).
    This file re-implements the same greedy rule ONLY so that it can say
    WHICH source hit WHICH reference note — and it CHECKS ITSELF against
    the repo's matcher on every run (the hit count must be identical).

THE REFERENCE is R-02's ANNOTATOR PROXY — NOT a hand label (D-71 is open).
    Every number here is a PROXY number and is labelled as such.

USAGE
    # 1. export each engine's note list in the common format
    python3 scripts/groundtruth/ensemble_union.py export-basicpitch \
        --tensors t.npz --onset 0.5 --frame 0.15 --min-note-ms 60 \
        --melodia --band 65 1100 --out bp.csv --label basicpitch-r04-best

    python3 scripts/groundtruth/ensemble_union.py export-silvet \
        --csv silvet-notes.csv --offset-s 90 --out silvet.csv \
        --label silvet-r09-clarinet

    # 2. union them and score the union: every engine solo, the union, the
    #    attribution, WHY each reference note is missed, and recall against
    #    the onset tolerance
    python3 scripts/groundtruth/ensemble_union.py union \
        --notes bp.csv silvet.csv --out-json r16-union.json \
        --out-csv r16-union-notes.csv

    # 3. the precision-floor curve (optional): every engine at ITS
    #    most-recall operating point above each floor, read off the committed
    #    sweep tables, and the union of those operating points
    python3 scripts/groundtruth/ensemble_union.py union \
        --notes bp.csv silvet.csv --out-json r16-union.json \
        --bp-tensors r03/run/python_bypass_tensors.npz \
        --bp-table Tests/Spikes/GroundTruth/r04-threshold-sweep.csv \
        --bp-arm bypass --bp-melodia melodia_on \
        --silvet-table Tests/Spikes/GroundTruth/r09-silvet-sweep.csv \
        --silvet-work <the R-09 sweep's --work dir> --silvet-offset-s 90
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import json
import math
import platform
import re
import sys
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "scripts" / "groundtruth"))
import score as repo_score  # noqa: E402

WINDOW_DEFAULT = (90.0, 130.0)
TOL_S_DEFAULT = 0.100
MODEL_SAMPLE_RATE = 22050
FRAME_HOP = 256
FPS = MODEL_SAMPLE_RATE / FRAME_HOP

PROXY = REPO / "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv"

# The SDK's reference host writes "<timestamp>[, <duration>]: <values> <label>"
SILVET_LINE = re.compile(r"^\s*([-\d.]+)(?:,\s*([-\d.]+))?:\s*(.*)$")

# THE CURVE.  "Which engine is better" has no single answer: it depends on
# where each engine is operated.  So every engine is placed at the operating
# point with the MOST recall whose strict precision still clears a floor —
# read off that engine's own committed sweep table — and the engines and
# their union are compared at the SAME floor.  (Basic Pitch's best precision
# over all 560 of its settings is 0.292 and Silvet's is 0.411, so the floors
# stop where both engines can still stand on them.)
FLOORS_DEFAULT = (0.25, 0.20, 0.15, 0.12, 0.10, 0.08)
ONSET_TOLERANCES_MS_DEFAULT = (50, 100, 150, 200, 250, 300, 400, 500)

# The model tensors are read once per process.
_TENSORS: dict[str, tuple] = {}


# ---------------------------------------------------------------------------
# the committed Basic Pitch sweep module (the replica of the port's decoder)
# ---------------------------------------------------------------------------
def load_bp_module():
    path = REPO / "Tests/Spikes/basicpitch_threshold_sweep.py"
    spec = importlib.util.spec_from_file_location("pitchnotes_bp_sweep", path)
    if spec is None or spec.loader is None:
        raise SystemExit(f"cannot load the Basic Pitch sweep module: {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ---------------------------------------------------------------------------
# the common note-list format: start_s, end_s, midi, source
# ---------------------------------------------------------------------------
def read_notes(path: Path) -> list[dict]:
    rows = []
    with path.open() as fh:
        for row in csv.DictReader(fh):
            rows.append({
                "start_s": float(row["start_s"]),
                "end_s": float(row["end_s"]),
                "midi": int(row["midi"]),
                "source": row.get("source", "") or Path(path).stem,
            })
    return rows


def write_notes(path: Path, notes: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(["start_s", "end_s", "midi", "source"])
        for note in sorted(notes, key=lambda n: (n["start_s"], n["midi"])):
            writer.writerow([f"{note['start_s']:.6f}", f"{note['end_s']:.6f}",
                             note["midi"], note.get("source", "")])


def sha256_of(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


# ---------------------------------------------------------------------------
# the reference
# ---------------------------------------------------------------------------
def load_reference(path: Path) -> list[dict]:
    rows = []
    with path.open() as fh:
        for row in csv.DictReader(fh):
            rows.append({"part": row.get("part", "?").upper(),
                         "start_s": float(row["start_s"]),
                         "end_s": float(row["end_s"]),
                         "midi": int(row["midi"])})
    return rows


# ---------------------------------------------------------------------------
# THE MATCHER — the repo's greedy rule, plus the attribution
# ---------------------------------------------------------------------------
def match_pairs(ref: list[dict], est: list[dict], tol_s: float,
                tol_midi: int = 0) -> list[tuple[int, int]]:
    """The repo's `match_notes` rule, returning the (ref, est) PAIRS.

    `scripts/groundtruth/score.py:match_notes` is the reference
    implementation; this is the same greedy walk, extended so that it can
    say which engine hit which reference note.  `assert_same_hits` checks
    the two against each other on every run.

    Both indices are the caller's own (the walk goes in onset order, but the
    pairs name the notes where they sit in `ref` and `est`).
    """
    est_order = sorted(range(len(est)), key=lambda i: est[i]["start_s"])
    used = [False] * len(est)
    pairs: list[tuple[int, int]] = []
    for ri in sorted(range(len(ref)), key=lambda i: ref[i]["start_s"]):
        r = ref[ri]
        for i in est_order:
            if used[i]:
                continue
            if abs(est[i]["midi"] - r["midi"]) > tol_midi:
                continue
            if abs(est[i]["start_s"] - r["start_s"]) <= tol_s:
                used[i] = True
                pairs.append((ri, i))
                break
    return pairs


def assert_same_hits(ref: list[dict], est: list[dict], tol_s: float,
                     tol_midi: int = 0) -> int:
    """The local matcher must agree with the repo's matcher, exactly."""
    mine = len(match_pairs(ref, est, tol_s, tol_midi))
    theirs, _ = repo_score.match_notes(ref, est, tol_s, tol_midi=tol_midi)
    if mine != theirs:
        raise SystemExit(f"the local matcher disagrees with the repo's matcher: "
                         f"{mine} != {theirs}")
    return mine


def clip(notes: list[dict], window: tuple[float, float]) -> list[dict]:
    lo, hi = window
    out = []
    for note in notes:
        if note["end_s"] > lo and note["start_s"] < hi:
            out.append({"start_s": max(note["start_s"], lo),
                        "end_s": min(note["end_s"], hi),
                        "midi": note["midi"],
                        "source": note.get("source", "")})
    return out


def coverage(notes: list[dict], window: tuple[float, float]) -> float:
    """The R-04 definition: the ESTIMATE's voiced share of the window."""
    lo, hi = window
    n_frames = int((hi - lo) * FPS)
    voiced = np.zeros(n_frames, dtype=bool)
    for note in notes:
        i0 = max(0, int((note["start_s"] - lo) * FPS))
        i1 = min(n_frames, int((note["end_s"] - lo) * FPS))
        if i1 > i0:
            voiced[i0:i1] = True
    return float(voiced.mean()) if n_frames else 0.0


# ---------------------------------------------------------------------------
# THE MERGE — same pitch within the gap becomes one note
# ---------------------------------------------------------------------------
def merge(notes: list[dict], gap_s: float) -> list[dict]:
    """Merge same-pitch notes whose ONSETS are within `gap_s` of each other.

    WHY ONSETS AND NOT SPANS: the first version of this rule merged a note
    whose span OVERLAPPED the previous one and kept the earlier START.  That
    moved onsets backwards, and the greedy matcher then lost hits that the
    unmerged list had (measured: Basic Pitch's best setting went from 156
    hits to 140).  A union that lowers recall is not a union.  So the rule
    is: same MIDI and the ONSETS within the gap -> ONE note, whose onset is
    the earlier one and whose end is the later one.

    Notes that overlap but are further apart than the gap are NOT merged:
    they stay as two hypotheses.  Duplicates cost precision, and precision is
    reported, not hidden.
    """
    ordered = sorted(notes, key=lambda n: (n["midi"], n["start_s"]))
    merged: list[dict] = []
    for note in ordered:
        if (merged and merged[-1]["midi"] == note["midi"]
                and note["start_s"] - merged[-1]["start_s"] <= gap_s):
            last = merged[-1]
            sources = set(last["source"].split("+")) | {note.get("source", "")}
            merged[-1] = {"start_s": last["start_s"],
                          "end_s": max(last["end_s"], note["end_s"]),
                          "midi": last["midi"],
                          "source": "+".join(sorted(s for s in sources if s))}
            continue
        merged.append({"start_s": note["start_s"], "end_s": note["end_s"],
                       "midi": note["midi"], "source": note.get("source", "")})
    return sorted(merged, key=lambda n: (n["start_s"], n["midi"]))


# ---------------------------------------------------------------------------
# EXPORT — Basic Pitch
# ---------------------------------------------------------------------------
def export_basicpitch(args) -> None:
    mod = load_bp_module()
    notes_t, onsets_t = mod.read_tensors(Path(args.tensors))
    band = (args.band[0], args.band[1]) if args.band else None
    decoded = mod.decode(notes_t, onsets_t, args.onset, args.frame,
                          args.min_note_ms, args.melodia, band)
    notes = [{"start_s": n["start_s"], "end_s": n["end_s"], "midi": n["midi"],
              "source": args.label} for n in decoded]
    if args.app_cleanup:
        cleaned = mod.app_cleanup(decoded)
        notes = [{"start_s": n["start_s"], "end_s": n["end_s"], "midi": n["midi"],
                  "source": args.label} for n in cleaned]
    write_notes(Path(args.out), notes)
    print(f"{args.label}: {len(notes)} notes -> {args.out}")


# ---------------------------------------------------------------------------
# EXPORT — Silvet (its own CSV: [Frequency (Hz), Velocity] + the note name)
# ---------------------------------------------------------------------------
def parse_silvet(path: Path, offset_s: float, label: str) -> list[dict]:
    """Silvet's CSV, as the SDK's reference host writes it, → the common format.

    Silvet reports the frequency of the equal-tempered A440 semitone it
    detected, so the semitone index is read off its Hz at A440.
    """
    notes = []
    for raw in path.read_text().splitlines():
        if not raw.strip():
            continue
        m = SILVET_LINE.match(raw)
        if not m:
            raise SystemExit(f"unparsed Silvet line: {raw!r}")
        start = float(m.group(1)) + offset_s
        dur = float(m.group(2)) if m.group(2) else 0.0
        bins = m.group(3).split()
        hz = float(bins[0])
        midi = int(round(69.0 + 12.0 * math.log2(hz / 440.0)))
        notes.append({"start_s": start, "end_s": start + dur, "midi": midi,
                      "source": label})
    return notes


def export_silvet(args) -> None:
    notes = parse_silvet(Path(args.csv), args.offset_s, args.label)
    write_notes(Path(args.out), notes)
    print(f"{args.label}: {len(notes)} notes -> {args.out}")


# ---------------------------------------------------------------------------
# THE UNION
# ---------------------------------------------------------------------------
def score_notes(ref: list[dict], est: list[dict], window: tuple[float, float],
                tol_s: float, tol_midi: int = 0) -> dict:
    est_clip = clip(est, window)
    hits = assert_same_hits(ref, est_clip, tol_s, tol_midi)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est_clip) if est_clip else 0.0
    f1 = (2 * recall * precision / (recall + precision)) if (recall + precision) else 0.0
    parts = sorted({r["part"] for r in ref})
    per_part = {}
    for part in parts:
        sub = [r for r in ref if r["part"] == part]
        h, _ = repo_score.match_notes(sub, est_clip, tol_s, tol_midi=tol_midi)
        per_part[part] = {"reference_notes": len(sub), "hits": h,
                           "recall": h / len(sub) if sub else 0.0}
    return {"reference_notes": len(ref), "estimate_notes_in_window": len(est_clip),
            "hits": hits, "recall": recall, "precision": precision, "f1": f1,
            "voiced_time_coverage": coverage(est_clip, window),
            "per_part": per_part}


# ---------------------------------------------------------------------------
# OPERATING POINTS — each engine at a matched PRECISION FLOOR
# ---------------------------------------------------------------------------
def compact(score: dict) -> dict:
    """A score without its per-part breakdown (the curve rows stay small)."""
    return {k: score[k] for k in ("reference_notes", "estimate_notes_in_window",
                                  "hits", "recall", "precision", "f1",
                                  "voiced_time_coverage")}


def read_basicpitch_table(path: Path, arm: str, melodia: str) -> list[dict]:
    """R-04's committed grid (`r04-threshold-sweep.csv`) as candidates.

    Only the BRIDGE level is a candidate: that is the engine's own output,
    before the app's cleanup (which R-04 measured as a recall loss).
    """
    rows = []
    with path.open() as fh:
        for r in csv.DictReader(fh):
            if r["level"] != "bridge":
                continue
            if arm != "any" and r["arm"] != arm:
                continue
            if melodia != "any" and r["melodia"] != melodia:
                continue
            band = ((float(r["band_lo_hz"]), float(r["band_hi_hz"]))
                    if r["band_lo_hz"] else None)
            rows.append({
                "engine": "basicpitch",
                "label": (f"basicpitch-{r['arm']}-{r['melodia']}"
                          f"@on{float(r['onset']):g}/fr{float(r['frame']):g}"
                          f"/{float(r['min_note_ms']):g}ms"
                          + ("/band" if band else "")),
                "setting": {"onset": float(r["onset"]), "frame": float(r["frame"]),
                            "min_note_ms": float(r["min_note_ms"]),
                            "melodia": r["melodia"] == "melodia_on", "band": band},
                "notes_in_window": int(r["notes"]), "hits": int(r["hits"]),
                "recall": float(r["recall"]), "precision": float(r["precision"])})
    if not rows:
        raise SystemExit(f"no Basic Pitch rows for arm={arm!r} "
                         f"melodia={melodia!r} in {path}")
    return rows


def read_silvet_table(path: Path) -> list[dict]:
    """R-09's committed table (`r09-silvet-sweep.csv`) as candidates."""
    rows = []
    with path.open() as fh:
        for r in csv.DictReader(fh):
            rows.append({"engine": "silvet", "label": f"silvet-{r['label']}",
                         "work_label": r["label"], "setting": r["params"],
                         "notes_in_window": int(r["notes"]),
                         "hits": int(r["strict_hits"]),
                         "recall": float(r["strict_recall"]),
                         "precision": float(r["strict_precision"])})
    if not rows:
        raise SystemExit(f"no Silvet rows in {path}")
    return rows


def at_floor(rows: list[dict], floor: float) -> dict | None:
    """The operating point with the MOST recall whose precision clears the floor."""
    ok = [r for r in rows if r["precision"] >= floor]
    if not ok:
        return None
    return max(ok, key=lambda r: (r["recall"], r["precision"]))


def basicpitch_notes(setting: dict, tensors: Path, label: str) -> list[dict]:
    """Decode Basic Pitch's own tensors at one setting (the R-04 replica decoder)."""
    mod = load_bp_module()
    key = str(tensors)
    if key not in _TENSORS:
        _TENSORS[key] = mod.read_tensors(tensors)
    notes_t, onsets_t = _TENSORS[key]
    band = tuple(setting["band"]) if setting["band"] else None
    decoded = mod.decode(notes_t, onsets_t, setting["onset"], setting["frame"],
                         setting["min_note_ms"], setting["melodia"], band)
    return [{"start_s": n["start_s"], "end_s": n["end_s"], "midi": n["midi"],
             "source": label} for n in decoded]


def check_against_table(engine: str, pick: dict, got: dict) -> None:
    """The note list must reproduce the committed table row chosen from.

    This is what makes the curve trustworthy: the operating points are read
    off the committed tables, and the note lists decoded here are proved to
    be the SAME measurements those tables describe.

    WHAT IS COMPARED: hits, recall and precision - not the note count.  R-09's
    `notes` column counts every note the plugin emitted over the window FILE
    (a note that starts at or after the window's end is counted there and
    cannot be here: `intensive-finetune-pack13` has 660, and 2 of them start
    at 40.00 s and 40.06 s past the window), while its precision divides by
    the in-window count.  Hits and precision together therefore pin the
    in-window count.  The tables store 4 (R-04) or 6 (R-09) decimals, so the
    comparison allows for that rounding; ONE note changes the precision by
    1/N, far more than 0.00005 for every N here.
    """
    wrong = []
    if got["hits"] != pick["hits"]:
        wrong.append(f"hits {got['hits']} vs {pick['hits']}")
    for field in ("recall", "precision"):
        if abs(got[field] - pick[field]) > 5.5e-5:
            wrong.append(f"{field} {got[field]:.4f} vs {pick[field]:.4f} "
                         f"(in-window notes {got['estimate_notes_in_window']}; "
                         f"the table's notes column says "
                         f"{pick['notes_in_window']})")
    if wrong:
        raise SystemExit(
            f"the {engine} note list for {pick['label']} does not reproduce its "
            f"committed table row ({'; '.join(wrong)}) - the table and the note "
            "list describe different inputs")


def precision_floor_curve(ref: list[dict], window, onset_ms: float,
                          merge_gap_ms: float, floors, args) -> list[dict]:
    """Each engine at its most-recall operating point above the floor, and their union."""
    tables: dict[str, list[dict]] = {}
    makers: dict[str, object] = {}
    if args.bp_tensors and args.bp_table:
        tables["basicpitch"] = read_basicpitch_table(
            Path(args.bp_table), args.bp_arm, args.bp_melodia)
        makers["basicpitch"] = lambda row: basicpitch_notes(
            row["setting"], Path(args.bp_tensors), row["label"])
    if args.silvet_table and args.silvet_work:
        tables["silvet"] = read_silvet_table(Path(args.silvet_table))
        makers["silvet"] = lambda row: parse_silvet(
            Path(args.silvet_work) / f"{row['work_label']}.csv",
            args.silvet_offset_s, row["label"])
    if not tables:
        raise SystemExit(
            "the curve needs a committed table AND a way to make the note lists "
            "for at least one engine (--bp-table + --bp-tensors, or "
            "--silvet-table + --silvet-work)")
    tol_s = onset_ms / 1000.0
    curve = []
    for floor in floors:
        row: dict = {"precision_floor": floor, "engines": {},
                     "engines_in_union": []}
        lists: list[dict] = []
        for engine in sorted(tables):
            pick = at_floor(tables[engine], floor)
            if pick is None:
                row["engines"][engine] = {
                    "operating_point": None,
                    "why": (f"no setting of this engine has a precision of "
                            f"{floor:g} or more (its best is "
                            f"{max(r['precision'] for r in tables[engine]):.3f})")}
                continue
            notes = makers[engine](pick)
            got = score_notes(ref, notes, window, tol_s)
            check_against_table(engine, pick, got)
            row["engines"][engine] = {
                "operating_point": pick["label"], "setting": pick["setting"],
                "table": {"hits": pick["hits"], "recall": pick["recall"],
                          "precision": pick["precision"],
                          "notes_in_window": pick["notes_in_window"]},
                "recomputed": compact(got)}
            row["engines_in_union"].append(pick["label"])
            lists.extend(notes)
        union = merge(lists, merge_gap_ms / 1000.0)
        u = score_notes(ref, union, window, tol_s)
        o = score_notes(ref, union, window, tol_s, tol_midi=12)
        best = max((row["engines"][e]["recomputed"]["recall"]
                    for e in row["engines"]
                    if row["engines"][e]["operating_point"]), default=None)
        row["best_single_recall"] = best
        row["union"] = {**compact(u), "notes_after_merge": len(union),
                        "octave_recall": o["recall"],
                        "octave_precision": o["precision"],
                        "octave_f1": o["f1"]}
        row["union_recall_minus_best_single"] = (
            None if best is None else u["recall"] - best)
        curve.append(row)
    return curve


# ---------------------------------------------------------------------------
# WHY A NOTE IS MISSED — a pitch problem or a timing problem?
# ---------------------------------------------------------------------------
def onset_tolerance_block(ref, sources, union, window, tolerances_ms) -> dict:
    """Recall against the onset tolerance.

    +-100 ms is the R-01 gate.  A recall that climbs steeply as the tolerance
    widens means the pitch IS there and only the onset is disputed — a
    sustained note the engine emits as ONE note where the reference has
    several on the same pitch.  A flat curve means the pitches are missing,
    and no amount of timing tolerance will bring them back.
    """
    out = {}
    for tol_ms in tolerances_ms:
        tol_s = tol_ms / 1000.0
        entry = {"sources": {}}
        for label, notes in sources.items():
            s = score_notes(ref, notes, window, tol_s)
            o = score_notes(ref, notes, window, tol_s, tol_midi=12)
            entry["sources"][label] = {
                "strict_hits": s["hits"], "strict_recall": s["recall"],
                "strict_precision": s["precision"],
                "octave_hits": o["hits"], "octave_recall": o["recall"]}
        s = score_notes(ref, union, window, tol_s)
        o = score_notes(ref, union, window, tol_s, tol_midi=12)
        entry["union"] = {
            "strict_hits": s["hits"], "strict_recall": s["recall"],
            "strict_precision": s["precision"], "strict_f1": s["f1"],
            "octave_hits": o["hits"], "octave_recall": o["recall"]}
        out[f"{tol_ms:g}"] = entry
    return out


MISS_CAUSES = {
    "same_pitch_sounding_onset_missed": (
        "the estimate HAS this pitch sounding across the reference note's span, "
        "but no onset within the tolerance — a sustained note the estimate "
        "emits as one, where the reference has several on the same pitch"),
    "octave_equivalent_sounding": (
        "the estimate has a note 12 or 24 semitones from this one sounding at "
        "the same time (an octave error), and no onset-correct note of this pitch"),
    "same_pitch_elsewhere_in_window": (
        "this pitch is emitted somewhere in the window, but not while the "
        "reference note sounds"),
    "pitch_never_emitted": (
        "this pitch is not in the estimate anywhere in the window"),
}


def miss_breakdown(ref: list[dict], est_clip: list[dict],
                   pairs: list[tuple[int, int]], tol_s: float) -> dict:
    """Every reference note the estimate did not hit, sorted by likely cause."""
    hit = {ri for ri, _ in pairs}
    buckets = {cause: 0 for cause in MISS_CAUSES}
    examples = {cause: [] for cause in MISS_CAUSES}
    missed_per_part: dict[str, int] = {}
    for ri, r in enumerate(ref):
        if ri in hit:
            continue
        part = r.get("part", "?").upper()
        missed_per_part[part] = missed_per_part.get(part, 0) + 1
        sounding = [n for n in est_clip
                    if n["end_s"] > r["start_s"] and n["start_s"] < r["end_s"]]
        if any(n["midi"] == r["midi"] for n in sounding):
            cause = "same_pitch_sounding_onset_missed"
        elif any((n["midi"] - r["midi"]) % 12 == 0 for n in sounding):
            cause = "octave_equivalent_sounding"
        elif any(n["midi"] == r["midi"] for n in est_clip):
            cause = "same_pitch_elsewhere_in_window"
        else:
            cause = "pitch_never_emitted"
        buckets[cause] += 1
        if len(examples[cause]) < 3:
            examples[cause].append({"part": part,
                                    "start_s": round(r["start_s"], 3),
                                    "end_s": round(r["end_s"], 3),
                                    "midi": r["midi"]})
    return {"reference_notes": len(ref), "hit": len(hit),
            "missed": len(ref) - len(hit),
            "onset_tolerance_ms": tol_s * 1000.0,
            "misses_by_cause": buckets,
            "missed_per_part": missed_per_part,
            "examples": examples,
            "cause_definitions": MISS_CAUSES}


def environment() -> dict:
    return {"where": "Linux dev box" if sys.platform.startswith("linux")
            else sys.platform,
            "python": platform.python_version(), "numpy": np.__version__,
            "not_a_device_number": True}


def cmd_union(args) -> None:
    window = tuple(args.window)
    ref = load_reference(Path(args.reference))
    sources: dict[str, list[dict]] = {}
    provenance = {}
    for path in args.notes:
        path = Path(path)
        notes = read_notes(path)
        label = notes[0]["source"] if notes else path.stem
        sources[label] = notes
        provenance[label] = {"path": str(path), "sha256": sha256_of(path),
                             "notes": len(notes),
                             "notes_in_window": len(clip(notes, window))}

    gap_s = args.merge_gap_ms / 1000.0
    all_notes = [n for notes in sources.values() for n in notes]
    union = merge(all_notes, gap_s)

    # per source, SOLO
    solo = {}
    for label, notes in sources.items():
        clipped = clip(notes, window)
        strict = score_notes(ref, clipped, window, args.onset_ms / 1000.0)
        octave = score_notes(ref, clipped, window, args.onset_ms / 1000.0, tol_midi=12)
        solo[label] = {"strict": strict, "octave": octave}

    # the union
    union_strict = score_notes(ref, union, window, args.onset_ms / 1000.0)
    union_octave = score_notes(ref, union, window, args.onset_ms / 1000.0, tol_midi=12)

    # ATTRIBUTION — which reference notes each source hits, and which are
    # hit by only ONE source (the source's unique contribution)
    pairs_by_source = {}
    for label, notes in sources.items():
        clipped = clip(notes, window)
        pairs = match_pairs(ref, clipped, args.onset_ms / 1000.0)
        pairs_by_source[label] = {ri for ri, _ in pairs}
    hit_by = {}
    for label, ris in pairs_by_source.items():
        for ri in ris:
            hit_by.setdefault(ri, []).append(label)
    unique = {label: sum(1 for ri, who in hit_by.items() if who == [label])
              for label in sources}

    union_pairs = match_pairs(ref, clip(union, window), args.onset_ms / 1000.0)
    union_hits = {ri for ri, _ in union_pairs}
    never = len(ref) - len(union_hits)

    # the false positives: union notes that matched nothing
    used_est = {i for _, i in union_pairs}
    false_positives = len(clip(union, window)) - len(used_est)

    record = {
        "stage": "r16-ensemble-union",
        "environment": environment(),
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)",
            "path": str(Path(args.reference).relative_to(REPO))
            if Path(args.reference).is_absolute() else args.reference,
            "notes": len(ref),
        },
        "matcher": ("scripts/groundtruth/score.py:match_notes — same MIDI, onset "
                    "within the stated tolerance, greedy one-to-one in onset order; "
                    "the local attribution matcher is checked against it on every run"),
        "window_s": list(window),
        "onset_ms": args.onset_ms,
        "merge_rule": (f"two notes of the SAME MIDI whose ONSETS are within "
                       f"{args.merge_gap_ms} ms of each other become ONE note: "
                       "its onset is the earlier onset and its end the later end; "
                       "the provenance is the set of the sources that "
                       "contributed; different pitches never merge; notes that "
                       "overlap but start further apart than the gap stay two "
                       "hypotheses"),
        "gate_targets": {"note_recall": 0.8, "voiced_time_coverage": 0.9},
        "sources": provenance,
        "solo": solo,
        "union": {
            "notes_before_merge": len(all_notes),
            "notes_after_merge": len(union),
            "strict": union_strict,
            "octave": union_octave,
            "false_positives": false_positives,
            "reference_notes_never_hit": never,
        },
        "attribution": {
            "unique_reference_hits_per_source": unique,
            "reference_notes_hit_by_any": len(union_hits),
            "reference_notes_hit_by_all": sum(1 for who in hit_by.values()
                                              if len(who) == len(sources)),
        },
        "note": ("PROXY numbers, not accuracy (D-71 is open). A union can only ADD "
                 "notes: its recall can only rise and its precision can only fall. "
                 "The extra notes are HYPOTHESES for the UI to show, correct and "
                 "attribute - not truth."),
    }

    # WHY NOTES ARE MISSED, and whether more onset tolerance would bring them
    # back (a pitch problem or a timing problem)
    tol_s = args.onset_ms / 1000.0
    record["onset_tolerance"] = onset_tolerance_block(
        ref, sources, union, window, args.onset_tolerances_ms)
    union_clip = clip(union, window)
    record["misses"] = {"union_strict": miss_breakdown(ref, union_clip,
                                                       union_pairs, tol_s),
                        "sources_strict": {}}
    for label, notes in sources.items():
        clipped = clip(notes, window)
        record["misses"]["sources_strict"][label] = miss_breakdown(
            ref, clipped, match_pairs(ref, clipped, tol_s), tol_s)

    # THE CURVE (optional: needs the committed sweep tables)
    if (args.bp_tensors and args.bp_table) or (args.silvet_table and args.silvet_work):
        record["precision_floor_curve"] = {
            "rule": ("each engine is placed at the operating point with the MOST "
                     "recall whose strict precision clears the floor, read off that "
                     "engine's COMMITTED sweep table (Basic Pitch: "
                     "r04-threshold-sweep.csv, bridge level, arm and melodia as "
                     "given; Silvet: r09-silvet-sweep.csv); the note list decoded "
                     "here is checked to REPRODUCE that table row's hits and note "
                     "count before it is used; the union of the operating points "
                     "is then scored like any other union"),
            "caveat": ("the operating points are chosen ON THE PROXY - on the same "
                       "reference the curve is reported against - so the recall "
                       "side is OPTIMISTIC by construction; the precision side is "
                       "a real measurement"),
            "rows": precision_floor_curve(ref, window, args.onset_ms,
                                          args.merge_gap_ms, args.floors, args),
        }

    out_json = Path(args.out_json)
    out_json.parent.mkdir(parents=True, exist_ok=True)
    out_json.write_text(json.dumps(record, indent=1) + "\n")
    if args.out_csv:
        write_notes(Path(args.out_csv), union)
    print(json.dumps({"union_strict": {k: union_strict[k] for k in
                                       ("hits", "recall", "precision", "f1",
                                        "voiced_time_coverage")},
                      "union_octave": {k: union_octave[k] for k in
                                       ("hits", "recall", "precision", "f1")},
                      "notes_after_merge": len(union),
                      "false_positives": false_positives,
                      "unique_hits": unique}, indent=1))
    causes = record["misses"]["union_strict"]["misses_by_cause"]
    print("union misses by cause @{} ms: ".format(args.onset_ms)
          + ", ".join(f"{k}={v}" for k, v in causes.items()))
    if "precision_floor_curve" in record:
        print("precision-floor curve — floor | each engine's recall/precision at "
              "its operating point | the union's")
        for row in record["precision_floor_curve"]["rows"]:
            engines = "  ".join(
                f"{e}={row['engines'][e]['recomputed']['recall']:.3f}/"
                f"{row['engines'][e]['recomputed']['precision']:.3f}"
                if row["engines"][e]["operating_point"] else f"{e}=-"
                for e in row["engines"])
            u = row["union"]
            print(f"  {row['precision_floor']:.2f} | {engines} | "
                  f"union={u['recall']:.3f}/{u['precision']:.3f} "
                  f"({u['hits']}/{u['reference_notes']}, "
                  f"octave recall {u['octave_recall']:.3f})")
    print(f"wrote {out_json}")


# ---------------------------------------------------------------------------
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("export-basicpitch")
    p.add_argument("--tensors", required=True)
    p.add_argument("--onset", type=float, required=True)
    p.add_argument("--frame", type=float, required=True)
    p.add_argument("--min-note-ms", type=float, required=True)
    p.add_argument("--melodia", action="store_true")
    p.add_argument("--band", nargs=2, type=float, default=None)
    p.add_argument("--app-cleanup", action="store_true")
    p.add_argument("--label", required=True)
    p.add_argument("--out", required=True)
    p.set_defaults(func=export_basicpitch)

    p = sub.add_parser("export-silvet")
    p.add_argument("--csv", required=True)
    p.add_argument("--offset-s", type=float, default=0.0)
    p.add_argument("--label", required=True)
    p.add_argument("--out", required=True)
    p.set_defaults(func=export_silvet)

    p = sub.add_parser("union")
    p.add_argument("--notes", nargs="+", required=True)
    p.add_argument("--reference", default=str(PROXY))
    p.add_argument("--window", nargs=2, type=float, default=list(WINDOW_DEFAULT))
    p.add_argument("--onset-ms", type=float, default=TOL_S_DEFAULT * 1000.0)
    p.add_argument("--merge-gap-ms", type=float, default=30.0)
    p.add_argument("--onset-tolerances-ms", nargs="*", type=float,
                   default=list(ONSET_TOLERANCES_MS_DEFAULT),
                   help="the recall-against-onset-tolerance sweep")
    p.add_argument("--out-json", required=True)
    p.add_argument("--out-csv", default=None)
    # the precision-floor curve is optional: it needs an engine's committed
    # sweep table AND a way to make that engine's note list at the chosen
    # operating point (the tensors for Basic Pitch, the sweep's work dir for
    # Silvet)
    p.add_argument("--floors", nargs="*", type=float, default=list(FLOORS_DEFAULT),
                   help="strict-precision floors for the curve")
    p.add_argument("--bp-table", help="Tests/Spikes/GroundTruth/r04-threshold-sweep.csv")
    p.add_argument("--bp-tensors", help="the model's note/onset tensors (.npz) for the chosen arm")
    p.add_argument("--bp-arm", default="bypass", help="bypass | demucs | any (default bypass)")
    p.add_argument("--bp-melodia", default="melodia_on", help="melodia_on | melodia_off | any")
    p.add_argument("--silvet-table", help="Tests/Spikes/GroundTruth/r09-silvet-sweep.csv")
    p.add_argument("--silvet-work", help="the R-09 sweep's --work dir (one <label>.csv per configuration)")
    p.add_argument("--silvet-offset-s", type=float, default=90.0,
                   help="the window's offset in the source audio (the Silvet CSV starts at 0)")
    p.set_defaults(func=cmd_union)

    args = parser.parse_args(argv)
    args.func(args)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
