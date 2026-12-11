#!/usr/bin/env python3
"""Score a per-part note annotation against a reference.

THE METRICS (the repo's own conventions, Tests/Spikes/bench_f1.py §1)

  NOTE LEVEL — a reference note HITS when one estimate note has the same
  MIDI pitch and an onset within --onset-ms (default 100 ms), matched
  greedily one-to-one in onset order. recall = hits / reference notes,
  precision = hits / estimate notes (spurious notes count against it).

  FRAME LEVEL — on the estimate's frame grid. A frame HITS when both sides
  are voiced and the pitches are within --cents (default 50). `coverage` is
  the R1 gate's "voiced-time coverage": the share of the REFERENCE's voiced
  frames on which the estimate is voiced and within tolerance. It is the
  frame-level recall under the gate's name.

  ±50 cents with integer-MIDI references is the same test as "same semitone"
  once both sides are expressed in the same tuning: annotate.py reports its
  frames relative to the recording's estimated tuning, so a hand label in
  note names compares like with like.

  An annotate.py output scored against ITSELF gives frame F1 0.995, not
  1.000, and that is expected: its note onsets are refined up to 70 ms ahead
  of the frame at which the tracker switched (the attack of the note's own
  fundamental), and runs shorter than its --min-dur are frames but not
  notes. Notes and frames are two views of one annotation that differ by
  that much at note starts.

REFERENCE FORMATS

  · a fixture truth JSON (Tests/Spikes/Fixtures/*_truth.json: chords as
    blocks of one note per voice, ascending, mapped onto the parts);
  · a per-part annotation JSON — `parts` maps a part name to a list of
    {start_s, end_s, midi}. A corrected proxy is this, and so is another
    annotation when what is wanted is AGREEMENT between two runs;
  · CSV `part,start_s,end_s,midi` (--from-csv; tab-separated is accepted
    too). This is the text form a human corrects.

USAGE
    python3 scripts/groundtruth/score.py reference.json estimate.json
    python3 scripts/groundtruth/score.py corrected.csv estimate.json --from-csv
    python3 scripts/groundtruth/score.py a.json b.json --json result.json

This is a MEASUREMENT: the exit code is 0 whenever it ran.
"""
import argparse
import json
import math
import sys

ORDER5 = ["BASS", "BARITONE", "BARITENOR", "T2", "T1"]


def load_fixture_truth(path):
    """Per-part notes from a fixture's chord blocks."""
    truth = json.load(open(path))
    notes = truth["notes"]
    n_parts = len(truth["parts"])
    order = ORDER5[:n_parts]
    refs = {p: [] for p in truth["parts"]}
    for c in range(len(notes) // n_parts):
        block = sorted(notes[c * n_parts:(c + 1) * n_parts], key=lambda n: n["midi"])
        for slot, n in enumerate(block):
            refs[order[slot]].append({"midi": n["midi"], "start_s": n["start_s"],
                                      "end_s": n.get("end_s")})
    # the ascending order maps onto the parts only if it reproduces the
    # fixture's own per-part pitch lists — a fixture it does not fit is a
    # fixture this loader must refuse
    for p, mids in truth["parts"].items():
        got = [r["midi"] for r in refs[p]]
        if got != list(mids):
            raise SystemExit(f"{path}: {p}: block order gives {got}, fixture "
                             f"says {list(mids)} — not an ascending-voicing "
                             "fixture; use a per-part reference")
    return refs


def load_csv(path):
    """`part,start_s,end_s,midi`, comma or tab separated, header optional,
    `#` lines ignored."""
    refs = {}
    with open(path) as f:
        first = f.readline()
        f.seek(0)
        delim = "\t" if "\t" in first else ","
        for ln, line in enumerate(f, 1):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            cells = [c.strip() for c in line.split(delim)]
            if cells[0].lower() == "part":
                continue
            if len(cells) < 4:
                raise SystemExit(f"{path}:{ln}: need part,start_s,end_s,midi")
            try:
                refs.setdefault(cells[0].upper(), []).append(
                    {"start_s": float(cells[1]), "end_s": float(cells[2]),
                     "midi": int(round(float(cells[3])))})
            except ValueError as e:
                raise SystemExit(f"{path}:{ln}: {e}")
    if not refs:
        raise SystemExit(f"{path}: no note rows")
    return refs


def load_reference(path, from_csv=False):
    if from_csv or path.lower().endswith((".csv", ".tsv", ".txt")):
        return load_csv(path)
    doc = json.load(open(path))
    parts = doc.get("parts", {})
    if parts and all(isinstance(v, list) and (not v or isinstance(v[0], dict))
                     for v in parts.values()):
        return {p: [dict(n) for n in v] for p, v in parts.items()}
    return load_fixture_truth(path)


def match_notes(ref, est, tol_s, tol_midi=0):
    """Greedy one-to-one matching in onset order. Returns (hits, used_est)."""
    est_order = sorted(range(len(est)), key=lambda i: est[i]["start_s"])
    used = [False] * len(est)
    hits = 0
    for r in sorted(ref, key=lambda n: n["start_s"]):
        for i in est_order:
            if used[i]:
                continue
            if abs(est[i]["midi"] - r["midi"]) > tol_midi:
                continue
            if abs(est[i]["start_s"] - r["start_s"]) <= tol_s:
                used[i] = True
                hits += 1
                break
    return hits, used


def note_metrics(refs, est_parts, tol_s, names):
    out, tot = {}, [0, 0, 0]
    for p in names:
        ref, est = refs.get(p, []), est_parts.get(p, [])
        h, _ = match_notes(ref, est, tol_s)
        r, e = len(ref), len(est)
        for k, v in enumerate((h, r, e)):
            tot[k] += v
        out[p] = _ratios(h, r, e)
    out["ALL"] = _ratios(*tot)
    return out


def ref_track(notes, n_frames, fps, t0):
    """Piecewise-constant reference MIDI per frame (0 = unvoiced).

    Frame t is centred on t0 + t/fps and is inside a note while
    start_s <= t0 + t/fps < end_s. The bounds are CEILINGS, not floors: a
    floor drops the last frame of every note — the one centred just before
    its end — which cost 0.003 of frame F1 on every fixture until the
    regression check caught it.
    """
    track = [0.0] * n_frames
    for nt in notes:
        a = max(0, math.ceil((nt["start_s"] - t0) * fps - 1e-6))
        b = min(n_frames, math.ceil((nt["end_s"] - t0) * fps - 1e-6))
        for t in range(a, b):
            track[t] = float(nt["midi"])
    return track


def frame_metrics(refs, est, cents, names):
    tol = cents / 1200.0
    fps, t0 = est["fps"], est["t0"]
    out, tot = {}, [0, 0, 0]
    for p in names:
        e = est.get("frames", {}).get(p)
        if e is None:
            continue
        track = ref_track(refs.get(p, []), len(e), fps, t0)
        hits = sum(1 for r, x in zip(track, e)
                   if r > 0 and x > 0 and abs(log2(x / r)) <= tol)
        rv = sum(1 for r in track if r > 0)
        ev = sum(1 for x in e if x > 0)
        for k, v in enumerate((hits, rv, ev)):
            tot[k] += v
        m = _ratios(hits, rv, ev)
        m["coverage"] = m["recall"]
        out[p] = m
    if len(out) < len(names):
        return None
    m = _ratios(*tot)
    m["coverage"] = m["recall"]
    out["ALL"] = m
    return out


def log2(x):
    return math.log2(x)


def _ratios(h, r, e):
    rec = h / r if r else 0.0
    prec = h / e if e else 0.0
    return {"hits": h, "ref": r, "est": e, "recall": rec, "precision": prec,
            "f1": 2 * rec * prec / (rec + prec) if (rec + prec) else 0.0}


def fmt(m, kind):
    if kind == "notes":
        return (f"{m['hits']:5d} {m['ref']:4d} {m['est']:4d} {m['recall']:7.3f} "
                f"{m['precision']:8.3f} {m['f1']:6.3f}")
    return (f"{m['hits']:6d} {m['ref']:6d} {m['est']:6d} {m['f1']:7.3f} "
            f"{m['coverage']:8.3f} {m['precision']:9.3f}")


HEAD = {"notes": f"{'part':10s} {'hits':>5s} {'ref':>4s} {'est':>4s} "
                 f"{'recall':>7s} {'precision':>8s} {'F1':>6s}",
        "frames": f"{'part':10s} {'hits':>6s} {'refV':>6s} {'estV':>6s} "
                  f"{'F1':>7s} {'coverage':>8s} {'precision':>9s}"}


def report(refs, est_path, onset_ms=100.0, cents=50.0, out_json=None):
    est = json.load(open(est_path))
    est_parts = est.get("parts", {})
    names = [p for p in ORDER5 if p in refs or p in est_parts]
    notes = note_metrics(refs, est_parts, onset_ms / 1000.0, names)
    frames = frame_metrics(refs, est, cents, names)
    print(f"reference notes per part: " +
          "  ".join(f"{p} {len(refs.get(p, []))}" for p in names))
    print(f"NOTE LEVEL  same MIDI, onset within +-{onset_ms:.0f} ms")
    print(HEAD["notes"])
    for p in names + ["ALL"]:
        print(f"{p:10s} {fmt(notes[p], 'notes')}")
    if frames is None:
        print("(estimate has no per-frame track: frame level skipped)")
    else:
        print(f"FRAME LEVEL  both voiced, within {cents:.0f} cents "
              f"(coverage = frame recall)")
        print(HEAD["frames"])
        for p in names + ["ALL"]:
            print(f"{p:10s} {fmt(frames[p], 'frames')}")
    if out_json:
        with open(out_json, "w") as f:
            json.dump({"estimate": est_path, "onset_ms": onset_ms,
                       "cents": cents, "notes": notes, "frames": frames},
                      f, indent=1)
    return notes, frames


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("reference")
    ap.add_argument("estimate")
    ap.add_argument("--from-csv", action="store_true")
    ap.add_argument("--onset-ms", type=float, default=100.0)
    ap.add_argument("--cents", type=float, default=50.0)
    ap.add_argument("--json", dest="out_json", default=None)
    a = ap.parse_args(argv)
    report(load_reference(a.reference, a.from_csv), a.estimate,
           a.onset_ms, a.cents, a.out_json)


if __name__ == "__main__":
    main()
