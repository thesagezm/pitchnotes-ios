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

    # 2. union them and score the union
    python3 scripts/groundtruth/ensemble_union.py union \
        --notes bp.csv silvet.csv --out-json r16-union.json \
        --out-csv r16-union-notes.csv
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import json
import math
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
    """
    est_order = sorted(range(len(est)), key=lambda i: est[i]["start_s"])
    used = [False] * len(est)
    pairs: list[tuple[int, int]] = []
    for ri, r in enumerate(sorted(ref, key=lambda n: n["start_s"])):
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
def export_silvet(args) -> None:
    notes = []
    for raw in Path(args.csv).read_text().splitlines():
        if not raw.strip():
            continue
        m = SILVET_LINE.match(raw)
        if not m:
            raise SystemExit(f"unparsed Silvet line: {raw!r}")
        start = float(m.group(1)) + args.offset_s
        dur = float(m.group(2)) if m.group(2) else 0.0
        bins = m.group(3).split()
        hz = float(bins[0])
        midi = int(round(69.0 + 12.0 * math.log2(hz / 440.0)))
        notes.append({"start_s": start, "end_s": start + dur, "midi": midi,
                      "source": args.label})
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
        "merge_rule": (f"same MIDI within {args.merge_gap_ms} ms of the previous "
                       "note's end becomes ONE note; the span is the union of the "
                       "spans; the provenance is the set of the sources; different "
                       "pitches never merge"),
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
    p.add_argument("--out-json", required=True)
    p.add_argument("--out-csv", default=None)
    p.set_defaults(func=cmd_union)

    args = parser.parse_args(argv)
    args.func(args)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
