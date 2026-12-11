#!/usr/bin/env python3
"""Fixture regression for scripts/groundtruth/annotate.py. Exit 1 on violation.

Four configurations must pass and two MUST FAIL.

PASS

    satb5_22050              static five-part chord, 4 s, at the committed rate
    satb5_prog_22050         four chords, 8 s, at the committed rate
    satb5_prog_44100         the SAME progression at 44.1 kHz — the real
                             recording's rate
    satb5_prog_44100 --n-fft 4096
                             the same at a coarse 10.77 Hz bin. It passes
                             BECAUSE OF PEAK SPACING (see the second
                             must-fail row).

MUST FAIL — if either ever passes, the fixture has stopped showing what it
exists to show and must be repaired, not the threshold lowered:

    1. THE PLATEAU, at the measurement layer. With n_fft 4096 at 44.1 kHz a
       semitone at the fixture's bass note (130.8 Hz) is 0.72 of a bin, and
       MIDI 46..49 read ONE identical fundamental amplitude. Nine
       neighbouring pitches must not collapse to few distinct readings.
    2. TRACKING WITHOUT PEAK SPACING at n_fft 4096 (--spacing 1). The
       plateau is a cluster of equally strong neighbours; a plain
       strongest-k candidate set spends its whole budget on it and starves
       the upper registers: 8 of 20 notes.

Why the 44.1 kHz fixture exists: the two earlier fixtures were 22.05 kHz,
with bins half as wide, so neither the plateau nor the starvation could
occur in them. Either fix alone — the long FFT, or peak spacing — is enough
for this CLEAN fixture. The real recording needs both, for different
reasons: resolution, and the fact that real voices' peaks are two semitones
wide whatever the FFT length.

These are SYNTHETIC, clean, exact-A440 signals with no vibrato. Passing them
says the arithmetic is right. It says nothing about a real recording — see
the module docstring of annotate.py for what was measured there.

    python3 scripts/groundtruth/regress.py            # table + exit status
"""
import argparse
import os
import platform
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import annotate as A      # noqa: E402
import score as SC        # noqa: E402

FIX = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                    "..", "..", "Tests", "Spikes", "Fixtures"))

PASS_ROWS = [
    ("satb5_22050", "4", [], 5, 0.99, "static chord, 22.05 kHz"),
    ("satb5_prog_22050", "8", [], 19, 0.99, "progression, 22.05 kHz"),
    ("satb5_prog_44100", "8", [], 19, 0.99, "progression, 44.1 kHz"),
]
PASS_ROWS_EXTRA = [
    ("satb5_prog_44100", "8", ["--n-fft", "4096"], 19, 0.99,
     "progression, 44.1 kHz, n_fft 4096"),
]
# (n_fft, frames to read, pitches to read, max distinct readings allowed)
PLATEAU = (4096, (40, 100), range(44, 53), 5)
STARVED = ("satb5_prog_44100", "8", ["--n-fft", "4096", "--spacing", "1"], 12,
           "progression, 44.1 kHz, n_fft 4096, NO peak spacing")


def run(name, t1, extra):
    out = A.main([os.path.join(FIX, name + ".wav"), "0", t1, "--quiet"] + extra)
    refs = SC.load_fixture_truth(os.path.join(FIX, name + "_truth.json"))
    names = list(refs)
    notes = SC.note_metrics(refs, out["parts"], 0.1, names)
    frames = SC.frame_metrics(refs, out, 50.0, names)
    return out, notes["ALL"], frames["ALL"]


def distinct_readings(n_fft, frames, pitches):
    """How many different fundamental amplitudes `pitches` read, at its most
    over the given frames."""
    a = A.add_args(argparse.ArgumentParser()).parse_args(
        [os.path.join(FIX, "satb5_prog_44100.wav"), "0", "8", "--quiet",
         "--n-fft", str(n_fft)])
    m = A.measure(a, list(A.PART_ORDER), [A.PARTS[p] for p in A.PART_ORDER])
    idx = {p: i for i, p in enumerate(m["pitches"])}
    worst = 0
    for t in frames:
        vals = {round(float(m["a1"][t, idx[p]]), 4) for p in pitches}
        worst = max(worst, len(vals))
    return worst


def main():
    bad = 0
    print(f"environment: python {platform.python_version()}, numpy {np.__version__}, "
          f"{platform.system()} {platform.machine()}")
    print(f"{'fixture and options':52s} {'n_fft':>6s} {'tuning':>8s} {'notes':>9s} "
          f"{'F1':>6s} {'frame F1':>9s}  verdict")
    for name, t1, extra, min_hits, min_f1, what in PASS_ROWS + PASS_ROWS_EXTRA:
        out, n, f = run(name, t1, extra)
        ok = n["hits"] >= min_hits and f["f1"] >= min_f1
        bad += not ok
        print(f"{(name + ' ' + ' '.join(extra)).strip():52s} {out['n_fft']:6d} "
              f"{out['tuning_cents']:+7.1f}c {n['hits']:4d}/{n['ref']:<4d} "
              f"{n['f1']:6.3f} {f['f1']:9.3f}  {'ok' if ok else 'VIOLATED'}  "
              f"({what}; needs >={min_hits} notes, frame F1 >={min_f1})")
    n_fft, frames, pitches, limit = PLATEAU
    worst = distinct_readings(n_fft, frames, pitches)
    fine = distinct_readings(16384, frames, pitches)
    ok = worst <= limit
    bad += not ok
    print(f"{'plateau: distinct fundamental readings over MIDI 44..52':52s} "
          f"{n_fft:6d} {'':8s} {worst:9d} {'':6s} {'':9s}  "
          f"{'fails as it must' if ok else 'NO LONGER FAILS'}  (at n_fft 16384 "
          f"there are {fine}; needs <={limit})")
    name, t1, extra, max_hits, what = STARVED
    out, n, f = run(name, t1, extra)
    ok = n["hits"] <= max_hits
    bad += not ok
    print(f"{(name + ' ' + ' '.join(extra)).strip():52s} {out['n_fft']:6d} "
          f"{out['tuning_cents']:+7.1f}c {n['hits']:4d}/{n['ref']:<4d} "
          f"{n['f1']:6.3f} {f['f1']:9.3f}  "
          f"{'fails as it must' if ok else 'NO LONGER FAILS'}  ({what}; "
          f"needs <={max_hits} notes)")
    if bad:
        print(f"REGRESSION: {bad} row(s) violated")
        return 1
    print("all rows as expected")
    return 0


if __name__ == "__main__":
    sys.exit(main())
