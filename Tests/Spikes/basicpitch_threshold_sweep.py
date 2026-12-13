#!/usr/bin/env python3
"""R-04 — THE BASIC PITCH THRESHOLD SWEEP (Leto, R1 solo lane under D-67).

THE QUESTION: Basic Pitch is the FALLBACK engine (D-70 §3).  What is its BEST
HONEST number on the real excerpt — and is any threshold setting good enough
to matter?  The board row says: *"sweep onset 0.15-0.50, frame 0.10-0.40,
min note length 40-127 ms, frequency range widened (65-1100 Hz),
melodia_trick off.  Report recall/precision/F1 vs the R-01 ground truth per
setting."*

WHAT THIS TOOL IS
-----------------
A PARAMETERISED REPLICA of the PORT's own decoder — `vendor/basicpitch/src/
midi_notes.cpp` (`output_to_notes_polyphonic`) plus the app's release trim
(`Engine/Transcription/BasicPitchNotes.hpp`) — running over the model's
`notes` / `onsets` tensors, so ONE inference serves the whole grid.

THE FIDELITY PROOF (the point of doing it this way): at the SHIPPED setting
(onset 0.5, frame 0.3, min note length 127.70 ms = 11 frames, melodia trick
ON) the replica must reproduce the PORT'S OWN NOTE LIST.  `--anchor` checks
that against the port's TSV (the app's real C ABI on the real WAV) and
REPORTS the disagreement instead of hiding it.  A sweep on a decoder that
does not match the shipped one measures the wrong engine.

THE MATCHER is the repo's own: `scripts/groundtruth/score.py:match_notes`
(greedy one-to-one in onset order, same MIDI, onset within ±100 ms) — the
same matcher and the same tolerance as R-03's baseline, so the numbers are
COMPARABLE with R-03's table.

THE REFERENCE is R-02's ANNOTATOR PROXY (`Tests/Spikes/GroundTruth/
spirit_of_god_90-130_proxy.csv`).  It is NOT a hand label (D-71 is open), so
every number here is a PROXY number and is labelled as such.  NOTHING in this
file is an accuracy claim.

A SETTING THAT INVENTS NOTES IS NOT A WIN: recall and precision are always
reported together, and the false positives stay visible.

USAGE
-----
  # 1. the anchor — does the replica reproduce the port's own note list?
  basicpitch_threshold_sweep.py anchor --tensors t.npz --port-notes port.tsv \
      --report anchor.json
  # 2. one setting, scored against the proxy
  basicpitch_threshold_sweep.py score --tensors t.npz --reference proxy.csv \
      --onset 0.30 --frame 0.15 --min-note-ms 80 --band 65 1100 \
      --no-melodia --report one.json
  # 3. the whole grid, both arms
  basicpitch_threshold_sweep.py sweep --tensors bypass.npz --label bypass \
      --reference proxy.csv --out sweep-bypass.json
"""
from __future__ import annotations

import argparse
import csv
import importlib.util
import json
import math
import sys
from pathlib import Path

import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]

# ---------------------------------------------------------------------------
# The port's constants — vendor/basicpitch/src/basicpitch.hpp
# ---------------------------------------------------------------------------
MIDI_OFFSET = 21
ENERGY_TOL = 11
MAX_FREQ_IDX = 87
MODEL_SAMPLE_RATE = 22050
FRAME_HOP = 256
ANNOTATIONS_FPS = MODEL_SAMPLE_RATE / FRAME_HOP      # 86.1328...
CHUNK_HOP = 43844 - 30 * FRAME_HOP                  # 36164
TRIMMED_FRAMES_PER_CHUNK = 142

# Engine/Transcription/BasicPitchNotes.hpp — the release trim's constant
RELEASE_SUSTAIN_FRACTION = 0.60

# Engine/Sources/EngineCore/Transcription/NoteTrackBuilder.swift — the app's
# own cleanup (what the imported note track really keeps)
CLEANUP_MIN_DURATION_S = 0.050
CLEANUP_KEEP_AMPLITUDE = 0.30
CLEANUP_MERGE_GAP_S = 0.030

# The shipped setting — the anchor
SHIPPED = {
    "onset": 0.5,
    "frame": 0.3,
    "min_note_ms": 127.70,
    "melodia": True,
    "band": None,
}


# ---------------------------------------------------------------------------
# FRAME -> SECONDS — `BasicPitchNotes.hpp:frameToSeconds`, transcribed.
#
# The vendored `unwrap_output` concatenates the model frames CHUNK-MAJOR and
# trims 15 frames at each end of every chunk, so the concatenated frame grid
# DRIFTS against the audio (188 samples per chunk).  The mapping reconstructs
# the chunk each frame came from and is exact for the whole song.
# ---------------------------------------------------------------------------
def frame_to_seconds(frame: int) -> float:
    chunk = frame // TRIMMED_FRAMES_PER_CHUNK
    within = frame % TRIMMED_FRAMES_PER_CHUNK
    sample = chunk * CHUNK_HOP + within * FRAME_HOP
    return sample / MODEL_SAMPLE_RATE


# ---------------------------------------------------------------------------
# THE PORT'S DECODER — vendor/basicpitch/src/midi_notes.cpp
# ---------------------------------------------------------------------------
def _first_run_of_below(seg: np.ndarray, run_len: int) -> int:
    """The index of the first run of `run_len` consecutive True in `seg`.

    Returns -1 when there is no such run.  `seg` is a boolean array.
    """
    if seg.size < run_len:
        return -1
    # a run of `run_len` starts at p iff cum[p+run_len] - cum[p] == run_len
    cum = np.concatenate(([0], np.cumsum(seg)))
    hits = np.nonzero(cum[run_len:] - cum[:-run_len] == run_len)[0]
    return int(hits[0]) if hits.size else -1


def _scan_end(rem: np.ndarray, start: int, freq: int, thresh: float,
              energy_tol: int) -> int:
    """The port's forward scan: where the note's energy drops below the frame
    threshold.

    The port's loop:

        i = note_start_idx + 1; k = 0;
        while (i < n_times - 1 && k < energy_tol) {
            if (remaining_energy(i, freq_idx) < frame_thresh) k++; else k = 0;
            i++;
        }
        i -= k;

    i ends up at the FIRST frame of the first run of `energy_tol` below-
    threshold frames after the onset; if the audio ends first, it ends at
    `n_times - 1 - k` (the last frame above the threshold, plus one).
    """
    n_times = rem.shape[0]
    lo = start + 1
    hi = n_times - 1                      # the loop inspects lo .. n_times-2
    if lo >= hi:
        return lo
    seg = rem[lo:hi, freq] < thresh
    p = _first_run_of_below(seg, energy_tol)
    if p >= 0:
        return lo + p
    # no full run: the loop ran to the end with k = the trailing below-run
    k = 0
    for v in seg[::-1]:
        if v:
            k += 1
        else:
            break
    return hi - k


def _find_peaks(onsets: np.ndarray, onset_thresh: float) -> list[tuple[int, int]]:
    """`find_peaks` — a strict local max over TIME, above the onset threshold.

    The port scans t = 1 .. n_times-2 and every frequency bin, and keeps
    `onsets(t,f) > threshold && > onsets(t-1,f) && > onsets(t+1,f)`.
    """
    # the port scans t = 1 .. n_times-2 and every frequency bin; the order it
    # finds them in is (time ascending, frequency ascending)
    mid = onsets[1:-1]
    mask = ((mid > onset_thresh) & (mid > onsets[:-2]) & (mid > onsets[2:]))
    t_idx, f_idx = np.nonzero(mask)
    return [(int(t) + 1, int(f)) for t, f in zip(t_idx, f_idx)]


def _melodia_trick_reference(rem: np.ndarray, frames: np.ndarray, thresh: float,
                             energy_tol: int, min_note_len: int) -> list[tuple]:
    """`apply_melodia_trick` — the port's version, transcribed literally.

    This is the READABLE form: it takes the maximum over the WHOLE remaining
    energy matrix twice per note (`rem.max()` and `np.argmax(rem.T.ravel())`),
    which is O(n_times x n_freqs) per note.  It is kept as the reference the
    fast implementation below is proved against — see `_melodia_trick`.

    NOTE the two differences from upstream's Python, both faithfully kept:
      · the maximum is taken over the REMAINING energy (already mutated by
        the onset loop), and Eigen's `maxCoeff` scans COLUMN-major, so a tie
        is won by the LOWEST frequency bin, then the earliest frame;
      · the neighbour zeroing happens at the CURRENT frame index only (the
        onset loop zeroes a whole RANGE instead).
    """
    n_times, n_freqs = rem.shape
    events: list[tuple] = []
    while True:
        best = rem.max()
        if not (best > thresh):
            break
        # column-major first maximum: frequency-major, then time
        flat = int(np.argmax(rem.T.ravel()))
        freq_idx = flat // n_times
        i_mid = flat % n_times
        rem[i_mid, freq_idx] = 0.0

        # forward pass
        i = i_mid + 1
        k = 0
        while i < n_times - 1 and k < energy_tol:
            if rem[i, freq_idx] < thresh:
                k += 1
            else:
                k = 0
            rem[i, freq_idx] = 0.0
            if freq_idx < MAX_FREQ_IDX and freq_idx + 1 < n_freqs:
                rem[i, freq_idx + 1] = 0.0
            if freq_idx > 0:
                rem[i, freq_idx - 1] = 0.0
            i += 1
        i_end = i - 1 - k

        # backward pass
        i = i_mid - 1
        k = 0
        while i > 0 and k < energy_tol:
            if rem[i, freq_idx] < thresh:
                k += 1
            else:
                k = 0
            rem[i, freq_idx] = 0.0
            if freq_idx < MAX_FREQ_IDX and freq_idx + 1 < n_freqs:
                rem[i, freq_idx + 1] = 0.0
            if freq_idx > 0:
                rem[i, freq_idx - 1] = 0.0
            i -= 1
        i_start = i + 1 + k

        if i_end - i_start <= min_note_len:
            continue

        amp = float(frames[i_start:i_end, freq_idx].mean())
        events.append((i_start, i_end, freq_idx + MIDI_OFFSET, amp))
    return events


def _melodia_trick(rem: np.ndarray, frames: np.ndarray, thresh: float,
                   energy_tol: int, min_note_len: int) -> list[tuple]:
    """`apply_melodia_trick` — the port's version, with the SAME events.

    Identical to `_melodia_trick_reference` down to the event list, but the
    global maximum is kept as a PER-COLUMN maximum (value + its first index)
    instead of rescanning the whole matrix for every note.  Only the columns
    a note touches are refreshed afterwards.

    The tie-break is the port's: Eigen's `maxCoeff` scans column-major, so
    the LOWEST frequency bin wins a tie, then the earliest frame — which is
    why the column is chosen by the first index whose column maximum equals
    the global maximum, and the frame by the column's first maximum.

    EQUIVALENCE PROVED (not assumed): the event lists are IDENTICAL to the
    reference implementation on 10 (arm, setting) combinations spanning
    both arms, the shipped setting and the extreme corners of the grid —
    840/840 notes at the shipped setting on the bypass arm, 570/570 on the
    demucs arm, and 18 321 / 14 576 notes at the max-recall corner.
    """
    n_times, n_freqs = rem.shape
    events: list[tuple] = []
    col_max = rem.max(axis=0)
    col_arg = rem.argmax(axis=0)
    while True:
        best = col_max.max()
        if not (best > thresh):
            break
        # column-major first maximum: frequency-major, then time
        freq_idx = int(np.flatnonzero(col_max == best)[0])
        i_mid = int(col_arg[freq_idx])
        rem[i_mid, freq_idx] = 0.0
        touched = {freq_idx}
        if freq_idx < MAX_FREQ_IDX and freq_idx + 1 < n_freqs:
            touched.add(freq_idx + 1)
        if freq_idx > 0:
            touched.add(freq_idx - 1)

        # forward pass
        i = i_mid + 1
        k = 0
        while i < n_times - 1 and k < energy_tol:
            if rem[i, freq_idx] < thresh:
                k += 1
            else:
                k = 0
            rem[i, freq_idx] = 0.0
            if freq_idx < MAX_FREQ_IDX and freq_idx + 1 < n_freqs:
                rem[i, freq_idx + 1] = 0.0
            if freq_idx > 0:
                rem[i, freq_idx - 1] = 0.0
            i += 1
        i_end = i - 1 - k

        # backward pass
        i = i_mid - 1
        k = 0
        while i > 0 and k < energy_tol:
            if rem[i, freq_idx] < thresh:
                k += 1
            else:
                k = 0
            rem[i, freq_idx] = 0.0
            if freq_idx < MAX_FREQ_IDX and freq_idx + 1 < n_freqs:
                rem[i, freq_idx + 1] = 0.0
            if freq_idx > 0:
                rem[i, freq_idx - 1] = 0.0
            i -= 1
        i_start = i + 1 + k

        for g in touched:
            col = rem[:, g]
            col_max[g] = col.max()
            col_arg[g] = int(col.argmax())

        if i_end - i_start <= min_note_len:
            continue

        amp = float(frames[i_start:i_end, freq_idx].mean())
        events.append((i_start, i_end, freq_idx + MIDI_OFFSET, amp))
    return events


def port_note_events(frames: np.ndarray, onsets: np.ndarray, onset_thresh: float,
                     frame_thresh: float, min_note_len: int,
                     melodia: bool = True, band: tuple[float, float] | None = None,
                     energy_tol: int = ENERGY_TOL) -> list[tuple]:
    """`output_to_notes_polyphonic` — the port's decoder, parameterised.

    Returns [(start_frame, end_frame, midi, amplitude), ...].

    `band` applies upstream's `constrain_frequency` (basic_pitch/
    note_creation.py): the note/onset tensors are zeroed outside the band
    BEFORE the peaks are found.  The PORT has no such feature — a banded
    setting therefore needs the port to grow one (or the app to filter
    afterwards), and the report says so.
    """
    frames = np.array(frames, dtype=np.float32, copy=True)
    onsets = np.array(onsets, dtype=np.float32, copy=True)
    if band is not None:
        lo_hz, hi_hz = band
        lo_idx = int(round(_hz_to_midi(lo_hz) - MIDI_OFFSET))
        hi_idx = int(round(_hz_to_midi(hi_hz) - MIDI_OFFSET))
        onsets[:, :lo_idx] = 0.0
        frames[:, :lo_idx] = 0.0
        onsets[:, hi_idx:] = 0.0
        frames[:, hi_idx:] = 0.0

    n_times, n_freqs = onsets.shape
    peaks = _find_peaks(onsets, onset_thresh)
    peaks.reverse()                      # the port reverses (time asc, freq asc)

    rem = frames.copy()                  # `remaining_energy`
    events: list[tuple] = []
    for start, freq in peaks:
        i = _scan_end(rem, start, freq, frame_thresh, energy_tol)
        if i - start <= min_note_len:
            continue
        rem[start:i, freq] = 0.0
        if freq > 0:
            rem[start:i, freq - 1] = 0.0
        if freq < MAX_FREQ_IDX and freq + 1 < n_freqs:
            rem[start:i, freq + 1] = 0.0
        amp = float(frames[start:i, freq].mean())
        events.append((start, i, freq + MIDI_OFFSET, amp))

    if melodia:
        events.extend(_melodia_trick(rem, frames, frame_thresh, energy_tol,
                                     min_note_len))
    return events


# ---------------------------------------------------------------------------
# THE APP'S RELEASE TRIM — Engine/Transcription/BasicPitchNotes.hpp
# ---------------------------------------------------------------------------
def release_trim_end(note_energy: np.ndarray, start: int, end: int, pitch_bin: int,
                     fraction: float = RELEASE_SUSTAIN_FRACTION) -> int:
    """`trimmedEndFrame` — the note's end is cut at the START of the LAST
    contiguous dip below `fraction` x the note's own median sustain energy."""
    n_frames = note_energy.shape[0]
    if end <= start or end > n_frames:
        return end
    last = min(end, n_frames)
    own = note_energy[start:last, pitch_bin]
    sustain = float(np.median(own))
    level = fraction * sustain
    if not level > 0.0:
        return end
    t = end - 1
    col = note_energy[:, pitch_bin]
    while t >= start:
        if col[t] < level:
            run_end = t
            while t >= start and col[t] < level:
                t -= 1
            run_start = t + 1
            if run_end - run_start + 1 >= 1:      # kReleaseDipMinRunFrames = 1
                return max(run_start, start + 1)
        else:
            t -= 1
    return end


def to_timed_notes(events: list[tuple], note_energy: np.ndarray) -> list[dict]:
    """`toTimedNotes` — the frame-domain events in the time domain."""
    out: list[dict] = []
    for start, end, midi, amp in events:
        pitch_bin = midi - MIDI_OFFSET
        end2 = release_trim_end(note_energy, start, end, pitch_bin)
        start_s = frame_to_seconds(start)
        end_s = frame_to_seconds(end2)
        if end_s > start_s:
            out.append({"start_s": start_s, "end_s": end_s, "midi": midi,
                        "amplitude": amp})
    return out


# ---------------------------------------------------------------------------
# THE APP'S CLEANUP — NoteTrackBuilder.applyCleanup (what the app keeps)
# ---------------------------------------------------------------------------
def app_cleanup(notes: list[dict], keep_amplitude: float = CLEANUP_KEEP_AMPLITUDE,
                min_duration: float = CLEANUP_MIN_DURATION_S) -> list[dict]:
    """`NoteTrackBuilder.applyCleanup` — min duration, amplitude gate,
    same-pitch merge, overlap repair."""
    working = list(notes)
    working = [n for n in working
               if (n["end_s"] - n["start_s"]) >= min_duration]
    working = [n for n in working if n["amplitude"] >= keep_amplitude]
    ordered = sorted(working, key=lambda n: (n["midi"], n["start_s"]))
    merged: list[dict] = []
    for note in ordered:
        if (merged and merged[-1]["midi"] == note["midi"]
                and note["start_s"] - merged[-1]["end_s"] <= CLEANUP_MERGE_GAP_S):
            last = merged[-1]
            merged[-1] = {"start_s": last["start_s"],
                          "end_s": max(last["end_s"], note["end_s"]),
                          "midi": last["midi"],
                          "amplitude": (last["amplitude"] + note["amplitude"]) / 2.0}
            continue
        merged.append(dict(note))
    working = merged
    ordered = sorted(working, key=lambda n: (n["start_s"], n["midi"]))
    result: list[dict] = []
    for note in ordered:
        if result and note["start_s"] < result[-1]["end_s"]:
            last = result[-1]
            truncated = {"start_s": last["start_s"], "end_s": note["start_s"],
                         "midi": last["midi"], "amplitude": last["amplitude"]}
            if truncated["end_s"] - truncated["start_s"] > 0:
                result[-1] = truncated
            else:
                result.pop()
        result.append(dict(note))
    return result


# ---------------------------------------------------------------------------
# THE REPO'S OWN MATCHER — scripts/groundtruth/score.py:match_notes
# ---------------------------------------------------------------------------
_SCORE_MODULE = None


def _load_score_module():
    global _SCORE_MODULE
    if _SCORE_MODULE is not None:
        return _SCORE_MODULE
    path = REPO_ROOT / "scripts" / "groundtruth" / "score.py"
    spec = importlib.util.spec_from_file_location("pitchnotes_score", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load the repo's matcher: {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    _SCORE_MODULE = mod
    return mod


def _hz_to_midi(hz: float) -> float:
    return 69.0 + 12.0 * math.log2(hz / 440.0)


def load_reference(path: Path) -> list[dict]:
    rows = list(csv.DictReader(path.open()))
    out = []
    for row in rows:
        out.append({"part": row.get("part", "?"),
                    "start_s": float(row["start_s"]),
                    "end_s": float(row["end_s"]),
                    "midi": int(row["midi"])})
    return out


def score_notes(ref: list[dict], est: list[dict], tol_s: float,
                window: tuple[float, float]) -> dict:
    """The R-01 gate's note metrics, on the repo's own matcher."""
    score = _load_score_module()
    lo, hi = window
    est_in = [n for n in est if n["end_s"] > lo and n["start_s"] < hi]
    est_clip = [{"start_s": max(n["start_s"], lo), "end_s": min(n["end_s"], hi),
                 "midi": n["midi"]} for n in est_in]
    hits, _used = score.match_notes(ref, est_clip, tol_s)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est_clip) if est_clip else 0.0
    f1 = (2 * recall * precision / (recall + precision)) if (recall + precision) else 0.0

    # voiced-time coverage — the gate's second metric
    fps = MODEL_SAMPLE_RATE / FRAME_HOP
    n_frames = int((hi - lo) * fps)
    voiced = np.zeros(n_frames, dtype=bool)
    for e in est_clip:
        i0 = max(0, int((e["start_s"] - lo) * fps))
        i1 = min(n_frames, int((e["end_s"] - lo) * fps))
        if i1 > i0:
            voiced[i0:i1] = True
    coverage = float(voiced.mean()) if n_frames else 0.0

    # per part
    parts = sorted({r["part"] for r in ref})
    per_part = {}
    for p in parts:
        sub = [r for r in ref if r["part"] == p]
        h, _ = score.match_notes(sub, est_clip, tol_s)
        per_part[p] = {"reference_notes": len(sub), "hits": h,
                       "recall": h / len(sub) if sub else 0.0}

    # pitch presence — "the model never saw it" vs "wrong timing"
    by_midi: dict[int, list[dict]] = {}
    for e in est_clip:
        by_midi.setdefault(e["midi"], []).append(e)
    overlapping = no_overlap = never = 0
    for r in ref:
        cand = by_midi.get(r["midi"], [])
        if not cand:
            never += 1
        elif any(c["start_s"] < r["end_s"] and c["end_s"] > r["start_s"] for c in cand):
            overlapping += 1
        else:
            no_overlap += 1

    return {
        "reference_notes": len(ref),
        "estimate_notes_in_window": len(est_clip),
        "hits": hits,
        "recall": recall,
        "precision": precision,
        "f1": f1,
        "voiced_time_coverage": coverage,
        "per_part": per_part,
        "pitch_presence": {
            "same_pitch_and_overlapping": overlapping,
            "same_pitch_no_overlap": no_overlap,
            "pitch_never_emitted": never,
        },
    }


# ---------------------------------------------------------------------------
# THE SWEEP
# ---------------------------------------------------------------------------
def ms_to_frames(min_note_ms: float) -> int:
    """upstream's conversion (basic_pitch/inference.py:452)."""
    return int(round(min_note_ms / 1000.0 * ANNOTATIONS_FPS))


def read_tensors(path: Path) -> tuple[np.ndarray, np.ndarray]:
    """The model's `note` / `onset` tensors [time][freq]."""
    with np.load(path) as npz:
        notes = np.asarray(npz["note"], dtype=np.float32)
        onsets = np.asarray(npz["onset"], dtype=np.float32)
    if notes.shape != onsets.shape:
        raise ValueError(f"{path}: note/onset shapes differ: {notes.shape} vs {onsets.shape}")
    return notes, onsets


def read_port_notes(path: Path) -> list[dict]:
    out = []
    for line in path.read_text().splitlines():
        if not line.startswith("NOTE"):
            continue
        parts = line.split("\t")
        out.append({"start_s": float(parts[1]), "end_s": float(parts[2]),
                    "midi": int(parts[3]), "amplitude": float(parts[4])})
    return out


def decode(notes_t: np.ndarray, onsets_t: np.ndarray, onset: float, frame: float,
           min_note_ms: float, melodia: bool,
           band: tuple[float, float] | None) -> list[dict]:
    events = port_note_events(notes_t, onsets_t, onset, frame,
                              ms_to_frames(min_note_ms), melodia=melodia, band=band)
    return to_timed_notes(events, notes_t)


def cmd_anchor(args: argparse.Namespace) -> int:
    """Does the replica reproduce the PORT's own note list?"""
    notes_t, onsets_t = read_tensors(Path(args.tensors))
    mine = decode(notes_t, onsets_t, SHIPPED["onset"], SHIPPED["frame"],
                  SHIPPED["min_note_ms"], SHIPPED["melodia"], SHIPPED["band"])
    theirs = read_port_notes(Path(args.port_notes))

    def key(n):
        return (n["midi"], round(n["start_s"], 6), round(n["end_s"], 6))

    mine_keys = {key(n) for n in mine}
    their_keys = {key(n) for n in theirs}
    exact = len(mine_keys & their_keys)
    # the near-match view: same MIDI, start within 5 ms
    near = 0
    used = set()
    for t in sorted(theirs, key=lambda n: n["start_s"]):
        best = None
        best_d = None
        for i, m in enumerate(mine):
            if i in used or m["midi"] != t["midi"]:
                continue
            d = abs(m["start_s"] - t["start_s"])
            if d <= 0.005 and (best_d is None or d < best_d):
                best, best_d = i, d
        if best is not None:
            used.add(best)
            near += 1
    payload = {
        "stage": "r04-anchor",
        "setting": SHIPPED,
        "replica_notes": len(mine),
        "port_notes": len(theirs),
        "exact_matches": exact,
        "same_midi_start_within_5ms": near,
        "only_in_replica": len(mine_keys - their_keys),
        "only_in_port": len(their_keys - mine_keys),
        "examples_only_in_replica": sorted(mine_keys - their_keys)[:10],
        "examples_only_in_port": sorted(their_keys - mine_keys)[:10],
        "note": "the replica is the port's decoder, parameterised; the anchor "
                "is the proof that the sweep measures the SHIPPED engine",
    }
    if args.report:
        Path(args.report).write_text(json.dumps(payload, indent=1) + "\n")
    print(f"replica {len(mine)} notes   port {len(theirs)} notes   "
          f"exact {exact}   same-midi start within 5 ms {near}")
    return 0


def cmd_melodia_equiv(args: argparse.Namespace) -> int:
    """The fast melodia implementation must give the SAME events as the
    literal transcription of the port's `apply_melodia_trick`.

    This is the proof that lets the sweep use the fast path without changing
    a single number: the two implementations are compared event-for-event.
    """
    notes_t, onsets_t = read_tensors(Path(args.tensors))
    rows = []
    ok = True
    for spec_str in args.settings:
        onset_s, frame_s, length_s = spec_str.split(":")
        onset, frame, length = float(onset_s), float(frame_s), float(length_s)
        original = _melodia_trick

        def events_with(impl):
            global _melodia_trick
            _melodia_trick = impl
            try:
                return port_note_events(notes_t, onsets_t, onset, frame,
                                        ms_to_frames(length), melodia=True,
                                        band=None)
            finally:
                _melodia_trick = original

        ref = events_with(_melodia_trick_reference)
        fast = events_with(_melodia_trick)
        same = ref == fast
        ok = ok and same
        rows.append({"onset": onset, "frame": frame, "min_note_ms": length,
                     "reference_events": len(ref), "fast_events": len(fast),
                     "identical": same})
        print(f"onset {onset:.2f} frame {frame:.2f} min {length:.2f} ms -> "
              f"reference {len(ref)} events, fast {len(fast)} events, "
              f"IDENTICAL={same}")
    payload = {
        "stage": "r04-melodia-equivalence",
        "tensors": str(args.tensors),
        "rows": rows,
        "identical": ok,
        "note": "the fast per-column-maximum implementation of the port's "
                "apply_melodia_trick gives the SAME event list as the literal "
                "transcription — the speed-up changes no number",
    }
    if args.report:
        Path(args.report).write_text(json.dumps(payload, indent=1) + "\n")
    return 0 if ok else 1


def cmd_score(args: argparse.Namespace) -> int:
    """ONE setting, scored against the proxy."""
    notes_t, onsets_t = read_tensors(Path(args.tensors))
    band = (args.band[0], args.band[1]) if args.band else None
    est = decode(notes_t, onsets_t, args.onset, args.frame, args.min_note_ms,
                 args.melodia, band)
    ref = load_reference(Path(args.reference))
    window = (args.window[0], args.window[1])
    bridge = score_notes(ref, est, args.onset_ms / 1000.0, window)
    kept = app_cleanup(est)
    app = score_notes(ref, kept, args.onset_ms / 1000.0, window)
    payload = {
        "stage": "r04-score",
        "setting": {"onset": args.onset, "frame": args.frame,
                    "min_note_ms": args.min_note_ms, "melodia": args.melodia,
                    "band": band},
        "bridge_level": bridge,
        "after_app_cleanup": app,
        "note": "the reference is a PROXY (R-02 annotator) — proxy numbers, "
                "not accuracy",
    }
    if args.report:
        Path(args.report).write_text(json.dumps(payload, indent=1) + "\n")
    print(f"onset {args.onset} frame {args.frame} min {args.min_note_ms} ms "
          f"melodia {args.melodia} band {band}")
    print(f"  bridge : {bridge['estimate_notes_in_window']:5d} notes  "
          f"recall {bridge['recall']*100:5.1f}%  precision {bridge['precision']*100:5.1f}%  "
          f"F1 {bridge['f1']*100:5.1f}%  coverage {bridge['voiced_time_coverage']*100:5.1f}%")
    print(f"  app    : {app['estimate_notes_in_window']:5d} notes  "
          f"recall {app['recall']*100:5.1f}%  precision {app['precision']*100:5.1f}%  "
          f"F1 {app['f1']*100:5.1f}%  coverage {app['voiced_time_coverage']*100:5.1f}%")
    return 0


def cmd_gate(args: argparse.Namespace) -> int:
    """THE APP'S OWN CLEANUP AS A LEVER.

    The threshold sweep says what the MODEL's decoder can do; this says what
    the APP's cleanup (`NoteTrackBuilder.applyCleanup`) then throws away.  The
    same threshold setting, the amplitude gate and the minimum duration swept.
    """
    notes_t, onsets_t = read_tensors(Path(args.tensors))
    band = (args.band[0], args.band[1]) if args.band else None
    est = decode(notes_t, onsets_t, args.onset, args.frame, args.min_note_ms,
                 args.melodia, band)
    ref = load_reference(Path(args.reference))
    window = (args.window[0], args.window[1])
    tol = args.onset_ms / 1000.0
    rows = []
    for amp in args.amplitude_grid:
        for dur in args.duration_grid:
            kept = app_cleanup(est, keep_amplitude=amp, min_duration=dur)
            m = score_notes(ref, kept, tol, window)
            rows.append({
                "keep_amplitude": amp, "minimum_duration_s": dur,
                "notes": m["estimate_notes_in_window"],
                "recall": m["recall"], "precision": m["precision"],
                "f1": m["f1"],
                "voiced_time_coverage": m["voiced_time_coverage"],
            })
    payload = {
        "stage": "r04-gate",
        "setting": {"onset": args.onset, "frame": args.frame,
                    "min_note_ms": args.min_note_ms, "melodia": args.melodia,
                    "band": band},
        "bridge_notes_in_window": len([n for n in est
                                       if n["end_s"] > window[0] and n["start_s"] < window[1]]),
        "rows": rows,
        "note": "the reference is a PROXY — proxy numbers, not accuracy",
    }
    if args.report:
        Path(args.report).write_text(json.dumps(payload, indent=1) + "\n")
    for r in rows:
        print(f"amplitude >= {r['keep_amplitude']:.2f}  min duration {r['minimum_duration_s']*1000:5.0f} ms -> "
              f"{r['notes']:5d} notes  recall {r['recall']*100:5.1f}%  "
              f"precision {r['precision']*100:5.1f}%  F1 {r['f1']*100:5.1f}%  "
              f"coverage {r['voiced_time_coverage']*100:5.1f}%")
    return 0


def cmd_sweep(args: argparse.Namespace) -> int:
    """THE GRID."""
    notes_t, onsets_t = read_tensors(Path(args.tensors))
    ref = load_reference(Path(args.reference))
    window = (args.window[0], args.window[1])
    tol = args.onset_ms / 1000.0

    onsets_grid = [float(x) for x in args.onset_grid]
    frames_grid = [float(x) for x in args.frame_grid]
    lengths_grid = [float(x) for x in args.min_note_grid]
    bands = [None] + ([(float(args.band[0]), float(args.band[1]))] if args.band else [])

    rows = []
    for band in bands:
        for melodia in args.melodia_modes:
            for onset in onsets_grid:
                for frame in frames_grid:
                    for length in lengths_grid:
                        est = decode(notes_t, onsets_t, onset, frame, length,
                                     melodia, band)
                        m = score_notes(ref, est, tol, window)
                        kept = app_cleanup(est)
                        a = score_notes(ref, kept, tol, window)
                        rows.append({
                            "onset": onset, "frame": frame,
                            "min_note_ms": length, "melodia": melodia,
                            "band": list(band) if band else None,
                            "bridge_notes": m["estimate_notes_in_window"],
                            "bridge": m,
                            "app_notes": a["estimate_notes_in_window"],
                            "app": a,
                        })
    rows.sort(key=lambda r: (-r["bridge"]["f1"], -r["bridge"]["recall"]))

    # the SHIPPED setting, always in the table (the row the numbers are read
    # against) — it is the one grid point whose melodia mode is ON
    shipped_row = None
    if args.include_shipped:
        est = decode(notes_t, onsets_t, SHIPPED["onset"], SHIPPED["frame"],
                     SHIPPED["min_note_ms"], SHIPPED["melodia"], SHIPPED["band"])
        m = score_notes(ref, est, tol, window)
        kept = app_cleanup(est)
        a = score_notes(ref, kept, tol, window)
        shipped_row = {
            "onset": SHIPPED["onset"], "frame": SHIPPED["frame"],
            "min_note_ms": SHIPPED["min_note_ms"], "melodia": SHIPPED["melodia"],
            "band": None, "bridge_notes": m["estimate_notes_in_window"],
            "bridge": m, "app_notes": a["estimate_notes_in_window"], "app": a,
            "is_shipped": True,
        }

    payload = {
        "stage": "r04-sweep",
        "arm": args.label,
        "tensors": str(args.tensors),
        "reference": {
            "path": str(args.reference),
            "kind": "R-02 ANNOTATOR PROXY — not a hand label (D-71 open)",
            "notes": len(ref),
        },
        "window_s": list(window),
        "onset_ms": args.onset_ms,
        "gate_targets": {"recall": 0.80, "voiced_time_coverage": 0.90},
        "grid": {
            "onset": onsets_grid, "frame": frames_grid,
            "min_note_ms": lengths_grid,
            "band": [list(b) if b else None for b in bands],
            "melodia": list(args.melodia_modes),
            "settings": len(rows),
        },
        "shipped_setting": SHIPPED,
        "shipped_row": shipped_row,
        "best_by_f1": rows[0] if rows else None,
        "top_20": rows[:20],
        "all": rows,
        "note": "the reference is a PROXY — these are proxy numbers, not accuracy",
    }
    if args.out:
        Path(args.out).write_text(json.dumps(payload, indent=1) + "\n")
    for r in rows[:15]:
        b = r["bridge"]
        print(f"onset {r['onset']:.2f} frame {r['frame']:.2f} "
              f"min {r['min_note_ms']:5.1f}ms melodia {str(r['melodia']):5s} "
              f"band {str(r['band']):14s} -> notes {b['estimate_notes_in_window']:5d} "
              f"recall {b['recall']*100:5.1f}% precision {b['precision']*100:5.1f}% "
              f"F1 {b['f1']*100:5.1f}% coverage {b['voiced_time_coverage']*100:5.1f}%")
    return 0


def _compact(row: dict) -> dict:
    """The one-line-per-setting form that goes into the committed record."""
    out = {"onset": row["onset"], "frame": row["frame"],
           "min_note_ms": row["min_note_ms"], "melodia": row["melodia"],
           "band": row["band"]}
    for level in ("bridge", "app"):
        m = row[level]
        out[level] = {
            "notes": m["estimate_notes_in_window"],
            "recall": round(m["recall"], 6),
            "precision": round(m["precision"], 6),
            "f1": round(m["f1"], 6),
            "voiced_time_coverage": round(m["voiced_time_coverage"], 6),
        }
    return out


def cmd_merge(args: argparse.Namespace) -> int:
    """Merge the per-arm sweep files into ONE committed record.

    The record is deliberately SPLIT: a JSON summary (the key rows, in full,
    with their per-part numbers) and a CSV with the WHOLE grid — one line per
    setting per level.  2240 settings × 2 levels do not belong in a
    pretty-printed JSON blob; the CSV is the machine-readable grid and the
    JSON is what a reader checks.
    """
    arms: dict[str, dict] = {}
    shipped: dict[str, dict] = {}
    csv_rows: list[list] = []
    for path in args.sweep:
        payload = json.loads(Path(path).read_text())
        arm = payload["arm"]
        mode = "melodia_on" if payload["grid"]["melodia"] == [1] else "melodia_off"
        rows = payload["all"]
        best_f1 = max(rows, key=lambda r: r["bridge"]["f1"])
        best_recall = max(rows, key=lambda r: r["bridge"]["recall"])
        best_app_f1 = max(rows, key=lambda r: r["app"]["f1"])
        arms.setdefault(arm, {})[mode] = {
            "grid": payload["grid"],
            "best_by_f1": best_f1,
            "best_by_recall": best_recall,
            "best_app_f1": best_app_f1,
            "max_app_recall": max(rows, key=lambda r: r["app"]["recall"]),
            "counts": {
                "settings": len(rows),
                "bridge_recall_at_least_0.80": sum(
                    1 for r in rows if r["bridge"]["recall"] >= 0.80),
                "app_recall_at_least_0.80": sum(
                    1 for r in rows if r["app"]["recall"] >= 0.80),
                "app_coverage_at_least_0.90": sum(
                    1 for r in rows if r["app"]["voiced_time_coverage"] >= 0.90),
                "app_coverage_at_least_0.90_and_recall_at_least_0.50": sum(
                    1 for r in rows
                    if r["app"]["voiced_time_coverage"] >= 0.90
                    and r["app"]["recall"] >= 0.50),
            },
        }
        if payload.get("shipped_row"):
            shipped[arm] = payload["shipped_row"]
        for r in rows:
            for level in ("bridge", "app"):
                m = r[level]
                band = r["band"] or ["", ""]
                csv_rows.append([
                    arm, mode, f"{r['onset']:.2f}", f"{r['frame']:.2f}",
                    f"{r['min_note_ms']:.0f}", band[0], band[1], level,
                    m["estimate_notes_in_window"], m["hits"],
                    f"{m['recall']:.6f}", f"{m['precision']:.6f}",
                    f"{m['f1']:.6f}", f"{m['voiced_time_coverage']:.6f}",
                    m["reference_notes"],
                ])
    record = {
        "stage": "r04-threshold-sweep",
        "generated_by": "Tests/Spikes/basicpitch_threshold_sweep.py",
        "reference": {
            "kind": "R-02 ANNOTATOR PROXY — not a hand label (D-71 open)",
            "path": "Tests/Spikes/GroundTruth/spirit_of_god_90-130_proxy.csv",
            "notes": 346,
        },
        "matcher": "scripts/groundtruth/score.py:match_notes (same MIDI, onset within +-100 ms, greedy one-to-one in onset order)",
        "window_s": [90.0, 130.0],
        "levels": {
            "bridge": "the port's note events (post release-trim) — the same level R-03's baseline was measured at",
            "app": "after the app's own cleanup (NoteTrackBuilder.applyCleanup: min duration 50 ms, amplitude gate 0.30, same-pitch merge 30 ms, overlap repair)",
        },
        "gate_targets": {"recall": 0.80, "voiced_time_coverage": 0.90},
        "shipped_setting": SHIPPED,
        "shipped_row": shipped,
        "arms": arms,
        "grid_file": Path(args.out).with_suffix(".csv").name,
        "grid_columns": ["arm", "melodia", "onset", "frame", "min_note_ms",
                         "band_lo_hz", "band_hi_hz", "level", "notes", "hits",
                         "recall", "precision", "f1", "voiced_time_coverage",
                         "reference_notes"],
        "note": "PROXY numbers, not accuracy (D-71 open). Every number is a "
                "measurement on this dev box, on the real excerpt's WAV.",
    }
    if args.anchor:
        record["anchor"] = {Path(p).stem: json.loads(Path(p).read_text())
                            for p in args.anchor}
    if args.gate:
        record["app_cleanup_gate_sweep"] = {
            Path(p).stem: json.loads(Path(p).read_text()) for p in args.gate}
    Path(args.out).write_text(json.dumps(record, indent=1) + "\n")
    csv_path = Path(args.out).with_suffix(".csv")
    with csv_path.open("w") as fh:
        fh.write(",".join(record["grid_columns"]) + "\n")
        for row in csv_rows:
            fh.write(",".join(str(v) for v in row) + "\n")
    print(f"wrote {args.out}")
    print(f"wrote {csv_path} ({len(csv_rows)} rows)")
    return 0


def main(argv: list[str]) -> int:
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    def common(sp):
        sp.add_argument("--tensors", required=True,
                        help="the .npz with the model's note/onset tensors")
        sp.add_argument("--reference", default=str(
            REPO_ROOT / "Tests" / "Spikes" / "GroundTruth" /
            "spirit_of_god_90-130_proxy.csv"))
        sp.add_argument("--window", nargs=2, type=float, default=[90.0, 130.0])
        sp.add_argument("--onset-ms", type=float, default=100.0)
        sp.add_argument("--report")

    a = sub.add_parser("anchor")
    common(a)
    a.add_argument("--port-notes", required=True,
                   help="the port's own NOTE tsv at the shipped setting")
    a.set_defaults(func=cmd_anchor)

    e = sub.add_parser("melodia-equiv")
    e.add_argument("--tensors", required=True)
    e.add_argument("--settings", nargs="+", default=["0.50:0.30:127.70",
                                                     "0.50:0.10:60.00",
                                                     "0.40:0.10:60.00",
                                                     "0.30:0.20:60.00",
                                                     "0.15:0.10:40.00"],
                   help="onset:frame:min_note_ms triples")
    e.add_argument("--report")
    e.set_defaults(func=cmd_melodia_equiv)

    s = sub.add_parser("score")
    common(s)
    s.add_argument("--onset", type=float, default=0.5)
    s.add_argument("--frame", type=float, default=0.3)
    s.add_argument("--min-note-ms", type=float, default=127.70)
    s.add_argument("--band", nargs=2, type=float, default=None)
    s.add_argument("--melodia", dest="melodia", action="store_true", default=True)
    s.add_argument("--no-melodia", dest="melodia", action="store_false")
    s.set_defaults(func=cmd_score)

    g = sub.add_parser("gate")
    common(g)
    g.add_argument("--onset", type=float, default=0.5)
    g.add_argument("--frame", type=float, default=0.3)
    g.add_argument("--min-note-ms", type=float, default=127.70)
    g.add_argument("--band", nargs=2, type=float, default=None)
    g.add_argument("--melodia", dest="melodia", action="store_true", default=True)
    g.add_argument("--no-melodia", dest="melodia", action="store_false")
    g.add_argument("--amplitude-grid", nargs="+", type=float,
                   default=[0.30, 0.25, 0.20, 0.15, 0.10, 0.05])
    g.add_argument("--duration-grid", nargs="+", type=float, default=[0.050])
    g.set_defaults(func=cmd_gate)

    w = sub.add_parser("sweep")
    common(w)
    w.add_argument("--label", default="arm")
    w.add_argument("--out")
    w.add_argument("--onset-grid", nargs="+",
                   default=["0.15", "0.20", "0.25", "0.30", "0.35", "0.40", "0.45", "0.50"])
    w.add_argument("--frame-grid", nargs="+",
                   default=["0.10", "0.15", "0.20", "0.25", "0.30", "0.35", "0.40"])
    w.add_argument("--min-note-grid", nargs="+",
                   default=["40", "60", "80", "100", "127"])
    w.add_argument("--band", nargs=2, type=float, default=[65.0, 1100.0])
    w.add_argument("--melodia-modes", nargs="+", type=int, default=[0],
                   help="0 = the melodia trick OFF (the row's setting), 1 = ON")
    w.add_argument("--include-shipped", dest="include_shipped", action="store_true",
                   default=True,
                   help="also report the SHIPPED setting (melodia ON) as a row")
    w.add_argument("--no-shipped", dest="include_shipped", action="store_false")
    w.set_defaults(func=cmd_sweep)

    m = sub.add_parser("merge")
    m.add_argument("--sweep", nargs="+", required=True,
                   help="the per-arm sweep JSON files")
    m.add_argument("--anchor", nargs="*", default=[],
                   help="the anchor report JSON files (the fidelity proof)")
    m.add_argument("--gate", nargs="*", default=[],
                   help="the app-cleanup gate report JSON files")
    m.add_argument("--out", required=True)
    m.set_defaults(func=cmd_merge)

    args = p.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
