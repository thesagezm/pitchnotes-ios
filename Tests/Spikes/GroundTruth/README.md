# Tests/Spikes/GroundTruth — R-01 reference material

**There is NO ground truth yet.** What is committed here is a MACHINE FIRST
PASS at a reference for one 40-second excerpt of a real recording, plus the
hashes that identify that excerpt exactly. **No listener has checked a note
in it.** The R1 gate — note recall ≥ 0.80 at ±50 cents / ±100 ms onset
tolerance, voiced-time coverage ≥ 0.90, per part — **cannot be computed
until a human corrects this file or replaces it.** It must not be scored
against as if it were a reference.

The audio is copyrighted and is NOT in git. Only its description and hashes
are (`sources.blake3`, `sources.sha256`).

## The excerpt

| | |
|---|---|
| Recording | `Shower Power – Spirit Of God.flac` — 19,275,093 B, FLAC 44.1 kHz stereo 16-bit, 201.404 s |
| BLAKE3 | `8a15a70461c57a1688dbe994832d98833ff2cdb01cca1976125414e20baaa5a8` |
| Excerpt | **90.000 – 130.000 s**, samples 3,969,000 – 5,733,000 at 44,100 Hz |
| Parts | the five male parts BASS / BARITONE / BARITENOR / T2 / T1 |
| Tuning | the recording sings **+16 cents sharp of A440** (per balance +13.9 … +17.0); pitches are reported relative to that, i.e. as sung |

The second recording on the dev box, `Shower Power – The Journey.flac`
(27,002,425 B, 261.199 s), is hashed but not annotated.

Why this excerpt: a continuous, dense five-part section. Neither recording
has a quiet passage anywhere — no 10-second block is more than 6 dB below
the median — so an excerpt with rests could not be chosen from them, and
**whether a part is rested correctly cannot be tested on this material.**

## The files

| File | What |
|---|---|
| `spirit_of_god_90-130_proxy.csv` | **the file to correct.** One row per note: `part,start_s,end_s,midi,support` |
| `spirit_of_god_90-130_proxy.json` | the same plus per-frame pitch tracks, parameters, provenance and the `reliability` block. `frames[part]` is one fractional MIDI number per frame; **0.0 means no pitch** (16–46 frames per part, each run at most 81 ms — all left behind by de-glitching, none a rest) |
| `sources.blake3`, `sources.sha256` | hashes of the two recordings and of three derived working files. `sha256sum -c sources.sha256` next to the audio; the FLACs are not in git |

Times are seconds from the start of the recording.

## Why it is not ground truth — measured, not assumed

The recording is a wide stereo mix: its two channels correlate only 0.44.
They are two balances of the same performance, so the same tracker was run
on each separately. A note that is real should survive a change of balance.
Environment: Linux dev box, Python 3.12, numpy 2.5, no model. **None of
these are device numbers, and none is an accuracy** — there is nothing to be
accurate against.

| Left channel vs right channel | ALL | BASS | BARITONE | BARITENOR | T2 | T1 |
|---|---|---|---|---|---|---|
| notes that match (same MIDI, onset within 100 ms) | 127 of 402 / 357 | 30 of 56 / 55 | 17 of 77 / 68 | 12 of 83 / 55 | 24 of 77 / 78 | 44 of 109 / 101 |
| note F1 between the channels | **0.335** | 0.541 | 0.234 | 0.174 | 0.310 | 0.419 |
| part-frames, both voiced: same pitch **and** part | **58%** | 76% | 52% | 42% | 60% | 59% |
| … same pitch under ANOTHER part's label | 12% | 4% | 11% | 31% | 10% | 6% |
| … a different pitch | 30% | 21% | 37% | 28% | 30% | 34% |

The same code finds 19 of the 20 notes of the clean synthetic progression
fixtures (`scripts/groundtruth/regress.py`). So the arithmetic is right and
the gap is the real recording. What the split shows about it:

- **Inner voices swap labels.** Parts are assigned as the ascending pitches
  of the moment. When voices cross or one drops out, a note moves to a
  neighbouring part: for baritenor, 31% of the time.
- **Pitch itself is unstable in 30% of part-frames**, most in baritone and
  the tenors; the bass is the stable part.
- **Smoothing is not the answer.** Across `jump_w` 0.35 … 1.5 the agreement
  between the channels does not move (0.334 … 0.335). The defaults were left
  alone rather than tuned on a musical prior.

## What is in the proxy

346 notes over 40 s: BASS 59 (MIDI 36–58), BARITONE 73 (46–62), BARITENOR
51 (52–65), T2 66 (57–71), T1 97 (60–77). Median note 0.28 s, longest 6.5 s.

- **`support`** — in how many of the FOUR other mix balances (left, ¼, ¾,
  right) a note of the same part, same MIDI and an onset within 100 ms
  exists. 0–4. It is where to start listening; it is not a verdict. A note
  that is wrong the same way in every balance has support 4.

  | support | 0 | 1 | 2 | 3 | 4 |
  |---|---|---|---|---|---|
  | notes | 27 | 38 | 116 | 66 | 99 |

  19% (65 notes) reappear in at most one other balance, 34% (116) in two,
  and 48% (165) in at least three.

- **No part rests.** The decoded path is voiced in all 3446 frames of every
  part; the notes cover 39.0–39.4 s of the 40 s, the rest being runs shorter
  than `min-dur` (frames, not notes). The tracker has no notion of a rested
  part beyond a −34 dB energy gate, and this recording never gets that
  quiet. Expect notes held through breaths.
- **A repeated pitch is one note.** A pitch re-articulated without a frame
  of another pitch between the two is never split. This is also the single
  miss on the synthetic fixture.

## Correcting it — the part of R-01 that needs ears

1. Listen to the excerpt and edit `spirit_of_god_90-130_proxy.csv` in any
   text editor or spreadsheet: delete wrong rows, add missing ones, fix
   `midi`, adjust `start_s` / `end_s`. Keep `part` one of the five names,
   times in seconds from the start of the recording. The `support` column
   may be kept, changed or dropped.
2. Start with the 65 notes of support ≤ 1 (19%), then the 116 of support 2.
3. Check rests: split or end notes at breaths.
4. Score anything against the result:

   ```bash
   python3 scripts/groundtruth/score.py corrected.csv estimate.json
   ```

   Note level: same MIDI, onset within 100 ms, one-to-one. Frame level:
   F1@50c, with `coverage` = the share of the reference's voiced frames
   covered within 50 cents — the gate's voiced-time coverage.

If correcting this is slower than labelling from scratch, label from
scratch. The proxy's only claim is that it is a starting point.

## Regenerating

```bash
ffmpeg -i "<Spirit Of God>.flac" -map 0:a -t 130 -sample_fmt s16 -ar 44100 spirit_0_130_stereo.wav
python3 scripts/groundtruth/support.py spirit_0_130_stereo.wav 90 130 \
    --out spirit_of_god_90-130_proxy.json --csv spirit_of_god_90-130_proxy.csv \
    --note "UNVALIDATED machine first pass — not ground truth" \
    --provenance provenance.json
```

Run from the repository root, with the audio outside it. 38 s and 338 MB
peak RSS on the dev box (five balances, one at a time). The committed CSV
was regenerated from the committed tool and matched row for row, so the
result is reproducible. The JSON records the SHA-256 of the `annotate.py`
that made it; the committed proxy's is `ad2824a`'s. The method, every
measured parameter and the limits are in that file's docstring.
