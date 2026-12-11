#!/usr/bin/env python3
"""Per-note reliability for an annotation of a STEREO recording.

A wide stereo mix is several balances of the same performance: a voice
panned left is loudest in the left channel, masked in the right. The same
tracker run on each balance gives a different note list, and a note that
survives a change of balance is more to be relied on than one that does not.
Nothing in this uses a musical prior, a fixture or an ear.

The recording is annotated at five balances, (1-w)*L + w*R for
w = 0, .25, .5, .75, 1. The output is the w = .5 annotation — the plain
downmix — with every note carrying

    support   in how many of the OTHER FOUR balances a note of the same part,
              the same MIDI and an onset within 100 ms exists (0..4)

and a `reliability` block holding the measured agreement between the two
channels, so that the file states its own uncertainty.

WHAT SUPPORT DOES NOT SAY. A note that is wrong in every balance — a
systematic error of the tracker — has support 4. On the one real recording
measured so far the left and right channels agree on pitch and part in only
58% of the part-frames where both are voiced, so read support as "where to
start listening", never as "already checked".

    python3 scripts/groundtruth/support.py song_stereo.wav 90 130 \
        --out proxy.json --csv proxy.csv --note "what this file is"

Views are processed one at a time: the 16384-point spectrum of a 40 s
excerpt is 113 MB, and this runs on a 7.6 GB dev box. Five views of 40 s
take 38 s and 338 MB peak RSS there.

In the output, `frames[part]` is the pitch of every frame as a fractional
MIDI number; 0.0 means UNVOICED (no part's range reaches MIDI 0).
"""
import argparse
import csv
import datetime
import json
import os
import platform
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import annotate as A      # noqa: E402
import score as SC        # noqa: E402

PANS = (0.0, 0.25, 0.5, 0.75, 1.0)
MID = 0.5


def annotate_at(wav, t0, t1, pan, extra):
    return A.main([wav, str(t0), str(t1), "--quiet", "--pan", str(pan)] + extra)


def add_support(mid, others, names, tol_s=0.1):
    hist = [0] * (len(others) + 1)
    for p in names:
        for nt in mid["parts"][p]:
            k = 0
            for v in others:
                k += any(o["midi"] == nt["midi"]
                         and abs(o["start_s"] - nt["start_s"]) <= tol_s
                         for o in v["parts"][p])
            nt["support"] = k
            hist[k] += 1
    return hist


def channel_agreement(left, right, mid, names, tol_s=0.1):
    """Note-level and frame-level agreement between the two channels, and how
    much of the excerpt the OUTPUT (the mid view) leaves voiced."""
    notes = {}
    tot = [0, 0, 0]
    for p in names:
        h, nl, nr = _agree(left["parts"][p], right["parts"][p], tol_s)
        for k, v in enumerate((h, nl, nr)):
            tot[k] += v
        notes[p] = _f1(h, nl, nr)
    notes["ALL"] = _f1(*tot)
    frames, acc = {}, np.zeros(4, dtype=np.int64)
    for p in names:
        a = np.asarray(left["path"][p]); b = np.asarray(right["path"][p])
        both = (a >= 0) & (b >= 0)
        diff = both & (a != b)
        other = np.zeros(len(a), dtype=bool)
        for q in names:
            if q != p:
                other |= diff & (np.asarray(right["path"][q]) == a)
        row = np.array([int(both.sum()), int((both & (a == b)).sum()),
                        int((diff & other).sum()), int((diff & ~other).sum())])
        acc += row
        frames[p] = _shares(row)
    frames["ALL"] = _shares(acc)
    return {"note_level": notes, "frame_level": frames,
            "voiced_part_frames": {p: float((np.asarray(path) >= 0).mean())
                                   for p, path in mid["path"].items()}}


def _agree(ref, est, tol_s):
    h, _ = SC.match_notes(ref, est, tol_s)
    return h, len(ref), len(est)


def _f1(h, nl, nr):
    return {"matched": h, "left": nl, "right": nr,
            "f1": 2 * h / (nl + nr) if (nl + nr) else 0.0}


def _shares(row):
    both, agree, relabel, diff = (int(v) for v in row)
    d = {"both_voiced": both, "same_pitch_and_part": agree,
         "same_pitch_other_part": relabel, "different_pitch": diff}
    if both:
        for k in ("same_pitch_and_part", "same_pitch_other_part",
                  "different_pitch"):
            d[k + "_share"] = d[k] / both
    return d


def write_csv(mid, path, names):
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["part", "start_s", "end_s", "midi", "support"])
        for p in names:
            for nt in mid["parts"][p]:
                w.writerow([p, f"{nt['start_s']:.3f}", f"{nt['end_s']:.3f}",
                            nt["midi"], nt["support"]])


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("wav", help="STEREO 16-bit PCM")
    ap.add_argument("t0", type=float); ap.add_argument("t1", type=float)
    ap.add_argument("--out", required=True)
    ap.add_argument("--csv", default=None)
    ap.add_argument("--note", default=None,
                    help="free text stored in the output's `note` field")
    ap.add_argument("--extra", default="",
                    help="further annotate.py options, e.g. '--jump-w 0.7'")
    ap.add_argument("--provenance", default=None,
                    help="JSON file describing the source audio; embedded "
                         "verbatim so the output says what it was made from")
    a = ap.parse_args(argv)
    extra = a.extra.split()

    views, tunings = {}, {}
    for w in PANS:
        out = annotate_at(a.wav, a.t0, a.t1, w, extra)
        views[w] = out
        tunings[str(w)] = out["tuning_cents"]
        print(f"  pan {w}: tuning {out['tuning_cents']:+.1f} cents, "
              f"{sum(len(v) for v in out['parts'].values())} notes", file=sys.stderr,
              flush=True)
    mid = views[MID]
    names = [p for p in A.PART_ORDER if p in mid["parts"]]
    hist = add_support(mid, [v for w, v in views.items() if w != MID], names)
    left, right = views[0.0], views[1.0]
    mid["note"] = a.note
    mid["status"] = ("UNVALIDATED MACHINE PROXY. Not ground truth. Produced by "
                     "scripts/groundtruth/annotate.py + support.py; no human has "
                     "checked a note in it.")
    mid["reliability"] = {
        "method": "annotated at five mix balances; support = in how many of the "
                  "other four a same-part, same-MIDI note with an onset within "
                  "100 ms exists",
        "tuning_cents_by_pan": tunings,
        "notes_by_pan": {str(w): sum(len(v) for v in o["parts"].values())
                         for w, o in views.items()},
        "support_histogram": {str(k): v for k, v in enumerate(hist)},
        "left_vs_right": channel_agreement(left, right, mid, names)}
    # the integer frame path was needed for the agreement above and for
    # nothing downstream (score.py reads `frames`); it is also half the file
    for v in views.values():
        v.pop("path", None)
    mid["wav"] = os.path.basename(a.wav)
    mid["provenance"] = {
        "source": json.load(open(a.provenance)) if a.provenance else None,
        "excerpt": {"t0_s": a.t0, "t1_s": a.t1, "sample_rate": mid["sr"],
                    "sample_start": int(round(a.t0 * mid["sr"])),
                    "sample_end": int(round(a.t1 * mid["sr"]))},
        "generated_utc": datetime.datetime.now(datetime.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"),
        "environment": {"python": platform.python_version(),
                        "numpy": np.__version__,
                        "system": f"{platform.system()} {platform.machine()}",
                        "model": "none — numpy only"}}
    with open(a.out, "w") as f:
        json.dump(mid, f, separators=(",", ":"), allow_nan=False)
    if a.csv:
        write_csv(mid, a.csv, names)
    r = mid["reliability"]
    lv = r["left_vs_right"]
    print(f"wrote {a.out}", file=sys.stderr)
    print(f"notes {hist and sum(hist)}; support 0..4 = {hist}; "
          f">=3: {100 * (hist[3] + hist[4]) / sum(hist):.0f}%, "
          f"<=1: {100 * (hist[0] + hist[1]) / sum(hist):.0f}%", file=sys.stderr)
    print(f"left vs right: note F1 {lv['note_level']['ALL']['f1']:.3f} "
          f"({lv['note_level']['ALL']['matched']} of "
          f"{lv['note_level']['ALL']['left']}/{lv['note_level']['ALL']['right']}); "
          f"frames both voiced, same pitch+part "
          f"{100 * lv['frame_level']['ALL']['same_pitch_and_part_share']:.0f}%",
          file=sys.stderr)
    return mid


if __name__ == "__main__":
    main()
