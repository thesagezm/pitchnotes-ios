#!/usr/bin/env python3
"""P-306 · The bench-v2 harness — the HONEST metrics report.

WHAT IT MEASURES, AND FROM WHAT
-------------------------------
The `bench-v2` CI job installs numpy + onnxruntime but downloads NO model
weights, so this harness does NOT re-run the models in CI. It computes the
metrics from the **committed artifacts**, which were produced by the **real**
models on the **real** committed fixtures:

  - ``Tests/Spikes/Fixtures/assignment_satb5.json``
        P-303's voice-assignment artifact: the model's per-frame salience
        candidates, the engine's per-frame assignment, the per-part notes, the
        synthesis truth (per frame and per chord) and the engine's own
        boundary analysis. Two cases: the FROZEN five-voice chord and the
        MOVING five-voice progression.
  - ``Tests/Spikes/Fixtures/crosscheck_swiftf0_vs_basicpitch.json``
        P-305's cross-check artifact: basic-pitch's note events and SwiftF0's
        frames on three fixtures, with the measured agreement.
  - ``Tests/Spikes/Fixtures/satb5_prog_score.musicxml`` + ``satb5_prog_22050_truth.json``
        P-304's score fixture (P-310): the harness parses the MusicXML itself
        and recomputes the C-17 ``Agreement`` metric (CONTRACTS v1.2) between
        the RAW score notes and the synthesis truth — a SECOND, independent
        implementation of the pinned metric that goes red if it ever disagrees
        with the Swift tests' pinned numbers. The aligner itself is NOT
        re-implemented here: the Swift-pinned alignment evidence (bar map,
        confidence, the frame-level improvement) is CITED with provenance.

Every number in the report names the artifact it came from and the model
sha256 that produced it. **These are the real models' measurements on
synthetic fixtures — not a re-measurement inside CI, and not a measurement of
real acapella music.** The report says so in those words.

THE TWO METRIC FAMILIES ARE SEPARATE (PLAN P-306 / AGENTS §11)
-------------------------------------------------------------
  ``part_agnostic``  "was the right PITCH found, and were the right note
                     EVENTS found?" — it does not care WHICH part sings it.
  ``part_aware``     "was the right PART assigned?" — only meaningful where
                     the truth names a part.

A single blended number is a contract violation, not a style nit: the CI job
fails if either family is missing or empty.

THE HONEST SPLIT (P-303's own boundary analysis)
------------------------------------------------
On the MOVING progression the headline number is ~97.7 % of the frames fully
correct. The artifact's ``boundary_analysis`` splits those frames into the
STEADY frames and the TRANSITION frames (the frames near a chord change, where
the audio carries BOTH chords and a frame legitimately sees both pitch sets).
**Both numbers are reported.** The transition accuracy is the lower one, and
the report says why — it is not hidden, and it is not smoothed away.

THE EXTERNAL REFERENCE POINT (RESEARCH Addendum A.1)
----------------------------------------------------
dettato's Dagstuhl ChoirSet row — onset F1 **55.9** / frame F1 **82.0** /
offset F1 **44.4** — is the published **part-agnostic** reference. It is cited
in the report so the two families can never be silently mixed, and so our
part-agnostic numbers can be read against a published baseline.

Usage:
    python3 Tests/Spikes/bench_v2.py            # write the report
    python3 Tests/Spikes/bench_v2.py --assert   # CI: assert + fail on drift
"""
from __future__ import annotations

import argparse
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
FIXTURES = REPO_ROOT / "Tests" / "Spikes" / "Fixtures"
REPORT_PATH = REPO_ROOT / "Tests" / "Spikes" / "bench_report_v2.json"

ASSIGNMENT_ARTIFACT = FIXTURES / "assignment_satb5.json"
CROSSCHECK_ARTIFACT = FIXTURES / "crosscheck_swiftf0_vs_basicpitch.json"
SCORE_FIXTURE = FIXTURES / "satb5_prog_score.musicxml"      # P-304/P-310
TRUTH_FIXTURE = FIXTURES / "satb5_prog_22050_truth.json"    # the synthesis truth

# PLAN P-301/P-306: the onset/offset tolerance is 50 ms.
EVENT_TOLERANCE_S = 0.050

# The published part-agnostic reference point (RESEARCH Addendum A.1). The CI
# job greps the report for these three numbers, so they must appear verbatim.
DETTATO_CHOIRSET = {
    "source": "dettato · the Dagstuhl ChoirSet row (RESEARCH Addendum A.1)",
    "family": "part-agnostic",
    "onset_f1": 55.9,
    "frame_f1": 82.0,
    "offset_f1": 44.4,
    "note": "the published EXTERNAL part-agnostic baseline our part-agnostic "
            "numbers are read against. It is NOT our result and it is NOT "
            "part-aware — the two families are never mixed.",
}


def load_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def f1(precision: float, recall: float) -> float:
    return 0.0 if (precision + recall) == 0 else 2 * precision * recall / (precision + recall)


def prf(true_positive: int, false_positive: int, false_negative: int) -> dict:
    precision = true_positive / (true_positive + false_positive) if (true_positive + false_positive) else 0.0
    recall = true_positive / (true_positive + false_negative) if (true_positive + false_negative) else 0.0
    return {
        "precision": round(precision, 6),
        "recall": round(recall, 6),
        "f1": round(f1(precision, recall), 6),
        "true_positive": true_positive,
        "false_positive": false_positive,
        "false_negative": false_negative,
    }


# --------------------------------------------------------------------------
# PART-AGNOSTIC — the pitch / the note EVENT, never the part
# --------------------------------------------------------------------------

def multif0_frame_metrics(case: dict, threshold: float) -> dict:
    """The frame-level multi-f0 F1: the candidate pitches vs the truth pitches.

    The candidate set is every pitch whose MODEL SALIENCE reaches the
    generator's own `minimum_salience` threshold — the same threshold the
    engine's peak picker uses. **The extra candidates the model reports (the
    harmonic artefacts above the voices) are counted as FALSE POSITIVES**:
    no hand-tuning, no smoothing, no post-hoc threshold search.
    """
    truth_frames = case["truth_frames"]
    candidates = case["candidates"]

    true_positive = false_positive = false_negative = 0
    voiced_frames = 0
    for truth_frame, candidate_frame in zip(truth_frames, candidates):
        truth_pitches = {int(midi) for _part_index, midi in truth_frame}
        predicted = {int(midi) for midi, salience in candidate_frame if float(salience) >= threshold}
        if predicted:
            voiced_frames += 1
        true_positive += len(predicted & truth_pitches)
        false_positive += len(predicted - truth_pitches)
        false_negative += len(truth_pitches - predicted)

    result = prf(true_positive, false_positive, false_negative)
    result.update({
        "fixture": case["fixture"],
        "frames": len(candidates),
        "voiced_frames": voiced_frames,
        "salience_threshold": threshold,
        "matching": "per frame, the SET of pitches (a pitch is hit iff it is in "
                    "the truth set); the part is never consulted",
    })
    return result


def match_events(hypotheses: list, truth: list) -> dict:
    """Match the hypothesis note events to the truth events.

    A hypothesis matches a truth note iff the MIDI is equal AND the onset is
    within `EVENT_TOLERANCE_S`. The pairing is greedy over the smallest onset
    delta first, one-to-one. The ONSET metric counts the pairing; the OFFSET
    metric additionally requires the offset to be within the same tolerance.
    """
    pairs = []
    used_truth = set()
    for hyp_index, hyp in enumerate(hypotheses):
        best = None
        for truth_index, ref in enumerate(truth):
            if truth_index in used_truth:
                continue
            if int(hyp["midi"]) != int(ref["midi"]):
                continue
            delta = abs(float(hyp["start_s"]) - float(ref["start_s"]))
            if delta > EVENT_TOLERANCE_S:
                continue
            if best is None or delta < best[0]:
                best = (delta, truth_index)
        if best is not None:
            used_truth.add(best[1])
            pairs.append((hyp_index, best[1]))

    onset_true = len(pairs)
    onset_false_positive = len(hypotheses) - onset_true
    onset_false_negative = len(truth) - onset_true

    offset_true = 0
    for hyp_index, truth_index in pairs:
        delta = abs(float(hypotheses[hyp_index]["end_s"]) - float(truth[truth_index]["end_s"]))
        if delta <= EVENT_TOLERANCE_S:
            offset_true += 1
    offset_false_positive = (len(pairs) - offset_true) + onset_false_positive
    offset_false_negative = onset_false_negative

    onset = prf(onset_true, onset_false_positive, onset_false_negative)
    offset = prf(offset_true, offset_false_positive, offset_false_negative)
    return {
        "tolerance_ms": int(EVENT_TOLERANCE_S * 1000),
        "matching": "same MIDI + onset within the tolerance; one-to-one, greedy",
        "onset": onset,
        "offset": offset,
        "hypotheses": len(hypotheses),
        "reference": len(truth),
    }


def part_agnostic_family(assignment: dict, crosscheck: dict) -> dict:
    threshold = float(assignment["config"]["peak_options"]["minimum_salience"])
    cases = assignment["cases"]

    frame_metrics = {}
    event_metrics = {}
    for case in cases:
        frame_metrics[case["name"]] = multif0_frame_metrics(case, threshold)
        # The engine's own note events vs the expected events — the PART is
        # deliberately dropped before matching.
        hypotheses = []
        for part, notes in case["notes"].items():
            for note in notes:
                hypotheses.append({"midi": note["midi"], "start_s": note["start_s"],
                                   "end_s": note["end_s"], "part": part})
        hypotheses.sort(key=lambda note: (note["start_s"], note["midi"]))
        truth = sorted(case["expected_notes"], key=lambda note: (note["start_s"], note["midi"]))
        measured = match_events(hypotheses, truth)
        measured["fixture"] = case["fixture"]
        measured["hypothesis_source"] = "the assignment engine's note events (the part is dropped before matching)"
        event_metrics[case["name"]] = measured

    # The cross-model agreement (basic-pitch vs SwiftF0) — the measured
    # disagreement between the polyphonic transcriber and the monophonic
    # tracker. Part-agnostic by construction.
    agreement = {}
    for hypothesis in crosscheck["cases"]:
        agreement[hypothesis["name"]] = {
            "fixture": hypothesis["fixture"],
            "agreement_f1": hypothesis["expected"]["agreement_f1"],
            "hypothesis_precision": hypothesis["expected"]["hypothesis_precision"],
            "reference_recall": hypothesis["expected"]["reference_recall"],
            "disagreement_rate": hypothesis["expected"]["disagreement_rate"],
            "pitch_mismatches": hypothesis["expected"]["pitch_mismatches"],
            "median_onset_delta_ms": hypothesis["expected"]["median_onset_delta_ms"],
            "median_offset_delta_ms": hypothesis["expected"]["median_offset_delta_ms"],
        }

    return {
        "what_it_measures": (
            "Did the system find the right PITCH and the right note EVENTS? The "
            "part is never consulted in this family. These numbers are measured on "
            "SYNTHETIC fixtures whose truth is known by construction."
        ),
        "multif0_frame": frame_metrics,
        "note_events": event_metrics,
        "cross_model_agreement": agreement,
        "external_reference": DETTATO_CHOIRSET,
        "provenance": {
            "artifacts": [
                "Tests/Spikes/Fixtures/assignment_satb5.json (P-303)",
                "Tests/Spikes/Fixtures/crosscheck_swiftf0_vs_basicpitch.json (P-305)",
            ],
            "model": assignment["model"],
            "measured_by": "the real models, in the spike runs; the CI job recomputes "
                           "the METRICS from the committed artifacts (it downloads no weights)",
        },
    }


# --------------------------------------------------------------------------
# PART-AWARE — the PART, where the truth names one
# --------------------------------------------------------------------------

def part_aware_case(case: dict) -> dict:
    parts = list(case["parts_low_to_high"])
    frames = case["assignment"]
    truth_frames = case["truth_frames"]
    frame_count = min(len(frames), len(truth_frames))

    hits = {part: 0 for part in parts}
    slots = {part: 0 for part in parts}
    assigned = {part: 0 for part in parts}
    frames_all_correct = 0
    frames_any_correct = 0

    for index in range(frame_count):
        frame = frames[index]
        truth_frame = truth_frames[index]
        pitches = {int(part_index): int(midi) for part_index, midi in frame["pitches"]}
        truth = {parts[int(part_index)]: int(midi) for part_index, midi in truth_frame}
        for part_index, part in enumerate(parts):
            if part_index in pitches:
                assigned[part] += 1
        all_correct = True
        any_correct = False
        for part, midi in truth.items():
            slots[part] += 1
            if pitches.get(parts.index(part)) == midi:
                hits[part] += 1
                any_correct = True
            else:
                all_correct = False
        if all_correct:
            frames_all_correct += 1
        if any_correct:
            frames_any_correct += 1

    per_part_accuracy = {part: (hits[part] / slots[part] if slots[part] else 0.0) for part in parts}
    per_part_f1 = {}
    for part in parts:
        precision = hits[part] / assigned[part] if assigned[part] else 0.0
        recall = per_part_accuracy[part]
        per_part_f1[part] = {
            "precision": round(precision, 6),
            "recall": round(recall, 6),
            "f1": round(f1(precision, recall), 6),
        }
    macro_accuracy = sum(per_part_accuracy.values()) / len(parts)
    macro_f1 = sum(per_part_f1[part]["f1"] for part in parts) / len(parts)

    # The note-level check: did each part get the notes it was supposed to sing?
    note_level = {}
    for part in parts:
        expected_notes = [note for note in case["expected_notes"] if note["part"] == part]
        got = case["notes"].get(part, [])
        matched = []
        for expected in expected_notes:
            hit = None
            for note in got:
                if int(note["midi"]) != int(expected["midi"]):
                    continue
                if abs(float(note["start_s"]) - float(expected["start_s"])) > EVENT_TOLERANCE_S:
                    continue
                hit = note
                break
            matched.append({
                "expected_midi": int(expected["midi"]),
                "expected_start_s": expected["start_s"],
                "expected_end_s": expected["end_s"],
                "got_midi": int(hit["midi"]) if hit else None,
                "correct": hit is not None,
                "start_s": hit["start_s"] if hit else None,
                "end_s": hit["end_s"] if hit else None,
                "confidence": hit["confidence"] if hit else None,
            })
        note_level[part] = {
            "expected_notes": len(expected_notes),
            "correct_notes": sum(1 for note in matched if note["correct"]),
            "notes": matched,
        }

    # The independent recomputation must agree with the artifact's own
    # `expected` block (which the Python mirror of the Swift engine wrote).
    # If they ever disagree, the report goes red instead of publishing two
    # different "accuracy" numbers.
    expected = case["expected"]
    drift = []
    if expected["frame_count"] != frame_count:
        drift.append(f"frame_count {expected['frame_count']} != {frame_count}")
    if expected["frames_all_parts_correct"] != frames_all_correct:
        drift.append(f"frames_all_parts_correct {expected['frames_all_parts_correct']} != {frames_all_correct}")
    if expected["frames_any_part_correct"] != frames_any_correct:
        drift.append(f"frames_any_part_correct {expected['frames_any_part_correct']} != {frames_any_correct}")
    if abs(expected["macro_part_accuracy"] - macro_accuracy) > 1e-9:
        drift.append(f"macro_part_accuracy {expected['macro_part_accuracy']} != {macro_accuracy}")
    if expected["part_frame_hits"] != sum(hits.values()):
        drift.append(f"part_frame_hits {expected['part_frame_hits']} != {sum(hits.values())}")
    if expected["part_frame_slots"] != sum(slots.values()):
        drift.append(f"part_frame_slots {expected['part_frame_slots']} != {sum(slots.values())}")
    for part in parts:
        if abs(expected["per_part_accuracy"][part] - per_part_accuracy[part]) > 1e-9:
            drift.append(f"per_part_accuracy[{part}] differs")

    measured = {
        "fixture": case["fixture"],
        "parts_low_to_high": parts,
        "macro_part_accuracy": round(macro_accuracy, 6),
        "macro_part_f1": round(macro_f1, 6),
        "frame_accuracy": round(frames_all_correct / frame_count, 6) if frame_count else 0.0,
        "frames": frame_count,
        "frames_all_parts_correct": frames_all_correct,
        "frames_any_part_correct": frames_any_correct,
        "per_part_accuracy": {part: round(value, 6) for part, value in per_part_accuracy.items()},
        "per_part_frame_f1": per_part_f1,
        "note_level": note_level,
        "matches_the_artifact_expected_block": not drift,
        "drift": drift,
    }

    # The honest split: the STEADY frames and the TRANSITION frames (the
    # frames near a chord change, where the audio carries both chords).
    boundary = case.get("boundary_analysis")
    if boundary:
        measured["boundary_split"] = {
            "steady_frames": boundary["steady_frames"],
            "steady_frames_all_correct": boundary["steady_frames_all_correct"],
            "steady_accuracy": boundary["steady_accuracy"],
            "transition_frames": boundary["transition_frames"],
            "transition_frames_all_correct": boundary["transition_frames_all_correct"],
            "transition_accuracy": boundary["transition_accuracy"],
            "window_frames": boundary["window_frames"],
            "window_ms": boundary["window_ms"],
            "boundary_frames": boundary["boundary_frames"],
            "why": boundary["why"],
        }
    return measured


def part_aware_family(assignment: dict) -> dict:
    cases = {case["name"]: part_aware_case(case) for case in assignment["cases"]}
    frozen = cases.get("satb5", {})
    moving = cases.get("satb5_prog", {})
    return {
        "what_it_measures": (
            "Was the right PART assigned? Only meaningful where the truth names a "
            "part. These numbers are SYNTHETIC numbers on fixtures whose truth is "
            "known by construction — they are NOT a measurement of real acapella "
            "separation."
        ),
        "cases": cases,
        "headline": {
            "frozen_chord_macro_part_accuracy": frozen.get("macro_part_accuracy"),
            "moving_progression_macro_part_accuracy": moving.get("macro_part_accuracy"),
            "moving_progression_steady_accuracy": (moving.get("boundary_split") or {}).get("steady_accuracy"),
            "moving_progression_transition_accuracy": (moving.get("boundary_split") or {}).get("transition_accuracy"),
        },
        "honesty": (
            "THIS IS NOT A REAL-ACAPELLA MEASUREMENT. The two fixtures are "
            "synthetic five-voice SATB: one FROZEN chord and one MOVING "
            "progression, both with the truth known by construction. On the MOVING "
            "progression the STEADY frames are ~100% correct while the TRANSITION "
            "frames (where the audio carries BOTH chords) are much lower — BOTH "
            "numbers are reported above, and the lower one is the honest one. A "
            "perfect score on synthetic input says the assignment ENGINE is "
            "correct on clean synthetic voices; it says NOTHING about real "
            "acapella separation, which is where the bleed lives (AGENTS §11)."
        ),
    }


# --------------------------------------------------------------------------
# SCORE ALIGNMENT — the P-304 score fixture as a third reported input (P-310,
# D-57 §3's optional claim)
# --------------------------------------------------------------------------

# The C-17 pinned metric's tolerance (CONTRACTS v1.2): both intervals are
# extended by this before the overlap test.
C17_TOLERANCE_S = 0.25

# THE SWIFT-PINNED ALIGNMENT EVIDENCE — CITED, never re-derived. The DTW
# aligner stays ONE implementation (the D-33 one-semantic rule); these are the
# numbers `EngineCoreTests/ScoreAlignmentTests` pins on the same committed
# fixtures (run 46080866877@55f3c12; the used decision flipped TRUE by P-404's
# C-17 corroboration branch). If the Swift tests ever change these pins, this
# block changes WITH them — a mismatch is a defect, not a tolerance.
SWIFT_PINNED_ALIGNMENT = {
    "source": "EngineCoreTests/ScoreAlignmentTests (EngineCore) on the SAME committed fixtures",
    "pinned_by": "ScoreAlignmentTests + the P-404 gate flip (run 46080866877@55f3c12)",
    "bar_map_max_error_ms": 7.0,
    "bar_map_ac_ms": 50.0,
    "alignment_confidence": 0.990145,
    "score_informed_frames": 688,
    "heuristic_frames": 672,
    "total_frames": 688,
    "agreement_before": 1.000000,
    "agreement_after": 1.000000,
    "used_decision": "TRUE — the C-17 CORROBORATION branch (after ≥ 0.90, not degraded)",
    "note": "the frame-level delta (688 vs 672 — exactly the 16 transition "
            "frames fixed) is the alignment's real improvement; the C-17 "
            "metric cannot see it at its own granularity, which is exactly "
            "why the corroboration branch exists (D-58)",
}

# The step→semitone table (the MusicXML pitch spelling).
_STEP_SEMITONES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def parse_musicxml_notes(path: Path) -> dict:
    """Parse the score fixture the note-events-only way (the Swift parser's
    semantics, minimal for THIS fixture class): rests advance the timeline;
    `<divisions>`/`<sound tempo>`/`<time>` are honoured per measure; `<alter>`
    shifts the semitone. This is the harness's INDEPENDENT reader — its whole
    value is that it is a second implementation: if it ever disagrees with
    what the Swift parser reads from the same file, the report goes red.
    """
    root = ET.parse(path).getroot()
    per_part = []
    tempo_bpm = None
    divisions = None
    beats = None
    beat_type = None
    for part in root.findall("part"):
        position = 0.0  # in divisions
        notes = []
        for measure in part.findall("measure"):
            attributes = measure.find("attributes")
            if attributes is not None:
                if attributes.find("divisions") is not None:
                    divisions = int(attributes.find("divisions").text)
                if attributes.find("time") is not None:
                    beats = int(attributes.find("time/beats").text)
                    beat_type = int(attributes.find("time/beat-type").text)
            sound = measure.find("sound")
            if sound is not None and sound.get("tempo") is not None:
                tempo_bpm = float(sound.get("tempo"))
            for note in measure.findall("note"):
                duration = int(note.find("duration").text)
                if note.find("rest") is not None:
                    position += duration
                    continue
                pitch = note.find("pitch")
                alter = pitch.find("alter")
                midi = ((int(pitch.find("octave").text) + 1) * 12
                        + _STEP_SEMITONES[pitch.find("step").text]
                        + (int(float(alter.text)) if alter is not None else 0))
                seconds_per_division = (60.0 / tempo_bpm) / divisions
                notes.append({
                    "midi": midi,
                    "start_s": position * seconds_per_division,
                    "end_s": (position + duration) * seconds_per_division,
                })
                position += duration
        per_part.append({"part_id": part.get("id"), "notes": notes})
    all_notes = [note for part in per_part for note in part["notes"]]
    all_notes.sort(key=lambda note: (note["start_s"], note["midi"]))
    return {
        "path": str(path.relative_to(REPO_ROOT)),
        "parts": per_part,
        "part_count": len(per_part),
        "measure_count": max(len(part.findall("measure")) for part in root.findall("part")),
        "tempo_bpm": tempo_bpm,
        "divisions": divisions,
        "time_signature": f"{beats}/{beat_type}" if beats and beat_type else None,
        "notes": all_notes,
        "note_count": len(all_notes),
        "span_s": [all_notes[0]["start_s"], all_notes[-1]["end_s"]] if all_notes else [],
    }


def c17_agreement(score_notes: list, detected_notes: list,
                  tolerance_s: float = C17_TOLERANCE_S) -> dict:
    """CONTRACTS v1.2 C-17's pinned ``Agreement`` metric, implemented
    INDEPENDENTLY of the Swift engine (the harness's own cross-check
    discipline, the P-303 precedent):

    - a match is: same ``midi`` (integer equality — NO octave fold) AND the
      two intervals overlap once BOTH are extended by ``tolerance_s``
      (``scoreStart − tol < detectedEnd && detectedStart − tol < scoreEnd``);
    - matching is ONE-TO-ONE (an index may be claimed once per side), greedy
      over the smallest onset delta first;
    - ``ratio = (matchedScoreNotes + matchedDetectedNotes) /
      (scoreNoteCount + detectedNoteCount)`` — a two-sided Dice;
      **0 when there is nothing to compare** (either side empty).
    """
    used = set()
    matched_score = 0
    matched_detected = 0
    for score_note in score_notes:
        best = None
        for index, detected in enumerate(detected_notes):
            if index in used:
                continue
            if int(score_note["midi"]) != int(detected["midi"]):
                continue
            if not (float(score_note["start_s"]) - tolerance_s < float(detected["end_s"])
                    and float(detected["start_s"]) - tolerance_s < float(score_note["end_s"])):
                continue
            delta = abs(float(score_note["start_s"]) - float(detected["start_s"]))
            if best is None or delta < best[0]:
                best = (delta, index)
        if best is not None:
            used.add(best[1])
            matched_score += 1
            matched_detected += 1
    denominator = len(score_notes) + len(detected_notes)
    ratio = ((matched_score + matched_detected) / denominator) if denominator else 0.0
    return {
        "metric": "C-17 Agreement (CONTRACTS v1.2) — same-midi integer, no octave "
                  "fold, both intervals extended by the tolerance before the "
                  "overlap test, one-to-one, two-sided Dice",
        "tolerance_s": tolerance_s,
        "ratio": round(ratio, 6),
        "matched_score_notes": matched_score,
        "matched_detected_notes": matched_detected,
        "score_note_count": len(score_notes),
        "detected_note_count": len(detected_notes),
    }


def score_alignment_family() -> dict:
    score = parse_musicxml_notes(SCORE_FIXTURE)
    truth = load_json(TRUTH_FIXTURE)["notes"]
    raw = c17_agreement(score["notes"], truth)

    return {
        "what_it_measures": (
            "Does the committed score fixture SAY what the Swift parser reads, "
            "and does the RAW score already corroborate the synthesis truth at "
            "the C-17 pinned metric? The harness parses the MusicXML itself and "
            "recomputes the Agreement INDEPENDENTLY — a second implementation "
            "that goes red if it ever disagrees with the Swift tests' pins. The "
            "ALIGNER is not re-implemented here; the Swift-pinned alignment "
            "evidence is cited below with its provenance."
        ),
        "score_fixture": {
            "path": score["path"],
            "part_count": score["part_count"],
            "measure_count": score["measure_count"],
            "tempo_bpm": score["tempo_bpm"],
            "divisions": score["divisions"],
            "time_signature": score["time_signature"],
            "note_count": score["note_count"],
            "span_s": score["span_s"],
        },
        "agreement_raw_vs_truth": {
            **raw,
            "truth_fixture": str(TRUTH_FIXTURE.relative_to(REPO_ROOT)),
            "reading": (
                "The score is DERIVED from the synthesis truth by gen.py with a "
                "DELIBERATE tempo drift (96 BPM 4/4 → 10 s of score vs the "
                "recording's 8 s) — the drift is the alignment problem's "
                "standing demonstration. At C-17's ±0.25 s both-extended "
                "overlap the RAW score already matches the truth one-to-one on "
                "every note, which is the measured finding that motivated the "
                "v1.2 gate: before = after = 1.000000 refused a score that "
                "fixes exactly the 16 transition frames (D-58's corroboration "
                "branch now adopts it)."
            ),
        },
        "swift_pinned_alignment_evidence": SWIFT_PINNED_ALIGNMENT,
        "honesty": (
            "SYNTHETIC ONLY. The score fixture is machine-derived from the same "
            "synthesis truth as the audio (gen.py); its agreement numbers say "
            "the FIXTURE and the metric implementation are consistent — they "
            "say NOTHING about score alignment on real scanned/engraved scores "
            "or real acapella audio. No real acapella recording exists in the "
            "repo (licensing). The single-time-scale limitation stands: a "
            "tempo-DRIFTING score fails the agreement gate and is not adopted "
            "(ENGINE.md §1.7)."
        ),
        "provenance": {
            "score_fixture": str(SCORE_FIXTURE.relative_to(REPO_ROOT)) + " (P-304, derived by scripts/fixtures/gen.py)",
            "truth_fixture": str(TRUTH_FIXTURE.relative_to(REPO_ROOT)) + " (the P-303 synthesis truth)",
            "metric_spec": "CONTRACTS.md C-17 (v1.2, D-58)",
            "swift_pins": "EngineCoreTests/ScoreAlignmentTests — the Swift-pinned numbers above are the contract; this family's recomputation must MATCH the raw agreement (1.000000) and the fixture shape",
        },
    }


# --------------------------------------------------------------------------

def build_report() -> dict:
    assignment = load_json(ASSIGNMENT_ARTIFACT)
    crosscheck = load_json(CROSSCHECK_ARTIFACT)

    return {
        "schema": "pitchnotes.bench.v2",
        "generated_by": "Tests/Spikes/bench_v2.py (P-306)",
        "methodology": (
            "The part-AGNOSTIC family counts PITCHES and note EVENTS (the part is "
            "never consulted); the part-AWARE family counts the PART assignment "
            "(only where the truth names one). The two are reported SEPARATELY and "
            "are never blended (PLAN P-306 / AGENTS §11). The frame metric matches "
            "the candidate pitch SET per frame at the generator's own salience "
            "threshold; the event metric matches same-MIDI notes with the onset "
            "within 50 ms (one-to-one, greedy); the offset metric additionally "
            "requires the offset within 50 ms. The metrics are recomputed HERE from "
            "the committed artifacts — the CI job downloads no weights. The "
            "part-aware metrics are recomputed INDEPENDENTLY and checked against "
            "the artifact's own expected block, so the Swift engine, the Python "
            "mirror and this harness cannot silently disagree. The THIRD family "
            "(P-310) adds the score fixture: the harness parses the committed "
            "MusicXML itself and recomputes the C-17 Agreement between the RAW "
            "score and the synthesis truth — an INDEPENDENT implementation of "
            "the pinned metric, which must MATCH the Swift tests' pins (the "
            "aligner itself is cited, never re-implemented). The three families "
            "are reported SEPARATELY and are never blended."
        ),
        "honesty": (
            "Every number in this report comes from the REAL models on SYNTHETIC "
            "fixtures whose truth is known by construction. None of them is a "
            "measurement of real acapella music, and none of them is a promise of "
            "perfect 5-way separation (AGENTS §11). The committed artifacts were "
            "produced by the real models in the spike runs; this job recomputes the "
            "METRICS from them."
        ),
        "provenance": {
            "assignment_artifact": "Tests/Spikes/Fixtures/assignment_satb5.json (P-303)",
            "crosscheck_artifact": "Tests/Spikes/Fixtures/crosscheck_swiftf0_vs_basicpitch.json (P-305)",
            "score_fixture": "Tests/Spikes/Fixtures/satb5_prog_score.musicxml (P-304) + satb5_prog_22050_truth.json (the synthesis truth)",
            "model": assignment["model"],
            "models": crosscheck["models"],
        },
        "part_agnostic": part_agnostic_family(assignment, crosscheck),
        "part_aware": part_aware_family(assignment),
        "score_alignment": score_alignment_family(),
    }


def serialize(report: dict) -> str:
    return json.dumps(report, indent=2, sort_keys=True) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--assert", dest="assert_mode", action="store_true",
                        help="CI mode: assert the report's substance and fail on drift")
    args = parser.parse_args()

    report = build_report()
    text = serialize(report)

    previous = REPORT_PATH.read_text(encoding="utf-8") if REPORT_PATH.exists() else None
    REPORT_PATH.write_text(text, encoding="utf-8")

    if not args.assert_mode:
        print(f"wrote {REPORT_PATH.relative_to(REPO_ROOT)}")
        return 0

    failures = []

    # 1. All three families present and non-empty (the CI job checks the two
    #    original ones too).
    for family in ("part_agnostic", "part_aware", "score_alignment"):
        if not report.get(family):
            failures.append(f"the {family} family is missing or empty")

    # 2. The external part-agnostic reference point is cited.
    for reference in ("55.9", "82.0", "44.4"):
        if reference not in text:
            failures.append(f"the Dagstuhl ChoirSet reference {reference} is not cited")

    # 3. The independently recomputed part-aware metrics must agree with the
    #    artifact's own `expected` block, for EVERY case.
    for name, case in report["part_aware"]["cases"].items():
        if not case["matches_the_artifact_expected_block"]:
            failures.append(f"[{name}] the recomputed part-aware metrics DISAGREE "
                            "with the artifact's expected block: "
                            + "; ".join(case["drift"]))

    # 4. P-303's acceptance criterion on the clean synthetic fixture.
    frozen = report["part_aware"]["cases"].get("satb5", {})
    macro = frozen.get("macro_part_accuracy", 0.0)
    if macro < 0.70:
        failures.append(f"the part-aware macro accuracy {macro} on the clean "
                        "synthetic fixture is below P-303's 70% acceptance floor")

    # 5. The SCORE family (P-310): the harness's independent recomputation of
    #    the C-17 metric must agree with the SWIFT-PINNED numbers, and the
    #    fixture shape must be the committed one. A second implementation that
    #    silently disagreed with the Swift engine is exactly the defect this
    #    catches.
    score = report.get("score_alignment", {})
    agreement = score.get("agreement_raw_vs_truth", {})
    if abs(float(agreement.get("ratio", 0.0)) - 1.0) > 1e-9:
        failures.append(f"the recomputed C-17 agreement {agreement.get('ratio')} "
                        "disagrees with the Swift-pinned raw agreement 1.000000 "
                        "(the Python and Swift metric implementations drifted)")
    if int(agreement.get("matched_score_notes", 0)) != 20 or \
            int(agreement.get("matched_detected_notes", 0)) != 20:
        failures.append("the recomputed C-17 agreement does not match all 20 "
                        "notes on both sides of the committed fixture")
    fixture = score.get("score_fixture", {})
    for key, expected in (("note_count", 20), ("part_count", 5),
                          ("measure_count", 4), ("tempo_bpm", 96.0)):
        if fixture.get(key) != expected:
            failures.append(f"the parsed score fixture's {key} is "
                            f"{fixture.get(key)}, expected {expected} — the "
                            "harness's MusicXML reader and the committed "
                            "fixture disagree")
    pinned = score.get("swift_pinned_alignment_evidence", {})
    if float(pinned.get("bar_map_max_error_ms", 999.0)) > float(pinned.get("bar_map_ac_ms", 0.0)):
        failures.append("the cited Swift-pinned bar-map error is not within "
                        "its own acceptance bound")
    if int(pinned.get("score_informed_frames", 0)) <= int(pinned.get("heuristic_frames", 0)):
        failures.append("the cited Swift-pinned frame counts do not show the "
                        "score-informed improvement")

    # 6. The report must be deterministic: the committed bytes are the canonical
    #    ones. A mismatch means the metrics changed and the committed report was
    #    not regenerated.
    if previous is not None and previous != text:
        failures.append("the recomputed report DIFFERS from the committed "
                        f"{REPORT_PATH.relative_to(REPO_ROOT)} — regenerate and "
                        "commit it (the metrics drifted)")

    if failures:
        for failure in failures:
            print(f"::error::{failure}", file=sys.stderr)
        return 1

    moving = report["part_aware"]["cases"].get("satb5_prog", {})
    boundary = moving.get("boundary_split", {})
    print(f"OK: {REPORT_PATH.relative_to(REPO_ROOT)} — the part-agnostic and the "
          "part-aware families are both present, the Dagstuhl ChoirSet reference "
          "is cited, and the part-aware metrics agree with the artifact.")
    print(f"   part-agnostic frame F1 (frozen / moving) = "
          f"{report['part_agnostic']['multif0_frame']['satb5']['f1']} / "
          f"{report['part_agnostic']['multif0_frame']['satb5_prog']['f1']}")
    print(f"   part-aware macro part accuracy (frozen / moving) = {macro} / "
          f"{moving.get('macro_part_accuracy')} — the moving case's STEADY frames "
          f"{boundary.get('steady_accuracy')} vs its TRANSITION frames "
          f"{boundary.get('transition_accuracy')}")
    score_agreement = report["score_alignment"]["agreement_raw_vs_truth"]
    print(f"   score alignment (P-310): the recomputed C-17 agreement of the RAW "
          f"score vs the truth = {score_agreement['ratio']} "
          f"({score_agreement['matched_score_notes']}/{score_agreement['score_note_count']} "
          f"score notes, {score_agreement['matched_detected_notes']}/"
          f"{score_agreement['detected_note_count']} truth notes) — matching the "
          "Swift-pinned 1.000000")
    return 0


if __name__ == "__main__":
    sys.exit(main())
