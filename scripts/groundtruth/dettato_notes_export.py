#!/usr/bin/env python3
"""R-16 — export dettato's NOTE LIST for the union chain.

WHY THIS EXISTS
    The R-05/R-06 records carry dettato's METRICS, not its notes, and the
    union chain needs the notes themselves.  This driver calls the committed
    sweep's own `run_arm` (so the engine is the one that was measured) and
    writes the chosen level's note list in the common union format
    (start_s, end_s, midi, source).

    It also prints the level's own strict/octave numbers, so the export can
    be CHECKED against the committed R-06 record: the numbers must match.

    NOTHING OF DETTATO IS IN THE REPOSITORY: the engine is GPL/NC-encumbered
    (D-45, D-73) and is run from a scratch checkout with its weights in the
    Hugging Face cache.  The weights and the audio stay out of git; only
    the NUMBERS and the note list come back.

USAGE
    python3 scripts/groundtruth/dettato_notes_export.py \
        --input <wav> --label dettato-r06-on02_v202 \
        --thresholds fr=0.10,on=0.02,v2=0.02,off=0.15,nms=1 \
        --offset-s 90 --level transcriber --out dettato.csv
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "Tests" / "Spikes"))
sys.path.insert(0, str(REPO / "scripts" / "groundtruth"))

import dettato_accuracy as det  # noqa: E402

PROXY = REPO / "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--input", required=True, help="the WAV dettato reads")
    parser.add_argument("--label", required=True)
    parser.add_argument("--thresholds", default="",
                        help="the decoder overrides, e.g. fr=0.10,on=0.02")
    parser.add_argument("--offset-s", type=float, default=0.0)
    parser.add_argument("--window", nargs=2, type=float, default=(90.0, 130.0))
    parser.add_argument("--level", default="transcriber",
                        choices=["transcriber", "repaired"])
    parser.add_argument("--reference", default=str(PROXY))
    parser.add_argument("--threads", type=int, default=0)
    parser.add_argument("--device", default="cpu")
    parser.add_argument("--out", required=True)
    parser.add_argument("--out-json", default=None)
    args = parser.parse_args(argv)

    thresholds = det.parse_thresholds(args.thresholds)
    report = det.run_arm(args.input, args.label, args.reference,
                         window=tuple(args.window), thresholds=thresholds,
                         offset_s=args.offset_s, hop_frac=0.25,
                         device=args.device, threads=args.threads)
    notes_by_level = report.pop("_notes")
    notes = notes_by_level.get(args.level) or []
    lo, hi = args.window
    in_window = [n for n in notes if n["end_s"] > lo and n["start_s"] < hi]

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(["start_s", "end_s", "midi", "source"])
        for note in sorted(in_window, key=lambda n: (n["start_s"], n["midi"])):
            writer.writerow([f"{note['start_s']:.6f}", f"{note['end_s']:.6f}",
                             note["midi"], args.label])

    block = report["levels"].get(args.level, {})
    print(json.dumps({
        "label": args.label,
        "level": args.level,
        "thresholds": report.get("transcriber_thresholds"),
        "notes_in_window": len(in_window),
        "strict": block.get("score", {}),
        "octave": report.get("levels", {}).get(args.level, {}).get("octave"),
        "transcriber_seconds": report.get("transcriber_seconds"),
        "repair_seconds": report.get("repair_seconds"),
        "peak_rss_mb": report.get("peak_rss_mb"),
        "out": str(out),
    }, indent=1, default=str))
    if args.out_json:
        Path(args.out_json).write_text(json.dumps(report, indent=1, default=str) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
