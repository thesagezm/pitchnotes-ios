import SwiftUI
import PitchLogic
import EngineCore

// SessionHighwayView (L-619) — the LEARNER SESSION'S SCROLLING NOTE HIGHWAY
// + LIVE PITCH TRACE: the visible gap the human named ("the graded session
// does not look like Smule or Simply Sing — is that the plan?").
//
// THE GEOMETRY IS THE APP'S ONE GEOMETRY, NOT A SECOND ONE:
//   · the layout is `PianoRollLayout` (the same struct the per-part piano
//     roll draws with) built by `SessionHighway.layout` from the TUNER'S
//     tokens (90 px/s, the playhead fixed at 30% of the width);
//   · the live trace's colors are the tuner's own (`TunerRibbonView.color`)
//     and its states are `RibbonMapper`'s — one mapping in the app;
//   · the bars' colors are the session's own marker classes (hit / miss /
//     silent / still open) — the same classes the markers row and the
//     results heatmap use.
//
// THE HONESTY (AGENTS §11):
//   · an unvoiced frame is a GAP in the line — the trace never draws a
//     pitch the singer did not produce;
//   · a note the singer never touched stays an EMPTY (hollow) bar, and a
//     note sung out of tolerance stays a miss-coloured bar;
//   · the canvas is decorative for VoiceOver — the per-note verdicts are
//     ALSO published as text by the markers row below it, so nothing is
//     carried by color or by pixels alone.

struct SessionHighwayView: View {

    /// The reference notes (the bars) — the transformed view axis.
    let notes: [SessionHighway.HighwayNote]
    /// The live pitch trace (the singer's line).
    let trace: [SessionHighway.TracePoint]
    /// Where the playhead is (the reference's "now").
    let playheadT: Double
    /// The demo marker (the synthetic stream is labelled, never passed off
    /// as a human singer).
    let isDemo: Bool

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                draw(&context, size: size)
            }
        }
        .frame(height: 240)
        .background(Color.pnSurface, in: RoundedRectangle(cornerRadius: Token.Radius.card))
        .overlay(alignment: .topTrailing) { legend }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: - The drawing

    private func draw(_ context: inout GraphicsContext, size: CGSize) {
        let range = SessionHighway.visibleCentsRange(notes: notes)
        let layout = SessionHighway.layout(playheadT: playheadT,
                                           viewportWidth: size.width,
                                           viewportHeight: size.height,
                                           centsRange: range)
        drawGrid(&context, layout)
        drawNotes(&context, layout)
        drawTrace(&context, layout)
        drawPlayhead(&context, layout)
    }

    /// The semitone gridlines; the octave (C) lines heavier and labeled —
    /// the tuner's grid (UX §3.3), on the roll's layout.
    private func drawGrid(_ context: inout GraphicsContext, _ layout: PianoRollLayout) {
        let lowMidi = Int(layout.visibleCentsRange.lowerBound / 100) - 1
        let highMidi = Int(layout.visibleCentsRange.upperBound / 100) + 1
        let labelX = layout.viewportWidth * SessionHighway.playheadFraction + 8
        for midi in max(0, lowMidi)...min(127, highMidi) {
            let lineY = layout.y(forCents: Double(midi) * 100)
            guard lineY >= -2, lineY <= layout.viewportHeight + 2 else { continue }
            let isOctave = midi % 12 == 0
            var path = Path()
            path.move(to: CGPoint(x: 0, y: lineY))
            path.addLine(to: CGPoint(x: layout.viewportWidth, y: lineY))
            context.stroke(path,
                           with: .color(isOctave ? Color.pnTextSecondary.opacity(0.45) : Color.pnTrack),
                           lineWidth: isOctave ? 1.5 : 0.75)
            if isOctave {
                context.draw(
                    Text(PitchMath.noteName(forMidi: midi))
                        .font(.caption2)
                        .foregroundColor(Color.pnTextSecondary),
                    at: CGPoint(x: labelX, y: lineY - 9),
                    anchor: .leading)
            }
        }
    }

    /// The reference notes as bars, coloured by their live verdict.
    private func drawNotes(_ context: inout GraphicsContext, _ layout: PianoRollLayout) {
        let barHeight = max(layout.pixelsPerSemitone * 0.8, 3)
        for note in notes {
            let x = layout.x(forTime: note.start_s)
            let width = max((note.end_s - note.start_s) * layout.pixelsPerSecond, 3)
            guard x + width >= 0, x <= layout.viewportWidth else { continue }
            let y = layout.y(forCents: note.absoluteCents) - barHeight / 2
            let path = Path(roundedRect: CGRect(x: x, y: y, width: width, height: barHeight),
                            cornerRadius: 4)
            switch note.marker {
            case .hit:
                context.fill(path, with: .color(Color.inTune.opacity(0.85)))
            case .miss:
                context.fill(path, with: .color(Color.flat.opacity(0.8)))
            case .silent:
                // HOLLOW: the singer was never there — the bar is empty, not
                // painted (D-54's posture applied to the picture).
                context.stroke(path, with: .color(Color.unvoiced), lineWidth: 2)
            case nil:
                context.fill(path, with: .color(Color.referenceBar.opacity(0.7)))
            }
        }
    }

    /// The live pitch trace — the singer's line, in the tuner's conventions:
    /// merged same-state runs, dashed when the confidence is low, and a GAP
    /// wherever the singer was silent.
    private func drawTrace(_ context: inout GraphicsContext, _ layout: PianoRollLayout) {
        var runPath: Path?
        var runState: RibbonState = .unvoiced
        var runLow = false
        var lastPoint: CGPoint?

        func flushRun() {
            if let path = runPath {
                let styled = StrokeStyle(lineWidth: 2.5, lineCap: .round,
                                         dash: runLow ? [5, 3] : [])
                context.stroke(path,
                               with: .color(TunerRibbonView.color(for: runState)),
                               style: styled)
            }
            runPath = nil
        }

        for point in trace {
            guard let cents = point.cents else {
                flushRun() // unvoiced → the line breaks (never interpolated)
                lastPoint = nil
                continue
            }
            let p = CGPoint(x: layout.x(forTime: point.t), y: layout.y(forCents: cents))
            if lastPoint == nil || point.state != runState || point.lowConfidence != runLow {
                flushRun()
                runState = point.state
                runLow = point.lowConfidence
                var path = Path()
                if let last = lastPoint { path.move(to: last) }
                path.addLine(to: p)
                runPath = path
            } else {
                runPath?.addLine(to: p)
            }
            lastPoint = p
        }
        flushRun()
    }

    /// The playhead — fixed at the tuner's 30% anchor.
    private func drawPlayhead(_ context: inout GraphicsContext, _ layout: PianoRollLayout) {
        let x = layout.viewportWidth * SessionHighway.playheadFraction
        var path = Path()
        path.move(to: CGPoint(x: x, y: 0))
        path.addLine(to: CGPoint(x: x, y: layout.viewportHeight))
        context.stroke(path, with: .color(Color.pnTextSecondary.opacity(0.6)), lineWidth: 1)
    }

    // MARK: - The legend (colors never carry meaning alone)

    private var legend: some View {
        HStack(spacing: Token.Spacing.s2) {
            legendItem("Reference", Color.referenceBar)
            legendItem("Hit", Color.inTune)
            legendItem("Miss", Color.flat)
            legendItem("Not sung", Color.unvoiced)
        }
        .font(.caption2)
        .padding(Token.Spacing.s2)
        .background(.thinMaterial, in: Capsule())
    }

    private func legendItem(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).foregroundStyle(Color.pnTextSecondary)
        }
    }

    // MARK: - The spoken summary (the canvas itself is not accessible)

    private var accessibilitySummary: String {
        if isDemo {
            return "Scrolling note highway. The trace is a synthetic demo singer, not a human."
        }
        let hits = notes.filter { if case .hit = $0.marker { return true } else { return false } }.count
        let misses = notes.filter { if case .miss = $0.marker { return true } else { return false } }.count
        let silent = notes.filter { if case .silent = $0.marker { return true } else { return false } }.count
        return "Scrolling note highway with the live pitch trace. \(hits) hit, \(misses) missed, \(silent) not sung."
    }
}
