#!/usr/bin/env python3
"""R-01 reference annotator: a model-free five-part note tracker (numpy only).

WHAT IT IS
----------
A transparent DSP baseline that turns a mono 16-bit PCM wav into per-part
notes (onset, offset, MIDI) for the five male a-cappella parts
BASS / BARITONE / BARITENOR / T2 / T1. It exists for two reasons:

  1. GROUND TRUTH HAS TO START SOMEWHERE. R-01 needs a hand-labelled excerpt
     of a real recording. This tool produces a first pass that a human ear
     then CORRECTS. Its output is a MACHINE PROXY and never ground truth
     until a person who can hear the parts has checked it.
  2. IT IS THE INSPECTABLE FLOOR. The app's song-side stage is a model
     (Basic Pitch posterior -> peaks -> hypotheses -> assignment). When that
     pipeline under-reports notes, the question is whether the audio itself
     supports more. This answers it with DSP whose every step can be read,
     and which finds 19 of the 20 notes of the committed progression
     fixtures (the miss is always the same re-articulated pitch) and 5 of 5
     on the static chord.

It is a data point for the R-22 bake-off, not a shipped engine: it is Python,
and the app has no Python (AGENTS §0).

HOW IT WORKS
------------
  1. A CENTRED STFT whose length is sized from the sample rate for a
     ~2.7 Hz bin (--bin-hz), computed a few frames at a time.
  2. A decay-capped harmonic-comb salience for every MIDI pitch on a
     contiguous grid, each partial read over a window that is a fixed
     number of CENTS wide.
  3. The recording's tuning is estimated and the grid is re-centred on it.
  4. Per frame, a small candidate set: the salience peaks after pitch-axis
     non-maximum suppression, the strongest n_parts + extra overall, plus the
     strongest inside each part's register. Hard-capped at --max-states.
  5. A joint Viterbi over ORDERED tuples (part i never below part i-1, each
     part inside its register, silence allowed), i.e. voice assignment and
     pitch tracking in one pass.
  6. Short excursions are absorbed, runs become notes, onsets are moved to
     the attack point of each note's own fundamental.

WHAT WAS MEASURED — and why each piece is there
-----------------------------------------------
All of it on the Linux dev box with numpy, no model, no device. None of the
numbers below are device numbers, and none of the real-recording figures is
an accuracy: there is no reference for the real recording yet.

  · RESOLUTION. At 44.1 kHz an n_fft of 4096 is a 10.77 Hz bin, and a
    semitone at the fixture's bass note (130.8 Hz) is 7.8 Hz, 0.72 of a
    bin: MIDI 46..49 read ONE identical fundamental amplitude — 4 distinct
    readings over the 9 pitches 44..52, against 8 at 16384. On the real
    recording the same thing froze an earlier version on one chord for over
    a second. The earlier fixtures were 22.05 kHz (5.38 Hz bins) and could
    not show it. On the synthetic progression resampled to 44.1 kHz, at
    4096 WITHOUT peak spacing: 8/20 notes, frame F1 0.499. At 16384: 19/20.
    At 4096 WITH peak spacing (the default): 19/20 as well. For this clean
    fixture either fix alone is enough; the real recording needs both.
    regress.py pins the plateau and the no-spacing failure as MUST-FAIL.
  · CENTRING. An un-centred STFT reports frame t n_fft/2 late: 46 ms at
    4096 (inside the +-100 ms onset tolerance only by luck), 186 ms at
    16384.
  · PEAK SPACING. A real choir section's voices vibrate independently, so
    each partial is smeared and a voice's salience peak is about two
    semitones wide; a plain strongest-k is a cluster of neighbours, not a
    chord. Share of frames whose five strongest pitches form a triad or
    seventh chord: real excerpt 0.123 with no spacing, 0.545 at 2, 0.624 at
    3; synthetic 0.957 / 0.990 / 0.993. At 4 the synthetic figure collapses
    to 0.096 because parts a third apart are deleted, which is what pins 3.
  · TUNING. The real recording sings +16 cents sharp of A440 on every part
    (per-part medians +4..+25 cents), which leaves a note ~33 cents of
    margin before it flips to its neighbour. The fixtures measure -0.2.
  · PITCH-AXIS WHITENING IS WRONG FOR CHORDS and is off: in a five-part
    chord the +-6-semitone median around an upper voice contains real peaks
    while the neighbourhood below the bass is empty, so the bass was boosted
    3-5x. Static fixture 5/5 -> 1/5. Kept only behind --white-w so that the
    measurement can be reproduced.
  · MEMORY. The state space is the ordered 5-subsets of the candidate set
    and the Viterbi transition is quadratic in it. Uncapped, it allocated
    multi-GB temporaries and took the 7.6 GB dev box down. --max-states 9
    bounds it (at most C(13,5) = 1287 tuples before the register
    guarantees); the transition matrix is int16; --max-tuples is a hard
    stop. Measured peak RSS: 242 MB on a 40 s real excerpt.

LIMITS — read before trusting an output
---------------------------------------
  · UNVALIDATED ON REAL AUDIO, AND MEASUREDLY UNRELIABLE THERE. Nothing has
    been compared with a human transcription. What HAS been measured, with
    no ear and no musical prior, is split-half reliability: 'Shower Power -
    Spirit Of God' 90-130 s is a wide stereo mix (channel correlation
    0.44), and the left and right channels were annotated separately. Same
    pitch AND part in 59% of the part-frames where both are voiced; same
    pitch under another part's label in 12%; a different pitch in 27%.
    Note-level agreement between the channels: F1 0.33 (127 of 402/357
    notes). Of the mix's own 346 notes, 48% reappear in at least 3 of the
    4 other mix balances and 19% in at most one. The bass is the stable
    part (78% frame agreement, but 7% octave disagreements); baritenor the
    least (43%). The smoothing parameters make no difference to any of
    this (agreement 0.334-0.335 across jump_w 0.35..1.5). Chord conformance
    is 0.59-0.71 against 0.99 on the synthetic. support.py writes the
    per-note count.
    So the SAME code is 19-20/20 on clean synthetic audio and unreliable on
    the real recording: the gap is the real recording, and the numbers
    above are what a correction pass is up against.
  · KNOWN ERROR TYPES seen on the real excerpt: inner voices swapping part
    labels (the parts are the ascending pitches of the moment, so a crossing
    or a rested part moves a note to its neighbour); semitone errors in the
    bass where the spectrum puts the fundamental between two semitones;
    short flips near chord changes; and a REPEATED pitch is never split
    into two notes (one run of equal frames is one note), which is also the
    single miss on the progression fixture when there is one.
  · Voice identity is an assumption: parts are the ascending pitches of the
    moment (no voice crossing). Only the five male parts exist, and their
    ranges are fixed in PARTS.
  · The tuning estimate assumes the recording is within ~35 cents of A440.
  · 16-bit PCM only (mono, or stereo mixed by --pan); convert with ffmpeg
    first. The two real recordings on hand are continuous and heavily
    compressed (no 10 s block is more than 6 dB below the median), so
    whether a part is rested correctly at a phrase end CANNOT be studied on
    them.

USAGE
-----
    python3 scripts/groundtruth/annotate.py song.wav 90 130 --out notes.json
    python3 scripts/groundtruth/score.py reference.json notes.json

The output JSON's `parts` is the reference format `score.py` accepts, so a
corrected proxy is simply this file with its notes edited (or the --csv
text form, imported with score.py's --from-csv).
"""
import argparse
import csv
import hashlib
import json
import sys
import wave

import numpy as np

SILENT = -1          # a part that is not sounding
NP = 128             # pitch -> array index (MIDI fits)
FPS_DIAG = True

PART_ORDER = ["BASS", "BARITONE", "BARITENOR", "T2", "T1"]
PARTS = {
    "BASS": (36, 60),
    "BARITONE": (43, 64),
    "BARITENOR": (50, 69),
    "T2": (55, 74),
    "T1": (60, 79),
}


def say(*args):
    if FPS_DIAG:
        print(*args, file=sys.stderr, flush=True)


# ---------------------------------------------------------------- audio ----

def read_wav(path, pan=0.5):
    """Mono float32 in [-1, 1) from a 16-bit PCM wav.

    `pan` is the right channel's weight: 0 is the left channel alone, 0.5 the
    plain mean (what an ffmpeg downmix is), 1 the right channel alone. A wide
    stereo mix is several balances of the same performance, and annotating
    more than one of them is how support.py measures a note's reliability.
    """
    with wave.open(path, "rb") as w:
        if w.getsampwidth() != 2:
            raise SystemExit(f"{path}: {w.getsampwidth() * 8}-bit PCM is not "
                             "supported; convert with "
                             "`ffmpeg -i in.flac -sample_fmt s16 out.wav`")
        sr, n, ch = w.getframerate(), w.getnframes(), w.getnchannels()
        raw = w.readframes(n)
    data = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    if ch == 1:
        return sr, data
    if ch != 2:
        raise SystemExit(f"{path}: {ch} channels; mono or stereo only")
    st = data.reshape(-1, 2)
    return sr, (1.0 - pan) * st[:, 0] + pan * st[:, 1]


def next_pow2(n):
    p = 1
    while p < n:
        p <<= 1
    return p


def cents_to_bins(f, cents, bin_hz):
    """Half-width of a +-`cents` band around f, in bins (at least 1)."""
    return max(1, int(round(f * (2.0 ** (cents / 1200.0) - 1.0) / bin_hz)))


def grid_hz(p, tuning=0.0):
    """Frequency of MIDI `p` in a grid shifted by `tuning` cents."""
    return 440.0 * 2.0 ** ((p - 69) / 12.0 + tuning / 1200.0)


def centred_stft(x, n_fft, hop, chunk=96):
    """Hann STFT whose frame t is CENTRED on sample t*hop of x.

    Computed `chunk` frames at a time. numpy's rfft returns complex128, so
    the whole excerpt at once is frames x (n_fft/2+1) x 16 bytes — 450 MB
    for 40 s at 16384, before the windowed copy and the magnitude — and this
    runs on a 7.6 GB dev box. In blocks the transient is a few MB and the
    result is bit-identical (each row is transformed on its own).
    """
    pad = n_fft // 2
    xp = np.concatenate([np.zeros(pad, np.float32), x,
                         np.zeros(pad, np.float32)])
    win = np.hanning(n_fft).astype(np.float32)
    n = 1 + max(0, (len(xp) - n_fft)) // hop
    out = np.empty((n, n_fft // 2 + 1), dtype=np.float32)
    for s0 in range(0, n, chunk):
        e = min(n, s0 + chunk)
        frames = np.lib.stride_tricks.as_strided(
            xp[s0 * hop:], shape=(e - s0, n_fft),
            strides=(xp.strides[0] * hop, xp.strides[0]))
        out[s0:e] = np.abs(np.fft.rfft(frames * win, axis=1))
    return out


# ------------------------------------------------------------- salience ----

def comb_matrix(S, pitches, sr, n_fft, decay=0.9, n_harm=8, cents=50.0,
                tuning=0.0):
    """(salience, fundamental amplitude) for every pitch in every frame.

    The comb score is the decay-weighted sum of the partial peaks, each
    CAPPED at amp(1) * h^-decay. The cap is what stops a pitch whose own
    fundamental is absent from scoring: without it, a pitch an octave below
    a real voice collects that voice's fundamental as its own 2nd harmonic
    (the progression fixture's 53 became a phantom 41 that way).
    """
    n_frames, n_bins = S.shape
    bin_hz = sr / n_fft
    sal = np.zeros((n_frames, len(pitches)), dtype=np.float32)
    a1 = np.zeros_like(sal)
    for pi, p in enumerate(pitches):
        f0 = grid_hz(p, tuning)
        acc = np.zeros(n_frames, dtype=np.float32)
        first = None
        for hi in range(n_harm):
            fh = f0 * (hi + 1)
            if fh >= 0.45 * sr:
                break
            j = int(round(fh / bin_hz))
            tol = cents_to_bins(fh, cents, bin_hz)
            a = max(0, j - tol); z = min(n_bins, j + tol + 1)
            if z <= a:
                continue
            pk = S[:, a:z].max(axis=1)
            if first is None:
                first = pk
            h = hi + 1
            acc += np.minimum(pk, first * (h ** -decay)) * (h ** -decay)
        if first is not None:
            sal[:, pi] = acc
            a1[:, pi] = first
    return sal, a1


def whiten(sal, w=6):
    """Divide each pitch by the local median across +-w semitones.

    OFF BY DEFAULT — kept because it was measured, not because it works
    (see the module docstring).
    """
    P = sal.shape[1]
    env = np.empty_like(sal)
    for i in range(P):
        env[:, i] = np.median(sal[:, max(0, i - w):i + w + 1], axis=1)
    return sal / np.maximum(env, 1e-9)


def peak_midi(S_frame, f0, bin_hz, cents=50.0, tuning=0.0):
    """Sub-bin MIDI of the partial near `f0`: parabolic interpolation of the
    log-magnitude peak. Reported relative to the grid's tuning, i.e. in the
    recording's own pitch, whatever its offset from A440."""
    j = int(round(f0 / bin_hz))
    tol = cents_to_bins(f0, cents, bin_hz)
    lo = max(1, j - tol); hi = min(len(S_frame) - 2, j + tol)
    if hi <= lo:
        return float(69 + 12 * np.log2(f0 / 440.0) - tuning / 100.0)
    jm = lo + int(np.argmax(S_frame[lo:hi + 1]))
    y0, y1, y2 = np.log(S_frame[jm - 1:jm + 2].astype(np.float64) + 1e-9)
    den = y0 - 2.0 * y1 + y2
    # The parabola is only good near its vertex. On a nearly straight
    # log-magnitude slope `den` is ~0 and the raw vertex lands far outside
    # the cell, which produced NaN frames on the real excerpt.
    delta = float(np.clip(0.5 * (y0 - y2) / den, -0.5, 0.5)) if den < 0 else 0.0
    return float(69 + 12 * np.log2((jm + delta) * bin_hz / 440.0)
                 - tuning / 100.0)


def estimate_tuning(m, spacing=3, n_peaks=3, every=4, limit=40.0):
    """The recording's tuning, in cents relative to A440.

    The salience peaks of an as-yet un-measured frame are the best guesses
    at which pitches sound; their refined fundamentals say how far each sits
    from the semitone it was found at. The median over the excerpt is the
    group's tuning. Assumes the recording is within ~35 cents of A440: a
    larger offset is read as the neighbouring semitone.
    """
    rel, pitches, quiet = m["rel"], m["pitches"], m["quiet"]
    offs = []
    for t in range(0, len(rel), every):
        if quiet[t]:
            continue
        kept = []
        for i in np.argsort(-rel[t]):
            p = pitches[i]
            if all(abs(p - q) >= spacing for q in kept):
                kept.append(p)
                if len(kept) == n_peaks:
                    break
        for p in kept:
            f0 = grid_hz(p)
            j = int(round(f0 / m["bin_hz"]))
            if 1 < j < m["S"].shape[1] - 2:
                offs.append((peak_midi(m["S"][t], f0, m["bin_hz"]) - p) * 100.0)
    if len(offs) < 20:
        return 0.0
    return float(np.clip(np.median(offs), -limit, limit))


# ----------------------------------------------------------- candidates ----

def frame_candidates(rel_row, pitches, ranges, extra, max_states, spacing,
                     peaks=None):
    """The pitches the tracker may choose from in this frame.

    First, PEAK SPACING. The pitches are taken strongest first and a pitch
    is discarded if it is within `spacing` semitones of one already taken.
    This is not a refinement — without it the real recording is unreadable
    (numbers in the module docstring).

    Then, from the survivors:

      · the strongest `n_parts + extra` overall — normally the whole chord;
      · the strongest inside EACH part's register, always kept: registers
        overlap, so a part's own note can be outranked inside its range by a
        neighbour's (on the static fixture T2's 64 is third behind
        BARITENOR's 60 and T1's 67).

    And never more than `max_states` plus the register guarantees. That bound
    is not an optimisation, it is the memory bound (module docstring).
    """
    kept = []
    for i in sorted(range(len(pitches)), key=lambda i: -rel_row[i]):
        p = pitches[i]
        if all(abs(p - q) >= spacing for q in kept):
            kept.append(p)
    if peaks is not None:
        # R-02: the salience's own peaks, before the register guarantees and
        # the cap — the stage above this one, counted.
        peaks.clear()
        peaks.extend(kept)
    rank = {p: i for i, p in enumerate(kept)}
    must = set()
    for lo, hi in ranges:
        for p in kept:
            if lo <= p <= hi:
                must.add(p)
                break
    out = set(kept[:len(ranges) + extra]) | must
    if len(out) > max_states:
        # keep the register guarantees, then the strongest survivors
        out = set(sorted(out, key=lambda p: rank[p])[:max_states]) | must
    return out


def tuples_for(states, ranges, n_parts, ordered=True):
    """Feasible tuples: each part in its register, and — while `ordered` — never
    below the part beneath it (the tuple IS the part order). If a register is
    empty, that part and everything above it are silent.

    With `ordered=False` (R-02's crossing experiment) the order constraint is
    the ONLY thing that changes: a part is still silent only when its register
    holds no candidate, and every part's choice is independent of the others.
    """
    out = []

    def rec(i, prev, acc):
        if i == n_parts:
            out.append(tuple(acc))
            return
        lo, hi = ranges[i]
        opts = [s for s in states if lo <= s <= hi and (not ordered or s >= prev)]
        if not opts:
            if ordered:
                out.append(tuple(acc) + (SILENT,) * (n_parts - i))
                return
            rec(i + 1, -1000, acc + [SILENT])
            return
        for s in opts:
            rec(i + 1, s, acc + [s])

    rec(0, -1000, [])
    return out


def ordered_feasible(states, ranges):
    """Is there a choice with EVERY part sounding and never below the one
    below it? Greedy: take the lowest candidate that clears the one below,
    which leaves the most room for the parts above. R-02 uses this to tell
    the two suspects apart: a frame where the registers are all stocked but
    no ordered tuple exists is a frame the ORDER constraint emptied."""
    prev = -1000
    for lo, hi in ranges:
        opts = [s for s in states if lo <= s <= hi and s >= prev]
        if not opts:
            return False
        prev = min(opts)
    return True


# -------------------------------------------------------------- decoding ----

def jump_cost(prev, cur, max_jump):
    """Per-part pitch distance between two tuple lists, capped at `max_jump`
    and 0 wherever either side is silent. int16 (NTp, NT), 2 bytes a cell."""
    d = np.abs(prev[:, None].astype(np.int16) - cur[None, :].astype(np.int16))
    np.minimum(d, max_jump, out=d)
    np.copyto(d, 0, where=(prev[:, None] < 0) | (cur[None, :] < 0))
    return d


def emission(T, rel_vec, cand_mask, centres, a, n_parts):
    """Cost of each tuple in this frame. Vectorised over the tuple list."""
    Tup = np.asarray(T, dtype=np.int64)
    NT = len(T)
    live = Tup >= 0
    safe = np.where(live, Tup, 0)
    r = rel_vec[safe] * live
    cost = a.unvoiced_pen * (~live).sum(axis=1)
    cost -= (a.explained_w * r).sum(axis=1)
    dup = (safe[:, 1:] == safe[:, :-1]) & live[:, 1:] & live[:, :-1]
    cost += a.unison_pen * dup.sum(axis=1)
    member = np.zeros((NT, NP), dtype=bool)
    member[np.repeat(np.arange(NT), n_parts), safe.ravel()] = True
    cost += (a.unexplained_pen * rel_vec[None, :] * cand_mask[None, :]
             * ~member).sum(axis=1)
    cost += (a.range_w * ((safe - centres[None, :]) ** 2) * live
             / 100.0).sum(axis=1)
    return cost


def runs_of(path):
    """(start, end, value) for every maximal run of equal values."""
    runs = []
    i = 0
    n = len(path)
    while i < n:
        j = i
        while j + 1 < n and path[j + 1] == path[i]:
            j += 1
        runs.append((i, j, path[i]))
        i = j + 1
    return runs


def deglitch(path, min_run=8):
    """Absorb short excursions; returns a new path.

    The tracker occasionally hops to a neighbouring candidate for a few
    frames and straight back — an artefact of the candidate set, not a note
    the singer sang. A run of a DIFFERENT pitch that is shorter than
    `min_run` frames and is surrounded by the SAME pitch on both sides is
    absorbed into that pitch. A real note change has a different pitch on
    both sides of it, so it survives.

    At 86.13 frames/s (44.1 kHz, hop 512) min_run=8 is 93 ms, which matches
    --min-dur: a note shorter than that is dropped by `segments` anyway. The
    default is 8 for exactly that reason; 4 (46 ms) was the earlier value.
    """
    p = [int(v) for v in path]
    changed = True
    while changed:
        changed = False
        rs = runs_of(p)
        for k in range(1, len(rs) - 1):
            _, _, v_prev = rs[k - 1]
            b0, b1, v_mid = rs[k]
            _, _, v_next = rs[k + 1]
            if v_prev == v_next and (b1 - b0 + 1) < min_run:
                for x in range(b0, b1 + 1):
                    p[x] = v_prev
                changed = True
                break
    return np.array(p, dtype=np.int32)


def segments(path, fps, t0, min_dur=0.09):
    """One note per maximal run of equal pitch, dropping runs below `min_dur`.

    No gap bridging: a run is a note, so a pitch that is re-articulated
    without an audible break or a frame of another pitch between the two
    notes comes out as ONE note.
    """
    notes = []
    for i, j, v in runs_of(path):
        if (j + 1 - i) / fps >= min_dur:
            notes.append({"midi": int(v),
                          "start_s": round(t0 + i / fps, 3),
                          "end_s": round(t0 + (j + 1) / fps, 3)})
    return notes


def refine_onsets(notes, amp_track, fps, t0, frac=0.5, window=6):
    """Place each note's ONSET at the ATTACK POINT of its own fundamental.

    The Viterbi switches a fraction of a frame late or early around a note
    change. Inside the note the pitch's fundamental amplitude has a plateau;
    the onset is the first frame, searching forward from at most `window`
    frames before the run starts (and never before the previous note ends),
    where that amplitude reaches `frac` of the plateau.

    The lower bound matters. Searching from the previous note's end with no
    bound let a note inherit an onset arbitrarily early whenever its pitch
    had been a strong losing candidate during the previous note.
    """
    prev_end = 0
    for nt in notes:
        p = nt["midi"]
        i = int(round((nt["start_s"] - t0) * fps))
        j = int(round((nt["end_s"] - t0) * fps)) - 1
        amps = [amp_track[f].get(p, 0.0) for f in range(i, max(i + 1, j + 1))]
        plateau = float(np.median(amps)) if amps else 0.0
        if plateau <= 0:
            prev_end = j + 1
            continue
        thr = frac * plateau
        f = max(prev_end, i - window)
        limit = min(len(amp_track), i + window + 1)
        while f < limit and amp_track[f].get(p, 0.0) < thr:
            f += 1
        if f < limit and amp_track[f].get(p, 0.0) >= thr:
            nt["start_s"] = round(t0 + f / fps, 3)
            nt["onset_frame"] = f
        prev_end = j + 1
    return notes


def measure(a, names, ranges, tuning=0.0):
    """The expensive, parameter-light half: STFT, matrix, relative salience.

    Returned as a dict so a sweep can decode many configurations against the
    same measurement.
    """
    sr, x = read_wav(a.wav, a.pan)
    seg = x[int(a.t0 * sr):int(a.t1 * sr)]
    n_fft = a.n_fft or next_pow2(int(round(sr / a.bin_hz)))
    hop = a.hop
    fps = sr / hop
    bin_hz = sr / n_fft
    S = centred_stft(seg, n_fft, hop)

    lo = min(r[0] for r in ranges)
    hi = max(r[1] for r in ranges)
    pitches = list(range(lo - a.pad, hi + a.pad + 1))
    sal, a1 = comb_matrix(S, pitches, sr, n_fft, decay=a.decay,
                          n_harm=a.n_harm, cents=a.cents, tuning=tuning)
    white = whiten(sal, a.white_w) if a.white_w > 0 else sal
    rel = white / np.maximum(white.max(axis=1, keepdims=True), 1e-9)

    # a frame far quieter than the excerpt is a breath: nothing is sounding
    rms2 = np.zeros(S.shape[0], dtype=np.float64)
    for c0 in range(0, S.shape[1], 1024):
        blk = S[:, c0:c0 + 1024].astype(np.float64)
        rms2 += np.einsum("ij,ij->i", blk, blk)
    rms = np.sqrt(rms2)
    del rms2
    quiet = rms < a.silence_rel * np.median(rms)
    return {"S": S, "a1": a1, "rel": rel, "pitches": pitches, "quiet": quiet,
            "sr": sr, "fps": fps, "bin_hz": bin_hz, "n_fft": n_fft,
            "tuning": tuning}


def measure_auto(a, names, ranges):
    """measure() with the grid re-centred on the recording's own tuning
    when --tuning is `auto`; an explicit number is used as given."""
    m = None
    if a.tuning == "auto":
        m = measure(a, names, ranges)
        t = estimate_tuning(m, a.spacing)
        if abs(t) <= a.tuning_min:        # within noise of A440
            t = 0.0
    else:
        t = float(a.tuning)
    if m is not None and m["tuning"] == t:
        return m, t
    m = None          # free the un-centred spectrum before measuring again
    return measure(a, names, ranges, tuning=t), t


def decode(m, a, names, ranges):
    """The joint ordered-tuple Viterbi + note segmentation."""
    n_parts = len(names)
    S, a1, rel, pitches, quiet = (m[k] for k in
                                  ("S", "a1", "rel", "pitches", "quiet"))
    fps, bin_hz = m["fps"], m["bin_hz"]
    tuning = m["tuning"]
    n = len(rel)

    idx = {p: i for i, p in enumerate(pitches)}
    centres = np.array([(lo_ + hi_) / 2.0 for lo_, hi_ in ranges])
    carry = {}
    V_prev = T_prev = None
    back = []
    amp_track = []
    # R-02 stage counters: how many candidates the salience offers, how many of
    # them a part's register may use, and where the note list thins out. Every
    # count is of THINGS the pipeline made, so the table says which stage lost
    # notes; none of it is an accuracy (there is no reference to be accurate
    # against until a human corrects the proxy — R-01, D-71).
    stats = {"max_states": 0, "max_tuples": 0, "frames": 0, "quiet_frames": 0,
             "active_frames": 0, "candidates_total": 0,
             "candidates_max": 0, "frames_over_cap": 0,
             "frames_with_out_of_register": 0,
             "out_of_register_total": 0, "carried_total": 0,
             "peaks_total": 0, "peaks_max": 0,
             "peaks_per_frame": [], "frame_candidates": [],
             "frames_register_empty": 0, "frames_order_blocked": 0,
             "frames_chosen_all_silent": 0, "frames_chosen_a_silent_part": 0,
             "part_no_candidate_frames": {name: 0 for name in names},
             "ranges": {name: list(r) for name, r in zip(names, ranges)},
             "ordered_tuples": not a.allow_crossing, "per_part": {}}
    def out_of_registers(p):
        return all(not (lo <= p <= hi) for lo, hi in ranges)
    for t in range(n):
        row = rel[t]
        stats["frames"] += 1
        if quiet[t]:
            stats["quiet_frames"] += 1
            stats["peaks_per_frame"].append(0)
            stats["frame_candidates"].append([])
            T = [(SILENT,) * n_parts]
            rel_vec = np.zeros(NP); cand = np.zeros(NP, dtype=bool)
            carry = {}
        else:
            stats["active_frames"] += 1
            peaks = []
            states = frame_candidates(row, pitches, ranges, a.extra,
                                      a.max_states, a.spacing, peaks=peaks)
            stats["peaks_total"] += len(peaks)
            stats["peaks_max"] = max(stats["peaks_max"], len(peaks))
            stats["peaks_per_frame"].append(len(peaks))
            stats["candidates_total"] += len(states)
            stats["candidates_max"] = max(stats["candidates_max"],
                                           len(states))
            stats["frames_over_cap"] += int(len(states) > a.max_states)
            oor = sum(1 for s in states if out_of_registers(s))
            stats["frames_with_out_of_register"] += int(oor > 0)
            stats["out_of_register_total"] += oor
            # R-02: the two suspects, counted per frame. A register with no
            # candidate is the RANGE filter starving a part; a frame whose
            # registers are all stocked but which has no ordered tuple is the
            # ORDER constraint emptying it.
            reg_has = [any(lo <= s <= hi for s in states)
                       for lo, hi in ranges]
            for k, has in enumerate(reg_has):
                if not has:
                    stats["part_no_candidate_frames"][names[k]] += 1
            if not all(reg_has):
                stats["frames_register_empty"] += 1
            elif a.allow_crossing is False and not ordered_feasible(
                    sorted(states), ranges):
                stats["frames_order_blocked"] += 1
            for st in list(carry):
                carry[st] *= a.carry_decay
                if carry[st] < a.carry_min:
                    del carry[st]
            # a pitch that dipped may still be held, but only into the room
            # the bound leaves: the strongest carried pitches first
            n_before_carry = len(states)
            room = a.max_states - len(states)
            for st, _c in sorted(carry.items(), key=lambda kv: -kv[1])[:max(0, room)]:
                states.add(st)
            stats["carried_total"] += len(states) - n_before_carry
            rel_vec = np.zeros(NP); cand = np.zeros(NP, dtype=bool)
            for st in states:
                r = max(float(row[idx[st]]), carry.get(st, 0.0))
                carry[st] = r
                rel_vec[st] = r; cand[st] = True
            stats["frame_candidates"].append(sorted(int(s) for s in states))
            T = tuples_for(sorted(states), ranges, n_parts,
                           ordered=not a.allow_crossing)
            stats["max_states"] = max(stats["max_states"], len(states))
            stats["max_tuples"] = max(stats["max_tuples"], len(T))
            if len(T) > a.max_tuples:
                raise RuntimeError(
                    f"{len(T)} tuples from {len(states)} states at frame {t} "
                    f"exceeds --max-tuples {a.max_tuples}: lower --max-states")
        emit = emission(T, rel_vec, cand, centres, a, n_parts)
        if V_prev is None:
            V = emit; back.append((T, None))
        else:
            Tp = np.asarray(T_prev, dtype=np.int64)
            Tup = np.asarray(T, dtype=np.int64)
            acc = np.zeros((len(T_prev), len(T)), dtype=np.int16)
            for k in range(n_parts):
                acc += jump_cost(Tp[:, k], Tup[:, k], a.max_jump)
            tot = acc * np.float32(a.jump_w)
            del acc
            tot += V_prev[:, None]
            bp = np.argmin(tot, axis=0)
            V = tot[bp, np.arange(len(T))].astype(np.float64) + emit
            del tot
            back.append((T, bp))
        V_prev = V; T_prev = T
        amp_track.append({int(p): float(a1[t, i]) for i, p in enumerate(pitches)
                          if cand[p]})

    # ---- backtrace --------------------------------------------------------
    state = int(np.argmin(V_prev))
    seq = []
    for t in range(n - 1, -1, -1):
        T, bp = back[t]
        seq.append(T[state])
        if bp is not None:
            state = int(bp[state])
    seq.reverse()
    # R-02: what the assignment actually chose — a tuple may leave a part
    # silent, and that silence is a lost note.
    for tt in seq:
        live = sum(1 for v in tt if v != SILENT)
        if live == 0:
            stats["frames_chosen_all_silent"] += 1
        if live < n_parts:
            stats["frames_chosen_a_silent_part"] += 1

    out = {"wav": a.wav, "t0": a.t0, "t1": a.t1, "sr": m["sr"], "fps": fps,
           "n_fft": m["n_fft"], "bin_hz": bin_hz, "tuning_cents": tuning,
           "tool": tool_id(),
           "method": ("model-free DSP annotator: decay-capped salience matrix "
                      "on a rate-scaled, centred STFT; tuning re-centring; "
                      "peak-spaced global + per-register candidates; joint "
                      "ordered-tuple Viterbi; de-glitched frames"),
           "params": {k: v for k, v in sorted(vars(a).items())},
           "pitches": pitches, "parts": {}, "frames": {}, "path": {},
           "stats": stats}
    if a.note:
        out["note"] = a.note
    for k, name in enumerate(names):
        path = np.array([tt[k] for tt in seq], dtype=np.int32)
        path = np.where(path == SILENT, -1, path)
        raw_runs = len(runs_of(path))
        if a.deglitch > 0:
            path = deglitch(path, a.deglitch)
        runs_after_deglitch = len(runs_of(path))
        notes = [nt for nt in segments(path, fps, a.t0, min_dur=a.min_dur)
                 if nt["midi"] >= 0]
        notes = refine_onsets(notes, amp_track, fps, a.t0, frac=a.onset_frac)
        # R-02 per-part stage counts. The part's own path is the assignment's
        # decision for every frame; the runs are the note hypotheses, and each
        # filter between them is a stage that can lose a note.
        sung = int((path >= 0).sum())
        stats["per_part"][name] = {
            "range": list(PARTS[name]),
            "raw_runs": raw_runs,                     # hypotheses, as decoded
            "runs_after_deglitch": runs_after_deglitch,
            "runs_under_min_dur": runs_after_deglitch - len(notes),
            "notes": len(notes),
            "sung_frames": sung, "frames": n,
            "active_frames": stats["active_frames"],
            "sung_s": sung / fps,
            "active_s": stats["active_frames"] / fps,
            "note_s": sum(nn["end_s"] - nn["start_s"] for nn in notes),
            "pitches": sorted(set(int(v) for v in path if v >= 0)),
            # None, not NaN: the output JSON is written with allow_nan=False,
            # and a part that never sounds must not break --out.
            "median_midi": float(np.median([v for v in path if v >= 0]))
            if sung else None,
        }
        out["parts"][name] = notes
        out["path"][name] = [int(v) for v in path]
        cf = []
        for t in range(n):
            st = int(path[t])
            if st < 0 or st not in amp_track[t]:
                cf.append(0.0)
            else:
                cf.append(peak_midi(S[t], grid_hz(st, tuning), bin_hz,
                                    a.cents, tuning))
        if not np.all(np.isfinite(cf)):
            raise RuntimeError(f"{name}: non-finite frame pitch")
        out["frames"][name] = [round(v, 4) for v in cf]
        voiced = sum(nn["end_s"] - nn["start_s"] for nn in notes)
        durs = sorted(nn["end_s"] - nn["start_s"] for nn in notes)
        vals = [v for v in path if v >= 0]
        med_dur = durs[len(durs) // 2] if durs else 0
        med_midi = np.median(vals) if vals else float("nan")
        say(f"== {name} [{PARTS[name][0]}-{PARTS[name][1]}] — {len(notes)} "
            f"notes, voiced {voiced:.2f}s of {a.t1 - a.t0:.1f}s, med "
            f"{med_dur:.3f}s, runs {raw_runs}->{len(runs_of(path))}, "
            f"median MIDI {med_midi:.1f}")
        if a.verbose:
            for nt in notes:
                say(f"   m{nt['midi']:3d} {nt['start_s']:8.3f} -> "
                    f"{nt['end_s']:8.3f}")
    say(f"== decoder: max states {stats['max_states']}, "
        f"max tuples {stats['max_tuples']}")
    return out, seq


def annotate(a):
    names = [p for p in PART_ORDER if p in a.parts.split(",")]
    if not names:
        raise SystemExit(f"--parts must name some of {PART_ORDER}")
    ranges = [PARTS[p] for p in names]
    m, t = measure_auto(a, names, ranges)
    say(f"== tuning: {t:+.1f} cents relative to A440 "
        f"(grid {'re-centred' if t else 'left at A440'})")
    return decode(m, a, names, ranges)


def tool_id():
    """This file's own hash, so an output always says which code made it."""
    with open(__file__, "rb") as f:
        return {"file": "scripts/groundtruth/annotate.py",
                "sha256": hashlib.sha256(f.read()).hexdigest()}


def write_csv(out, path):
    """`part,start_s,end_s,midi` — the text form a human corrects."""
    order = [p for p in PART_ORDER if p in out["parts"]]
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["part", "start_s", "end_s", "midi"])
        for p in order:
            for nt in out["parts"][p]:
                w.writerow([p, f"{nt['start_s']:.3f}", f"{nt['end_s']:.3f}",
                            nt["midi"]])


def add_args(ap):
    ap.add_argument("wav"); ap.add_argument("t0", type=float)
    ap.add_argument("t1", type=float)
    ap.add_argument("--parts", default=",".join(PART_ORDER))
    ap.add_argument("--out", default=None, help="annotation JSON")
    ap.add_argument("--csv", default=None, help="per-part notes as CSV")
    ap.add_argument("--note", default=None,
                    help="free text stored in the output's `note` field")
    ap.add_argument("--pan", type=float, default=0.5,
                    help="right channel's weight for a stereo input: 0 = left "
                         "only, 0.5 = mean, 1 = right only")
    ap.add_argument("--bin-hz", type=float, default=2.7,
                    help="FFT bin target; n_fft is sized from the sample rate")
    ap.add_argument("--n-fft", type=int, default=0, help="0 = size from --bin-hz")
    ap.add_argument("--hop", type=int, default=512)
    ap.add_argument("--pad", type=int, default=1, help="grid margin in semitones")
    ap.add_argument("--n-harm", type=int, default=8)
    ap.add_argument("--decay", type=float, default=0.9)
    ap.add_argument("--cents", type=float, default=50.0,
                    help="half-width of each partial's read window")
    ap.add_argument("--white-w", type=int, default=0,
                    help="pitch-axis whitening half-width; 0 = off (it is OFF by\n"
                         "default because it is wrong for chords: see whiten())")
    ap.add_argument("--extra", type=int, default=2,
                    help="global candidate budget = n_parts + extra")
    ap.add_argument("--spacing", type=int, default=3,
                    help="minimum semitone spacing between candidates")
    ap.add_argument("--max-states", type=int, default=9,
                    help="hard cap on candidates per frame (memory bound)")
    ap.add_argument("--max-tuples", type=int, default=4000,
                    help="hard cap on tuples per frame; exceeded = error")
    ap.add_argument("--max-jump", type=int, default=12,
                    help="a part's pitch jump cost saturates at this many semitones")
    ap.add_argument("--silence-rel", type=float, default=0.02)
    ap.add_argument("--carry-decay", type=float, default=0.8)
    ap.add_argument("--carry-min", type=float, default=0.3)
    ap.add_argument("--jump-w", type=float, default=0.35)
    ap.add_argument("--range-w", type=float, default=0.2)
    ap.add_argument("--unvoiced-pen", type=float, default=4.0)
    ap.add_argument("--unexplained-pen", type=float, default=1.0)
    ap.add_argument("--explained-w", type=float, default=1.0)
    ap.add_argument("--unison-pen", type=float, default=2.0)
    ap.add_argument("--allow-crossing", action="store_true",
                    help="let parts cross (the Viterbi's ordered-tuple "
                         "constraint off). R-02 measures what the no-crossing "
                         "assumption costs: the parts are the ASCENDING pitches "
                         "of the moment, so a crossing moves a note to a "
                         "neighbour part — the known error type above.")
    ap.add_argument("--deglitch", type=int, default=8)
    ap.add_argument("--min-dur", type=float, default=0.09)
    ap.add_argument("--onset-frac", type=float, default=0.5)
    ap.add_argument("--tuning", default="auto",
                    help="'auto', or a cents offset relative to A440")
    ap.add_argument("--tuning-min", type=float, default=5.0,
                    help="re-centre only if the estimate exceeds this many cents")
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    return ap


def main(argv=None):
    global FPS_DIAG
    a = add_args(argparse.ArgumentParser(
        description=__doc__.split("\n\n")[0])).parse_args(argv)
    FPS_DIAG = not a.quiet
    out, _ = annotate(a)
    if a.out:
        with open(a.out, "w") as f:
            json.dump(out, f, indent=1, allow_nan=False)
        say("wrote", a.out)
    if a.csv:
        write_csv(out, a.csv)
        say("wrote", a.csv)
    return out


if __name__ == "__main__":
    main()
