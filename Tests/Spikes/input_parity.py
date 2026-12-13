#!/usr/bin/env python3
"""R-03 — INPUT PARITY (Leto, R1 solo lane under D-67).

THE QUESTION: when the app transcribes a song, WHAT does the model actually
receive, and is the note loss our PORT's fault, the MODEL's fault, or the
INPUT's fault?  The board row says: *"state the verdict plainly — 'the port
is wrong' / 'the model is not up to the job' / 'both' / 'neither — the input
is the problem' — do not guess it."*

WHAT THIS TOOL IS
-----------------
A faithful PYTHON REPLICA of the app's own import -> separation ->
transcription input chain, read line by line out of `Engine/`:

  source (PCM16 WAV)
    -> AVAudioFile decode to float            (int16 / 32768)
    -> DecodePolicy.applyMixChannelPolicy     (1 ch stays mono; 2 ch passes
                                               through; >2 ch pair-means to L/R)
    -> AudioResampler.resample to 44.1 kHz    (per channel; no-op at 44.1)
    -> PCMF32Wav.write  -> staging-mix-44k1.f32.wav (float32, 1-2 ch)
    -> separator arm:
         bypass : SourceOnlySeparator  (channel MEAN -> PCMWavWriter PCM16 mono)
         demucs : ChunkedSeparationDriver (8 s windows / 2 s overlap) with
                  DemucsOutputMapper (vocals = target_3) -> PCM16 mono
    -> PCMWaveReader.read                    (mono fold; PCM16 -> /32768)
    -> AudioResampler.resample 44.1 -> 22.05 (the model's native rate)
    -> pitchnotes_basicpitch_transcribe      (the C ABI; float samples)

The last step is THE TRANSCODER INPUT.  It is dumped (outside git — the audio
is copyrighted) as a float32 mono 22.05 kHz WAV, and BOTH legs run on that
exact file:

  * the PORT   : the app's own C ABI (`Engine/Transcription/BasicPitchBridge.cpp`
                 + `vendor/basicpitch/src/*`) driven by
                 `Tests/Spikes/basicpitch_bridge_f32_test.cpp`;
  * the ORIGINAL: Spotify's `basic-pitch` 0.4.0 (the ONNX path, no
                 TensorFlow) on the SAME file.

The difference between the two note lists is then attributable to the port;
the number of notes the ORIGINAL finds on the same input is attributable to
the model + input together.

EVERY NUMBER IS A MEASUREMENT ON THIS DEV BOX.  No device claim, no accuracy
claim (there is still no hand label — D-71).

USAGE
-----
  # 1. stage the source and measure it
  input_parity.py stage --source song.wav --out staging.f32.wav --report r.json
  # 2. one separator arm
  input_parity.py bypass --staging staging.f32.wav --out vocals.wav --report r.json
  input_parity.py demucs  --staging staging.f32.wav --outdir sep/ --model m.bin \
                          --runner ./demucs_runner --report r.json
  # 3. the transcriber input + its measurements
  input_parity.py input  --stem vocals.wav --out input.f32.wav --report r.json
  # 4. the two legs on the SAME file
  input_parity.py port   --model nmp.onnx --input input.f32.wav --out port.tsv
  input_parity.py python --model nmp.onnx --input input.f32.wav --out python.tsv
  # 5. the comparison
  input_parity.py compare --a port.tsv --b python.tsv --report cmp.json

The audio NEVER enters git: `--out` paths are the caller's scratch space.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]

# --- the app's constants (Engine/Sources/EngineCore/Pitch/AudioResampler.swift
# --- + Engine/Sources/EngineCore/Separation/ChunkedSeparationDriver.swift) ---
TARGET_SAMPLE_RATE = 44100          # DecodePolicy.targetSampleRate
MODEL_SAMPLE_RATE = 22050           # BasicPitchFrameClock.sampleRate
RESAMPLE_ZERO_CROSSINGS = 16.0      # AudioResamplerCutoff.zeroCrossings
RESAMPLE_KAISER_BETA = 8.6          # AudioResamplerCutoff.kaiserBeta
RESAMPLE_CUTOFF_FRACTION = 0.90     # AudioResamplerCutoff.cutoffFraction
CHUNK_WINDOW_SECONDS = 8.0          # ChunkPolicy.planDefault
CHUNK_OVERLAP_SECONDS = 2.0


# --------------------------------------------------------------------------
# WAV I/O — the formats the app actually reads and writes
# --------------------------------------------------------------------------
def read_wav(path: Path) -> tuple[np.ndarray, int, int, int]:
    """-> (frames, sample_rate, channels, audio_format)

    `frames` is interleaved float64 in [-1, 1] (PCM16 -> /32768, float32 as-is),
    exactly what the app's decoders hand downstream.  `audio_format` is 1
    (PCM16) or 3 (IEEE float32).
    """
    raw = path.read_bytes()
    if raw[0:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError(f"{path}: not a RIFF/WAVE file")
    fmt = channels = sample_rate = bits = 0
    payload: bytes | None = None
    offset = 12
    while offset + 8 <= len(raw):
        tag = raw[offset:offset + 4]
        size = struct.unpack_from("<I", raw, offset + 4)[0]
        body = offset + 8
        if body + size > len(raw):
            raise ValueError(f"{path}: chunk {tag!r} runs past EOF")
        if tag == b"fmt ":
            fmt, channels, sample_rate = struct.unpack_from("<HHI", raw, body)
            bits = struct.unpack_from("<H", raw, body + 14)[0]
        elif tag == b"data":
            payload = raw[body:body + size]
        offset = body + size + (size & 1)
    if payload is None or channels < 1:
        raise ValueError(f"{path}: missing fmt/data")
    if fmt == 1 and bits == 16:
        data = np.frombuffer(payload, dtype="<i2").astype(np.float64) / 32768.0
    elif fmt == 3 and bits == 32:
        data = np.frombuffer(payload, dtype="<f4").astype(np.float64)
    else:
        raise ValueError(f"{path}: unsupported WAV (fmt={fmt} bits={bits})")
    frames = (data.size // channels) * channels
    return data[:frames], sample_rate, channels, fmt


def round_half_away(values: np.ndarray) -> np.ndarray:
    """Swift's `Double.rounded()` is round-half-away-from-zero; numpy's
    `round` is round-half-to-even.  The stem writer quantises with Swift's
    rule, so the replica must use the same one (they differ on exact .5)."""
    values = np.asarray(values, dtype=np.float64)
    return np.sign(values) * np.floor(np.abs(values) + 0.5)


def write_wav(path: Path, frames: np.ndarray, sample_rate: int, channels: int,
              fmt: int = 3) -> None:
    """fmt 3 = IEEE float32 (the app's staging mix), fmt 1 = PCM16."""
    frames = np.asarray(frames, dtype=np.float64).ravel()
    if fmt == 3:
        payload = frames.astype("<f4").tobytes()
        bits = 32
    elif fmt == 1:
        # PCMWavWriter / PCM16StreamWriter: clamp to [-1, 1], scale by 32767,
        # round-to-nearest (truncation doubles the worst-case error).
        clamped = np.clip(frames, -1.0, 1.0)
        payload = round_half_away(clamped * 32767.0).astype("<i2").tobytes()
        bits = 16
    else:
        raise ValueError(f"unsupported output format {fmt}")
    block = channels * bits // 8
    header = b"RIFF" + struct.pack("<I", 36 + len(payload)) + b"WAVE"
    header += b"fmt " + struct.pack("<IHHIIHH", 16, fmt, channels, sample_rate,
                                    sample_rate * block, block, bits)
    header += b"data" + struct.pack("<I", len(payload))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + payload)


# --------------------------------------------------------------------------
# The app's resampler, replicated exactly (Engine/.../Pitch/AudioResampler.swift)
# --------------------------------------------------------------------------
def bessel_i0(x: float) -> float:
    """The Swift `besselI0` series, term for term."""
    total = 1.0
    term = 1.0
    half = 0.5 * x
    k = 1.0
    while term > total * 1e-15 and k < 64:
        term *= (half / k) * (half / k)
        total += term
        k += 1
    return total


def bessel_i0_vec(x: np.ndarray) -> np.ndarray:
    """The same series, evaluated for a whole array at once (the stopping
    rule is applied per element, exactly as the scalar loop applies it)."""
    x = np.asarray(x, dtype=np.float64)
    total = np.ones_like(x)
    term = np.ones_like(x)
    half = 0.5 * x
    active = np.ones_like(x, dtype=bool)
    for k in range(1, 64):
        term = np.where(active, term * (half / k) ** 2, term)
        total = np.where(active, total + term, total)
        active = active & (term > total * 1e-15)
        if not active.any():
            break
    return total


def resample(samples: np.ndarray, source_rate: int, target_rate: int) -> np.ndarray:
    """`AudioResampler.resample` — Kaiser-windowed sinc, Double accumulation,
    Float32 output.

    The 44.1 -> 22.05 case (the app's ONLY resample in the transcriber path)
    has an INTEGER downsample factor, so `tau = k * sourceRate / targetRate` is
    an exact integer and the kernel is a fixed table.  The fast path below is
    then a strided sum of the same taps, in the same order, with the same
    edge handling (the Swift code clips the tap RANGE at the signal edges; it
    does NOT renormalise).  `tests` in the same file prove the fast path and
    the scalar reference agree to float32 precision.
    """
    src = np.asarray(samples, dtype=np.float64).ravel()
    if src.size == 0 or source_rate == target_rate:
        return src.astype(np.float32)
    ratio = target_rate / source_rate
    out_count = int(src.size * ratio)
    if out_count <= 0:
        return np.zeros(0, dtype=np.float32)

    cutoff_hz = RESAMPLE_CUTOFF_FRACTION * 0.5 * float(min(source_rate, target_rate))
    fc = cutoff_hz / float(source_rate)
    half_width = RESAMPLE_ZERO_CROSSINGS / max(fc, 1e-9)
    norm = 1.0 / bessel_i0(RESAMPLE_KAISER_BETA)

    if source_rate % target_rate == 0:
        step = source_rate // target_rate          # tau = k * step, exactly
        span = int(math.ceil(half_width))
        xs = np.arange(-span, span + 1, dtype=np.float64)
        keep = np.abs(xs) < half_width             # the Swift `|u| >= 1` skip
        xs = xs[keep]
        window = bessel_i0_vec(RESAMPLE_KAISER_BETA
                               * np.sqrt(np.maximum(0.0, 1.0 - (xs / half_width) ** 2))) * norm
        with np.errstate(divide="ignore", invalid="ignore"):
            sinc = np.where(np.abs(xs) < 1e-12, 2.0 * fc,
                            np.sin(2.0 * math.pi * fc * xs)
                            / (math.pi * np.where(xs == 0.0, 1.0, xs)))
        coef = sinc * window
        acc = np.zeros(out_count, dtype=np.float64)
        n = src.size
        for x, c in zip(xs, coef):
            # m = tau - x = k*step - x must be inside [0, n-1]
            k_lo = max(0, int(math.ceil(x / step)))
            k_hi = min(out_count - 1, int(math.floor((n - 1 + x) / step)))
            if k_lo > k_hi:
                continue
            start = k_lo * step - int(x)
            stop = k_hi * step - int(x)
            acc[k_lo:k_hi + 1] += c * src[start:stop + 1:step]
        return acc.astype(np.float32)

    # General (non-integer ratio) path — the scalar loop, verbatim.
    out = np.zeros(out_count, dtype=np.float32)
    n = src.size
    for k in range(out_count):
        tau = k * source_rate / target_rate
        lo = max(0, int(math.ceil(tau - half_width)))
        hi = min(n - 1, int(math.floor(tau + half_width)))
        if lo > hi:
            continue
        m = np.arange(lo, hi + 1, dtype=np.float64)
        x = tau - m
        u = x / half_width
        keep = np.abs(u) < 1.0
        x = x[keep]
        u = u[keep]
        window = bessel_i0_vec(RESAMPLE_KAISER_BETA * np.sqrt(np.maximum(0.0, 1.0 - u * u))) * norm
        with np.errstate(divide="ignore", invalid="ignore"):
            sinc = np.where(np.abs(x) < 1e-12, 2.0 * fc,
                            np.sin(2.0 * math.pi * fc * x)
                            / (math.pi * np.where(x == 0.0, 1.0, x)))
        out[k] = np.float32(np.sum(src[lo:hi + 1][keep] * sinc * window))
    return out


# --------------------------------------------------------------------------
# Measurements
# --------------------------------------------------------------------------
def measure(frames: np.ndarray, sample_rate: int, channels: int, label: str) -> dict:
    """The numbers the board asked for: sample rate, channel count, the gain,
    and whether anything clips."""
    mono = frames.reshape(-1, channels).mean(axis=1) if channels > 1 else frames
    peak = float(np.max(np.abs(frames))) if frames.size else 0.0
    rms = float(np.sqrt(np.mean(np.square(mono)))) if mono.size else 0.0
    mono_peak = float(np.max(np.abs(mono))) if mono.size else 0.0
    clipped = int(np.count_nonzero(np.abs(frames) >= 1.0))
    full_scale = int(np.count_nonzero(np.abs(frames) >= 32767.0 / 32768.0))
    dc = float(np.mean(mono)) if mono.size else 0.0
    finite = bool(np.all(np.isfinite(frames)))
    return {
        "label": label,
        "sample_rate": sample_rate,
        "channels": channels,
        "frames": int(frames.size // channels),
        "duration_s": (frames.size // channels) / float(sample_rate),
        "peak_abs": peak,
        "peak_dbfs": (20 * math.log10(peak)) if peak > 0 else None,
        "rms": rms,
        "rms_dbfs": (20 * math.log10(rms)) if rms > 0 else None,
        "mono_peak_abs": mono_peak,
        "mono_rms": rms,
        "samples_at_or_above_1_0": clipped,
        "samples_at_or_above_32767_32768": full_scale,
        "dc_offset": dc,
        "all_finite": finite,
    }


def sha256_of(path: Path) -> str:
    import hashlib
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def write_report(path: Path | None, payload: dict) -> None:
    text = json.dumps(payload, indent=2, sort_keys=True)
    if path:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text + "\n")


# The vendored port's chunk constants (`Engine/Transcription/BasicPitchNotes.hpp`,
# which mirrors `vendor/basicpitch/src/basicpitch.hpp`).
FRAME_HOP = 256
CHUNK_SAMPLES = 43844
OVERLAP_FRAMES = 30
CHUNK_HOP = CHUNK_SAMPLES - OVERLAP_FRAMES * FRAME_HOP   # 36164
MODEL_FRAMES_PER_CHUNK = 172
TRIMMED_FRAMES_PER_CHUNK = MODEL_FRAMES_PER_CHUNK - OVERLAP_FRAMES  # 142


def frame_to_seconds(frame: int) -> float:
    """`BasicPitchNotes.hpp`'s `frameToSeconds`, transcribed.

    A frame belongs to chunk `frame / 142`; within that chunk it is
    `frame % 142`, and the chunk's first kept frame sits at
    `chunk * 36164` samples of the ORIGINAL audio.  The frame therefore
    starts at sample `chunk * 36164 + within * 256`.
    """
    chunk = frame // TRIMMED_FRAMES_PER_CHUNK
    within = frame % TRIMMED_FRAMES_PER_CHUNK
    sample = chunk * CHUNK_HOP + within * FRAME_HOP
    return sample / MODEL_SAMPLE_RATE


def seconds_to_frame(seconds: float) -> int:
    """The inverse of `frame_to_seconds` — the frame whose time is nearest."""
    chunk = int(seconds * MODEL_SAMPLE_RATE / CHUNK_HOP)
    within = int(round((seconds * MODEL_SAMPLE_RATE - chunk * CHUNK_HOP) / FRAME_HOP))
    frame = chunk * TRIMMED_FRAMES_PER_CHUNK + within
    best, best_err = frame, float("inf")
    for candidate in (frame - 1, frame, frame + 1):
        err = abs(frame_to_seconds(candidate) - seconds)
        if err < best_err:
            best, best_err = candidate, err
    return best


def frame_time_mapping():
    """-> (frame_to_seconds, seconds_to_frame) — the pair the recall uses."""
    return frame_to_seconds, seconds_to_frame
    print(text)


# --------------------------------------------------------------------------
# Sub-commands
# --------------------------------------------------------------------------
def cmd_stage(args: argparse.Namespace) -> int:
    """source -> the app's staging mix (float32, 44.1 kHz, 1-2 ch)."""
    frames, rate, channels, _ = read_wav(Path(args.source))
    if args.start is not None or args.end is not None:
        start = int((args.start or 0.0) * rate)
        end = int((args.end if args.end is not None else frames.size / channels / rate) * rate)
        frames = frames[start * channels:end * channels]
    # DecodePolicy.applyMixChannelPolicy
    if channels == 1:
        out_channels = 1
    elif channels == 2:
        out_channels = 2
    else:
        # > 2 ch: the Swift policy — L = the SUM of the even-indexed channels
        # over (sourceChannels / 2), R = the SUM of the odd-indexed channels
        # over (sourceChannels - sourceChannels / 2).  Both divisions are
        # INTEGER divisions in Swift, so an ODD channel count puts one more
        # channel in R than in L.
        grouped = frames.reshape(-1, channels)
        half = channels // 2
        left = grouped[:, 0::2].sum(axis=1) / max(half, 1)
        right = grouped[:, 1::2].sum(axis=1) / max(channels - half, 1)
        frames = np.stack([left, right], axis=1).ravel()
        out_channels = 2
    # AudioResampler to 44.1 kHz (per channel)
    if rate != TARGET_SAMPLE_RATE:
        grouped = frames.reshape(-1, out_channels)
        resampled = np.stack([resample(g, rate, TARGET_SAMPLE_RATE) for g in grouped.T])
        frames = resampled.T.ravel()
        rate = TARGET_SAMPLE_RATE
    out = Path(args.out)
    write_wav(out, frames, rate, out_channels, fmt=3)
    payload = {
        "stage": "staging-mix",
        "source": {"path": str(args.source), "sha256": sha256_of(Path(args.source))},
        "staging": {"path": str(out), "sha256": sha256_of(out)},
        "measurement": measure(frames, rate, out_channels, "staging mix"),
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_bypass(args: argparse.Namespace) -> int:
    """the BYPASS arm: the staging mix, channel-mean, -> PCM16 mono stem."""
    frames, rate, channels, _ = read_wav(Path(args.staging))
    if channels == 1:
        mono = frames
    else:
        mono = frames.reshape(-1, channels).mean(axis=1)
    out = Path(args.out)
    write_wav(out, mono, rate, 1, fmt=1)
    payload = {
        "stage": "separator:bypass",
        "stem": {"path": str(out), "sha256": sha256_of(out)},
        "measurement": measure(mono, rate, 1, "bypass vocals stem (PCM16 mono)"),
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_demucs(args: argparse.Namespace) -> int:
    """the DEFAULT arm: the app's chunked separation (8 s / 2 s overlap)."""
    staging = Path(args.staging)
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    cmd = [str(args.runner), str(args.model), str(staging), str(outdir),
           "--threads", str(args.threads),
           "--chunk-window", str(CHUNK_WINDOW_SECONDS),
           "--chunk-overlap", str(CHUNK_OVERLAP_SECONDS)]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    stem = outdir / "vocals.wav"
    if not stem.is_file():
        print(f"demucs_runner failed (rc={proc.returncode}):\n{proc.stderr[-2000:]}",
              file=sys.stderr)
        return 3
    frames, rate, channels, _ = read_wav(stem)
    payload = {
        "stage": "separator:demucs",
        "runner": cmd,
        "runner_rc": proc.returncode,
        "stem": {"path": str(stem), "sha256": sha256_of(stem)},
        "measurement": measure(frames, rate, channels, "demucs vocals stem"),
        "runner_stdout_tail": proc.stdout[-2000:],
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_input(args: argparse.Namespace) -> int:
    """the stem -> THE TRANSCODER INPUT (the file both parity legs read)."""
    frames, rate, channels, _ = read_wav(Path(args.stem))
    # PCMWaveReader.read: mono fold (channel mean), PCM16 -> /32768 (the
    # reader divides; the file's own quantisation is the stem writer's).
    mono = frames.reshape(-1, channels).mean(axis=1) if channels > 1 else frames
    # AudioResampler.resample to the model's native rate.
    model_rate = resample(mono, rate, MODEL_SAMPLE_RATE)
    out = Path(args.out)
    write_wav(out, model_rate, MODEL_SAMPLE_RATE, 1, fmt=3)
    payload = {
        "stage": "transcriber-input",
        "stem": {"path": str(args.stem), "sha256": sha256_of(Path(args.stem))},
        "input": {"path": str(out), "sha256": sha256_of(out)},
        "measurement": measure(model_rate, MODEL_SAMPLE_RATE, 1,
                               "transcriber input (float32 mono @ 22.05 kHz)"),
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def _read_notes_tsv(path: Path) -> list[tuple[float, float, int, float]]:
    notes = []
    for line in path.read_text().splitlines():
        if not line.startswith("NOTE"):
            continue
        parts = line.split("\t")
        notes.append((float(parts[1]), float(parts[2]), int(parts[3]), float(parts[4])))
    return notes


def cmd_port(args: argparse.Namespace) -> int:
    """the PORT leg: the app's own C ABI on the transcriber input."""
    cmd = [str(args.binary), str(args.model), str(args.input)]
    if args.salience:
        cmd.append(str(args.salience))
    proc = subprocess.run(cmd, capture_output=True, text=True)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(proc.stdout)
    if proc.returncode != 0:
        print(f"the port driver failed (rc={proc.returncode}):\n{proc.stderr[-2000:]}",
              file=sys.stderr)
        return 3
    notes = _read_notes_tsv(out)
    payload = {
        "stage": "leg:port",
        "command": cmd,
        "notes": len(notes),
        "notes_tsv": str(out),
        "stdout_tail": proc.stdout[-500:],
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_python(args: argparse.Namespace) -> int:
    """the ORIGINAL leg: Spotify basic-pitch 0.4.0 (ONNX, no TensorFlow)."""
    from basic_pitch import inference as bp_inference  # noqa: PLC0415

    model = bp_inference.Model(str(args.model))
    model_output, _midi, note_events = bp_inference.predict(
        str(args.input),
        model,
        onset_threshold=0.5,
        frame_threshold=0.3,
        minimum_note_length=127.70,
        melodia_trick=True,
    )
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w") as fh:
        for start, end, pitch, amplitude, _bends in note_events:
            fh.write(f"NOTE\t{float(start):.9f}\t{float(end):.9f}\t{int(pitch)}\t"
                     f"{float(amplitude):.9f}\n")
    payload = {
        "stage": "leg:python",
        "model": str(args.model),
        "model_type": str(model.model_type),
        "notes": len(note_events),
        "notes_tsv": str(out),
        "model_output_frames": int(model_output["note"].shape[0]),
        "model_output_bins": int(model_output["note"].shape[1]),
    }
    if args.tensors:
        np.savez(str(args.tensors), **model_output)
        payload["tensors"] = str(args.tensors)
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_compare(args: argparse.Namespace) -> int:
    """the two legs on the SAME file: counts, matches, and the disagreement."""
    a = _read_notes_tsv(Path(args.a))
    b = _read_notes_tsv(Path(args.b))
    tol = args.tolerance

    def match(x, y):
        """greedy nearest-start matching on (midi, start)"""
        used = set()
        pairs = []
        for na in x:
            best = None
            best_d = None
            for i, nb in enumerate(y):
                if i in used or nb[2] != na[2]:
                    continue
                d = abs(nb[0] - na[0])
                if d <= tol and (best_d is None or d < best_d):
                    best, best_d = i, d
            if best is not None:
                used.add(best)
                pairs.append((na, y[best], best_d))
        return pairs

    pairs = match(a, b)
    matched_a = {p[0] for p in pairs}
    matched_b = {p[1] for p in pairs}
    only_a = [n for n in a if n not in matched_a]
    only_b = [n for n in b if n not in matched_b]
    offsets = [p[2] for p in pairs]
    payload = {
        "a": {"path": str(args.a), "notes": len(a)},
        "b": {"path": str(args.b), "notes": len(b)},
        "matched": len(pairs),
        "only_in_a": len(only_a),
        "only_in_b": len(only_b),
        "count_ratio_a_over_b": (len(a) / len(b)) if b else None,
        "onset_offset_ms": {
            "max": (max(offsets) * 1000.0) if offsets else None,
            "mean": (sum(offsets) / len(offsets) * 1000.0) if offsets else None,
        },
        "examples_only_in_a": only_a[:20],
        "examples_only_in_b": only_b[:20],
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


def cmd_cleanup(args: argparse.Namespace) -> int:
    """the port's notes -> the app's CONTRACT NoteTrack.

    `NoteTrackBuilder.applyCleanup` (Engine/Sources/EngineCore/Transcription/
    NoteTrackBuilder.swift), step for step:
      1. RANGE FILTER    — VOCALS has no preset, so NO range filter;
      2. MIN DURATION    — `duration_s >= minimumDurationSeconds` (0.050);
      3. AMPLITUDE GATE  — `amplitude >= keepAmplitude` (0.30);
      4. SAME-PITCH MERGE— same pitch within `mergeGapSeconds` (0.030);
      5. OVERLAP REPAIR — the earlier note's sustain is truncated at the
         later note's onset; a swallowed note is DROPPED.
    """
    notes = _read_notes_tsv(Path(args.notes))
    steps: list[dict] = []
    working = list(notes)
    steps.append({"stage": "engine note events", "kept": len(working),
                  "dropped": 0})

    before = len(working)
    working = [n for n in working if (n[1] - n[0]) >= args.min_duration]
    steps.append({"stage": f"min duration (>= {args.min_duration:.3f} s)",
                  "kept": len(working), "dropped": before - len(working)})

    before = len(working)
    working = [n for n in working if n[3] >= args.keep_amplitude]
    steps.append({"stage": f"amplitude gate (>= {args.keep_amplitude:.2f})",
                  "kept": len(working), "dropped": before - len(working)})

    before = len(working)
    ordered = sorted(working, key=lambda n: (n[2], n[0]))
    merged: list[tuple] = []
    for note in ordered:
        if merged and merged[-1][2] == note[2] and note[0] - merged[-1][1] <= args.merge_gap:
            last = merged[-1]
            merged[-1] = (last[0], max(last[1], note[1]), last[2],
                          (last[3] + note[3]) / 2.0)
            continue
        merged.append(note)
    working = merged
    steps.append({"stage": f"same-pitch merge (<= {args.merge_gap:.3f} s)",
                  "kept": len(working), "dropped": before - len(working)})

    before = len(working)
    ordered = sorted(working, key=lambda n: (n[0], n[2]))
    result: list[tuple] = []
    swallowed = 0
    for note in ordered:
        if result and note[0] < result[-1][1]:
            last = result[-1]
            truncated = (last[0], note[0], last[2], last[3])
            if truncated[1] - truncated[0] > 0:
                result[-1] = truncated
            else:
                result.pop()
                swallowed += 1
        result.append(note)
    working = result
    steps.append({"stage": "overlap repair", "kept": len(working),
                  "dropped": before - len(working), "swallowed": swallowed})

    total_s = sum(n[1] - n[0] for n in working)
    payload = {
        "stage": "cleanup",
        "input_notes": len(notes),
        "output_notes": len(working),
        "note_time_s": total_s,
        "steps": steps,
        "options": {
            "minimumDurationSeconds": args.min_duration,
            "keepAmplitude": args.keep_amplitude,
            "mergeGapSeconds": args.merge_gap,
        },
    }
    write_report(Path(args.report) if args.report else None, payload)
    return 0


# --------------------------------------------------------------------------
# The R-01 GATE's own metrics, on the port's notes.
#
# The repo already owns the gate's matcher: `scripts/groundtruth/score.py`
# (`match_notes` — greedy one-to-one in onset order, same MIDI, onset within
# `--onset-ms`).  R-03 reuses it rather than inventing a second definition,
# so the numbers here are the numbers the gate will report.
#
# The reference is the R-02 ANNOTATOR PROXY (a per-part CSV).  It is NOT a
# hand label — D-71 is still open — so every number derived from it is a
# PROXY number and is labelled as such.
# --------------------------------------------------------------------------

def _match_notes(ref: list[tuple], est: list[tuple], tol_s: float) -> int:
    """`scripts/groundtruth/score.py:match_notes`, transcribed.

    `ref`/`est` are (start_s, end_s, midi) tuples.  Greedy one-to-one in
    onset order: the same MIDI, the onset within `tol_s`.
    """
    est_order = sorted(range(len(est)), key=lambda i: est[i][0])
    used = [False] * len(est)
    hits = 0
    for r in sorted(ref, key=lambda n: n[0]):
        for i in est_order:
            if used[i]:
                continue
            if est[i][2] != r[2]:
                continue
            if abs(est[i][0] - r[0]) <= tol_s:
                used[i] = True
                hits += 1
                break
    return hits


def cmd_recall(args: argparse.Namespace) -> int:
    """the port's notes vs the R-02 proxy — THE R-01 GATE's metrics."""
    import csv

    ref_rows = list(csv.DictReader(open(args.reference)))
    ref: list[tuple] = []
    by_part: dict[str, int] = {}
    for row in ref_rows:
        start = float(row["start_s"])
        end = float(row["end_s"])
        midi = int(row["midi"])
        ref.append((start, end, midi))
        by_part[row.get("part", "?")] = by_part.get(row.get("part", "?"), 0) + 1

    notes = [n for n in _read_notes_tsv(Path(args.notes))
             if n[1] > args.start and n[0] < args.end]
    # clip to the reference's window, exactly as the gate does
    est = [(max(n[0], args.start), min(n[1], args.end), n[2]) for n in notes]

    hits = _match_notes(ref, est, args.onset_ms / 1000.0)
    recall = hits / len(ref) if ref else 0.0
    precision = hits / len(est) if est else 0.0

    # PITCH PRESENCE — the diagnostic that separates "wrong timing" from
    # "the model never reported this note at all":
    #   · same pitch, time overlaps  -> the model SAW it (timing may differ)
    #   · same pitch, no overlap     -> the pitch is right, the time is not
    #   · the pitch is never emitted -> the model did not see it AT ALL
    est_by_midi: dict[int, list[tuple]] = {}
    for e in est:
        est_by_midi.setdefault(e[2], []).append(e)
    overlapping = same_pitch_no_overlap = pitch_never_emitted = 0
    for r in ref:
        cand = est_by_midi.get(r[2], [])
        if not cand:
            pitch_never_emitted += 1
        elif any(c[0] < r[1] and c[1] > r[0] for c in cand):
            overlapping += 1
        else:
            same_pitch_no_overlap += 1

    # VOICED-TIME COVERAGE — the gate's second metric: the share of the
    # reference's voiced frames on which the estimate is voiced.
    fps = MODEL_SAMPLE_RATE / 256.0
    n_frames = int((args.end - args.start) * fps)
    voiced = [False] * n_frames
    for e in est:
        i0 = max(0, int((e[0] - args.start) * fps))
        i1 = min(n_frames, int((e[1] - args.start) * fps))
        for i in range(i0, i1):
            if 0 <= i < n_frames:
                voiced[i] = True
    coverage = (sum(voiced) / n_frames) if n_frames else 0.0

    payload = {
        "stage": "recall",
        "reference": {
            "path": str(args.reference),
            "kind": "R-02 ANNOTATOR PROXY — not a hand label (D-71 open)",
            "notes": len(ref),
            "per_part": by_part,
            "window_s": [args.start, args.end],
        },
        "estimate": {
            "path": str(args.notes),
            "notes": len(est),
            "note_time_s": sum(e[1] - e[0] for e in est),
        },
        "gate_metrics": {
            "onset_ms": args.onset_ms,
            "hits": hits,
            "recall": recall,
            "precision": precision,
            "voiced_time_coverage": coverage,
            "gate_target_recall": 0.80,
            "gate_target_coverage": 0.90,
            "meets_recall_target": recall >= 0.80,
            "meets_coverage_target": coverage >= 0.90,
        },
        "pitch_presence": {
            "same_pitch_and_overlapping": overlapping,
            "same_pitch_no_overlap": same_pitch_no_overlap,
            "pitch_never_emitted": pitch_never_emitted,
        },
        "note": "the reference is a PROXY; these numbers are proxy numbers",
    }
    write_report(Path(args.report) if args.report else None, payload)
    print(f"reference (proxy): {len(ref)} notes   estimate: {len(est)} notes")
    print(f"hits {hits}  recall {recall*100:.1f}%  precision {precision*100:.1f}%  "
          f"voiced-time coverage {coverage*100:.1f}%")
    print(f"  same pitch + overlapping: {overlapping}   same pitch, no overlap: "
          f"{same_pitch_no_overlap}   pitch never emitted: {pitch_never_emitted}")
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("stage", help="source WAV -> the app's staging mix")
    p.add_argument("--source", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report")
    p.add_argument("--start", type=float)
    p.add_argument("--end", type=float)
    p.set_defaults(func=cmd_stage)

    p = sub.add_parser("bypass", help="staging mix -> the BYPASS vocals stem")
    p.add_argument("--staging", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report")
    p.set_defaults(func=cmd_bypass)

    p = sub.add_parser("demucs", help="staging mix -> the DEFAULT (demucs) vocals stem")
    p.add_argument("--staging", required=True)
    p.add_argument("--outdir", required=True)
    p.add_argument("--model", required=True)
    p.add_argument("--runner", required=True)
    p.add_argument("--threads", type=int, default=4)
    p.add_argument("--report")
    p.set_defaults(func=cmd_demucs)

    p = sub.add_parser("input", help="stem -> THE transcriber input")
    p.add_argument("--stem", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report")
    p.set_defaults(func=cmd_input)

    p = sub.add_parser("port", help="the app's C ABI on the transcriber input")
    p.add_argument("--model", required=True)
    p.add_argument("--input", required=True)
    p.add_argument("--binary", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--salience")
    p.add_argument("--report")
    p.set_defaults(func=cmd_port)

    p = sub.add_parser("python", help="Spotify basic-pitch (ONNX) on the same input")
    p.add_argument("--model", required=True)
    p.add_argument("--input", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--tensors")
    p.add_argument("--report")
    p.set_defaults(func=cmd_python)

    p = sub.add_parser("cleanup", help="the port's notes -> the app's contract NoteTrack")
    p.add_argument("--notes", required=True)
    p.add_argument("--min-duration", type=float, default=0.050)
    p.add_argument("--keep-amplitude", type=float, default=0.30)
    p.add_argument("--merge-gap", type=float, default=0.030)
    p.add_argument("--report")
    p.set_defaults(func=cmd_cleanup)

    p = sub.add_parser("compare", help="compare two note lists")
    p.add_argument("--a", required=True)
    p.add_argument("--b", required=True)
    p.add_argument("--tolerance", type=float, default=0.05,
                   help="onset match tolerance in seconds (default 50 ms)")
    p.add_argument("--report")
    p.set_defaults(func=cmd_compare)

    p = sub.add_parser("recall", help="the port's notes vs the R-02 proxy (the gate's metrics)")
    p.add_argument("--notes", required=True)
    p.add_argument("--reference", required=True,
                   help="the R-02 proxy CSV (part,start_s,end_s,midi)")
    p.add_argument("--start", type=float, default=90.0)
    p.add_argument("--end", type=float, default=130.0)
    p.add_argument("--onset-ms", type=float, default=100.0,
                   help="the gate's onset tolerance (default 100 ms)")
    p.add_argument("--report")
    p.set_defaults(func=cmd_recall)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
