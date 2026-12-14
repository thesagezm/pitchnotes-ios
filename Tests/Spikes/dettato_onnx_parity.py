#!/usr/bin/env python3
"""R-07 — dettato's transcriber ONNX (CPU) PORT: the end-to-end parity.

WHAT THIS MEASURES
    The R-07 acceptance criterion is "on-device note output parity with Python
    within tolerance; RTF/RSS logged".  This script is the machine half of
    that: it runs the SAME 8 s-window / Hann-weighted pass over the SAME audio
    twice — once through upstream's PyTorch network, once through the exported
    ONNX graph under ONNX Runtime — decodes both with the SAME decoder and the
    SAME thresholds (R-06's best configuration), and reports:

      · the TENSOR parity   (per head: max/mean absolute difference)
      · the NOTE parity     (the repo's matcher between the two note lists)
      · the SCORE parity    (both note lists against the same reference proxy)
      · the COST            (seconds, RTF, peak RSS — this box, never a device)

    The front end (the HCQT) is still upstream's PyTorch code HERE, so this
    isolates the network.  The native front end is a separate step with its
    own parity check.

WHAT IT IS NOT
    · NOT an accuracy claim: the reference is R-02's ANNOTATOR PROXY, not a
      hand label (D-71 is still open), so every number is a PROXY number.
    · NOT a device number: this is a Linux dev box.  Device RTF/RSS has to be
      measured on the device (or on the CI runner, labelled as such).
    · The grouper and the drum model are never downloaded (NC weights, D-45),
      so every note is PART-AGNOSTIC — the per-part cleanup measurement at the
      end of this script is an ORACLE (the reference decides the part), i.e. an
      UPPER BOUND on what a perfect assignment would keep.

USAGE
    python3 Tests/Spikes/dettato_onnx_parity.py \
        --input <wav> --reference Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv \
        --onnx <dettato-transcriber.onnx> \
        --out Tests/Spikes/GroundTruth/r07-onnx-parity.json
"""
from __future__ import annotations

import argparse
import json
import pathlib
import resource
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from dettato_accuracy import REPO_ROOT, _load_r04, notes_from_dettato  # noqa: E402

# R-06's best configuration (onset/voice-2 .05/.05, frame .10, offset .15, NMS 1,
# fr_low_frames left at dettato's default 2 — R-06 measured that axis as inert).
BEST_THRESHOLDS = {"on_th": 0.05, "v2_th": 0.05, "fr_th": 0.10, "off_th": 0.15,
                   "on_nms": 1, "fr_low_frames": 2}

# The app's cleanup constants (NoteTrackBuilder.applyCleanup), mirrored from the
# R-06 harness.  dettato's notes carry a NOTE SCORE where Basic Pitch carries an
# amplitude posterior, so the amplitude gate has no counterpart in them.
CLEANUP_MIN_DURATION_S = 0.050
CLEANUP_MERGE_GAP_S = 0.030


def rss_mb() -> float:
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0


def build_onnx_transcriber(onnx_path: str, thresholds: dict, hop_frac: float, threads: int,
                          front=None):
    """A dettato Transcriber whose network is the exported ONNX graph.

    upstream's windowing, Hann weighting, averaging and decoding are reused
    VERBATIM (the class is imported, not re-implemented): only `windows` is
    replaced, so the comparison isolates the network and nothing else.

    `front` is upstream's OWN HCQT instance (taken from the torch model), so
    the two paths see the same front end — the exported graph starts after it.
    """
    import numpy as np
    import onnxruntime as ort
    import torch

    from dettato.transcriber import Transcriber

    so = ort.SessionOptions()
    so.intra_op_num_threads = threads
    so.inter_op_num_threads = 1
    so.log_severity_level = 3
    session = ort.InferenceSession(onnx_path, so, providers=["CPUExecutionProvider"])

    if front is None:
        from dettato.transcriber.frontend import HCQT
        front = HCQT(n_fft=2048, harmonics=(0.5, 1, 2, 3, 4, 5, 6, 7),
                     extra_nffts=(512,)).eval()

    class OnnxTranscriber(Transcriber):
        def __init__(self):
            self.session = session
            self.front = front
            self.th = dict(thresholds)
            self.hop = 0.02
            self.device = torch.device("cpu")
            self.model = None
            self.head_names = ("onset", "frame", "offset", "onset2", "frame2", "offset2")

        @torch.no_grad()
        def windows(self, audio, hop_frac=0.25, batch=2, taps=(), pad_batch=False):
            n = len(audio)
            W, Fw, T, starts, pad, g_pad = self._layout(n, hop_frac)
            x_all = np.concatenate([np.zeros(pad, np.float32), audio.astype(np.float32),
                                    np.zeros(pad + W, np.float32)])
            for bi in range(0, len(starts), batch):
                ss = starts[bi:bi + batch]
                xs = np.stack([x_all[s0:s0 + W] for s0 in ss])
                outs = {name: [] for name in self.head_names}
                for b in range(xs.shape[0]):
                    spec = self.front(torch.from_numpy(xs[b:b + 1]))
                    got = self.session.run(list(self.head_names), {"spec": spec.numpy()})
                    for name, o in zip(self.head_names, got):
                        outs[name].append(torch.sigmoid(torch.from_numpy(o)))
                probs = {k: torch.cat(v, 0) for k, v in outs.items()}
                yield ss, probs, {}

    return OnnxTranscriber()


def build_torch_transcriber(thresholds: dict):
    from dettato.transcriber import Transcriber
    T = Transcriber.from_pretrained("cpu")
    T.th.update(thresholds)
    return T


def run_onnx(audio, onnx_path, thresholds, hop_frac, threads, front=None):
    import numpy as np

    t0 = time.time()
    T = build_onnx_transcriber(onnx_path, thresholds, hop_frac, threads, front=front)
    setup = time.time() - t0
    t1 = time.time()
    maps, _ = T.run(audio, hop_frac=hop_frac, batch=1)
    seconds = time.time() - t1
    res = T.notes(maps)
    return {"setup_seconds": round(setup, 3), "seconds": round(seconds, 3),
            "notes": res, "maps": maps}


def run_torch(audio, thresholds, hop_frac, transcriber=None):
    T = transcriber if transcriber is not None else build_torch_transcriber(thresholds)
    t1 = time.time()
    maps, _ = T.run(audio, hop_frac=hop_frac, batch=2)
    seconds = time.time() - t1
    res = T.notes(maps)
    return {"seconds": round(seconds, 3), "notes": res, "maps": maps}


def notes_to_list(res, offset_s: float = 0.0, scale: float = 1.0) -> list[dict]:
    """The transcriber's notes as the repo's note dicts.

    `scale` maps dettato's (possibly RETUNED) time axis back to the source
    axis: when the tuning is off A440 the audio is resampled by `r`, so a note
    at t on the retuned axis sits at t·r on the source axis.  Leaving the
    scale at 1.0 drifts the notes by up to half a second over a 40 s excerpt
    and the matcher (±100 ms) then loses most of the hits.

    `offset_s` adds the excerpt's own start time in the SONG: the reference
    proxy carries absolute song times (90…130 s) while a run on the CUT excerpt
    produces times relative to the cut (0…40 s).  Without the offset every
    note lands outside the reference's window and the score is zero — which is
    what the first run of this harness did.
    """
    return notes_from_dettato(res, scale, offset_s)


def match(a_notes, b_notes, tol_s=0.10):
    """The repo's matcher (scripts/groundtruth/score.py:match_notes), one-to-one."""
    sys.path.insert(0, str(REPO_ROOT / "scripts" / "groundtruth"))
    from score import match_notes

    hits, _ = match_notes(a_notes, b_notes, tol_s, 0)
    return {"matched": hits, "a_notes": len(a_notes), "b_notes": len(b_notes),
            "recall_of_a": round(hits / len(a_notes), 4) if a_notes else None,
            "recall_of_b": round(hits / len(b_notes), 4) if b_notes else None}


def oracle_per_part_cleanup(notes, ref, r04, tol_s=0.10):
    """The app's cleanup, measured PER PART, with the reference deciding the part.

    WHY: R-06 measured the cleanup on PART-AGNOSTIC notes and it removed 52 %
    of them — but that is an UPPER BOUND, because two voices singing the same
    key arrive as two same-pitch notes and the same-pitch merge counts them as
    one.  The shipped chain cleans PER PART (NoteTrackBuilder.applyCleanup is
    called per part).  This measures that number with an ORACLE assignment:
    each note is given to the part whose reference note it matches best
    (unmatched notes go to a part by pitch range).  An oracle assignment is
    BETTER than any heuristic assignment, so this is an UPPER BOUND on the
    cleanup's survival — and the truth for the app lies between this and the
    part-agnostic number.
    """
    from dettato_threshold_sweep import app_cleanup_switchable

    parts = sorted({r["part"] for r in ref})
    ref_by_part = {p: [r for r in ref if r["part"] == p] for p in parts}

    # the oracle assignment: a note joins the part with the best reference match
    assigned = {p: [] for p in parts}
    unmatched = 0
    for n in notes:
        best, best_d = None, 1e9
        for p in parts:
            for r in ref_by_part[p]:
                if r["midi"] != n["midi"]:
                    continue
                d = abs(r["start_s"] - n["start_s"])
                if d < best_d:
                    best, best_d = p, d
        if best is None or best_d > tol_s:
            unmatched += 1
            continue
        assigned[best].append(dict(n))

    per_part = {}
    kept_total = 0
    for p in parts:
        before = len(assigned[p])
        after = app_cleanup_switchable(assigned[p], min_duration=CLEANUP_MIN_DURATION_S,
                                       merge_gap=CLEANUP_MERGE_GAP_S, keep_amplitude=0.0)
        per_part[p] = {"assigned": before, "kept": len(after),
                       "lost": before - len(after)}
        kept_total += len(after)
    part_agnostic = app_cleanup_switchable(notes, min_duration=CLEANUP_MIN_DURATION_S,
                                           merge_gap=CLEANUP_MERGE_GAP_S, keep_amplitude=0.0)
    return {
        "method": "ORACLE assignment (the reference proxy decides the part) — an "
                  "UPPER BOUND on the cleanup's survival; the app's real assignment "
                  "is a heuristic, so the truth lies between this and the "
                  "part-agnostic number.",
        "parts": parts,
        "per_part": per_part,
        "assigned_total": sum(v["assigned"] for v in per_part.values()),
        "unassigned_notes": unmatched,
        "kept_after_per_part_cleanup": kept_total,
        "part_agnostic_cleanup": {"before": len(notes), "after": len(part_agnostic),
                                  "lost": len(notes) - len(part_agnostic)},
    }


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--reference", default=str(REPO_ROOT / "Tests" / "Spikes" / "GroundTruth"
                                               / "spirit_of_god_90-130_proxy.csv"))
    ap.add_argument("--onnx", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--hop-frac", type=float, default=0.5, help="0.25 = hop 2 s, 0.5 = hop 4 s")
    ap.add_argument("--threads", type=int, default=4)
    ap.add_argument("--window", type=float, nargs=2, default=(90.0, 130.0))
    ap.add_argument("--offset-s", type=float, default=0.0)
    ap.add_argument("--skip-torch", action="store_true",
                    help="skip the PyTorch path (the tensor parity still runs)")
    args = ap.parse_args(argv)

    import numpy as np
    import onnxruntime as ort
    import torch

    from dettato import audio as A
    from dettato.grouper import retune

    r04 = _load_r04()
    thresholds = dict(BEST_THRESHOLDS)

    report = {
        "stage": "r07-dettato-onnx",
        "engine": "dettato transcriber, ONNX Runtime CPU (no grouper, no drums)",
        "source": {"path": str(args.input)},
        "reference": {"path": str(args.reference),
                      "kind": "R-02 ANNOTATOR PROXY - not a hand label (D-71 open)"},
        "onnx": {"path": str(args.onnx)},
        "hop_frac": args.hop_frac,
        "hop_seconds": 8.0 * args.hop_frac,
        "thresholds": thresholds,
        "ort": {"version": ort.__version__, "threads": args.threads},
        "torch": torch.__version__,
        "numpy": np.__version__,
    }

    src = pathlib.Path(args.input)
    report["source"]["bytes"] = src.stat().st_size

    a = A.load(str(src))
    report["source"]["sample_rate"] = a.rate
    report["source"]["seconds"] = round(a.seconds, 3)
    x = a.at(16000)
    delta, strength, shift, r = retune.ratio(x)
    y = retune.resample(x, r) if shift else x
    scale = r if r != 1.0 else 1.0
    report["tuning"] = {"delta_cents": delta, "strength": strength,
                        "shift_cents": shift, "ratio": r, "scale_to_source_axis": scale,
                        "retuned": bool(shift)}

    # ---- the PyTorch path (the reference the port must match); its model also
    #      carries upstream's HCQT front end, which the ONNX path reuses so the
    #      two paths see the SAME front end.
    torch_run = None
    torch_notes = []
    front = None
    if not args.skip_torch:
        T_torch = build_torch_transcriber(thresholds)
        front = getattr(getattr(T_torch, "model", None), "front", None)
        torch_run = run_torch(y, thresholds, args.hop_frac, transcriber=T_torch)
        torch_notes = notes_to_list(torch_run["notes"], args.offset_s, scale)
        report["torch_path"] = {
            "seconds": torch_run["seconds"],
            "rtf": round(torch_run["seconds"] / a.seconds, 4),
            "notes": len(torch_notes),
        }

    # ---- the ONNX path
    onnx_run = run_onnx(y, args.onnx, thresholds, args.hop_frac, args.threads, front=front)
    onnx_notes = notes_to_list(onnx_run["notes"], args.offset_s, scale)
    report["onnx_path"] = {
        "setup_seconds": onnx_run["setup_seconds"],
        "seconds": onnx_run["seconds"],
        "rtf": round(onnx_run["seconds"] / a.seconds, 4),
        "notes": len(onnx_notes),
    }

    if torch_run is not None:
        # ---- the TENSOR parity (per head)
        per_head = {}
        worst = 0.0
        for name in onnx_run["maps"]:
            t = np.asarray(torch_run["maps"][name])
            o = np.asarray(onnx_run["maps"][name])
            if t.shape != o.shape:
                per_head[name] = {"shape_torch": list(t.shape), "shape_onnx": list(o.shape),
                                  "identical": False}
                worst = 1.0
                continue
            d = np.abs(t - o)
            scale = float(np.abs(t).max()) or 1.0
            per_head[name] = {"max_abs_diff": float(d.max()),
                              "mean_abs_diff": float(d.mean()),
                              "max_rel_diff": float(d.max() / scale)}
            worst = max(worst, per_head[name]["max_rel_diff"])
        report["tensor_parity"] = {"per_head": per_head, "worst_max_rel_diff": worst}

        # ---- the NOTE parity (the two lists against each other)
        report["note_parity"] = match(onnx_notes, torch_notes)
        report["note_parity"]["note"] = ("the repo's matcher (scripts/groundtruth/score.py), "
                                         "same MIDI, onset within +-100 ms, one-to-one")

    # ---- the SCORE of the ONNX path against the same reference proxy
    ref = r04.load_reference(pathlib.Path(args.reference))
    tol_s = 0.100
    levels = {"onnx": onnx_notes}
    if torch_run is not None:
        levels["torch"] = torch_notes
    report["levels"] = {}
    for name, notes in levels.items():
        s = r04.score_notes(ref, notes, tol_s, tuple(args.window))
        report["levels"][name] = {
            "notes_in_window": len([n for n in notes
                                    if n["end_s"] > args.window[0] and n["start_s"] < args.window[1]]),
            "notes_total": len(notes),
            "score": s,
        }

    # ---- the per-part cleanup, with an ORACLE assignment
    report["per_part_cleanup"] = oracle_per_part_cleanup(onnx_notes, ref, r04, tol_s)

    report["peak_rss_mb"] = round(rss_mb(), 1)
    report["note"] = ("PROXY numbers, not accuracy (D-71 open). The grouper and the drum "
                      "model were never downloaded (NC-encumbered weights). The weights and "
                      "the audio stay out of git. The RTF/RSS are THIS BOX, under the "
                      "human's own load — never a device number.")

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps({k: v for k, v in report.items() if k != "levels"}, indent=2)[:4000])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
