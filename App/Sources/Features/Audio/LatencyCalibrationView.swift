import SwiftUI
import PitchLogic

// LatencyCalibrationView (L-627 — the human's device trip, item 7.5).
//
// THE HUMAN'S WORDS: *"tolerance, octaves, grade weights, guide and timing
// work but… latency calibration does not work neither in settings nor in
// learn tab"*. **THEY WERE RIGHT, AND THE ROOT CAUSE IS WORSE THAN A BROKEN
// WIDGET:**
//
//   · `LatencyCalibration` (PitchLogic) has `load` / `save` / `clear` and
//     the SESSION READS IT (`LearnSessionModel.refreshLatency`,
//     `SessionLauncherView`'s badge) — but **nothing in `App/**` ever WROTE
//     it**: there was no control anywhere, so the calibration could never
//     exist on the device.
//   · The tuner carried a `LatencyStubRow` — a **DISABLED** slider on a
//     DIFFERENT store (`@AppStorage("latencyCompensationMs")`, which the
//     session never reads) labelled "Stub — real loopback calibration ships
//     in M4". M4 shipped; the stub stayed.
//   · Settings → Audio carried a STATIC row ("stub lives in the tuner
//     today") that was not a control at all.
//
// **THIS FILE IS THE REAL CONTROL.** It writes the store the session reads
// (`LatencyCalibration.defaultsKey`), so the number the user sets is the
// number the grader applies — the C-20 §4 sign is unchanged: **≥ 0 = the
// live path is LATE by that much** (the grader compares the frame at `t`
// against the reference at `t − offset`).
//
// THE LOOPBACK MEASUREMENT: the pure core exists (`LoopbackCalibrator`),
// but a loopback needs the app to EMIT a click and HEAR it on the mic
// while the mic is capturing — a device-level procedure that is NOT
// implemented in the app yet. **The UI says so plainly** (it offers the
// manual offset, which is the source that always wins — UX §12.3) rather
// than shipping a button that cannot work.
//
// THE HONEST STATES (never a fake number):
//   · no calibration      → "not calibrated — grading assumes no delay"
//   · a manual offset     → "manual (+N ms)" — the user's number, applied
//   · a loopback on ANOTHER route → "route changed — recalibrate" and the
//     applied offset is 0 (the resolver's rule, unchanged).

/// The latency calibration's runtime state (read once, written on change).
@MainActor
final class LatencyCalibrationModel: ObservableObject {

    /// The applied offset in milliseconds (0 when there is no calibration).
    @Published private(set) var appliedOffset_ms: Int = 0
    /// The badge for the CURRENT route (the resolver's own words).
    @Published private(set) var badge: LatencyResolver.Badge = .uncalibrated
    /// The manual offset the user is editing (NOT applied until they commit).
    @Published var manualOffset_ms: Int = 0
    /// Is there a stored calibration at all?
    @Published private(set) var hasStoredCalibration = false

    func load() {
        let stored = LatencyCalibration.load()
        hasStoredCalibration = stored != nil
        manualOffset_ms = stored?.offset_ms ?? 0
        refreshBadge()
    }

    /// The resolver's own decision for the current route (one implementation —
    /// the session's badge and this screen can never disagree).
    func refreshBadge() {
        let resolved = LatencyResolver.resolve(
            stored: LatencyCalibration.load(),
            currentRouteID: AudioSessionController.currentRouteID)
        appliedOffset_ms = resolved.offset_ms
        badge = resolved.badge
    }

    /// Saves the user's manual offset. **A manual calibration WINS over any
    /// loopback measurement** (UX §12.3) and persists across route changes
    /// (the user set it; the user owns it).
    func saveManualOffset(_ milliseconds: Int) {
        let clamped = max(0, min(milliseconds, 300))
        let calibration = LatencyCalibration(offset_ms: clamped,
                                             source: .manual,
                                             routeID: AudioSessionController.currentRouteID)
        calibration.save()
        manualOffset_ms = clamped
        hasStoredCalibration = true
        refreshBadge()
    }

    /// Clears the calibration — the honest zero ("not calibrated"), never a
    /// stale number left behind.
    func reset() {
        LatencyCalibration.clear()
        manualOffset_ms = 0
        hasStoredCalibration = false
        refreshBadge()
    }
}

/// The shared control — used in the Learn tab (the tuner) AND in Settings,
/// so the two can never drift apart.
struct LatencyCalibrationControls: View {

    @StateObject private var model = LatencyCalibrationModel()
    /// The offset the user is editing; committed with the Apply button (and
    /// on the slider's release).
    @State private var draft_ms: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            Text("Latency: \(model.badge.label)")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .accessibilityLabel("Latency calibration state: \(model.badge.label)")

            // THE PLAIN SLIDER, WITH THE END CAPTIONS AS OUR OWN TEXT.
            // (The `minimumValueLabel:`/`maximumValueLabel:` overload does
            // NOT compile here: its `ValueLabel` generic is inferred as
            // `() -> Text` — a closure type — which cannot conform to
            // `View`. CI proved it (run 47293624288). The repo's own idiom
            // everywhere else is `Slider(value:in:)` plus a caption, so
            // this matches the surrounding code.)
            HStack {
                Text("0 ms").font(Token.Fonts.caption)
                Slider(value: $draft_ms, in: 0...300, step: 5)
                    .accessibilityLabel("Manual latency offset")
                    .accessibilityValue("\(Int(draft_ms)) milliseconds")
                Text("300 ms").font(Token.Fonts.caption)
            }

            HStack {
                Text("Manual offset: \(Int(draft_ms)) ms")
                    .font(Token.Fonts.caption)
                Spacer()
                Button("Apply") { model.saveManualOffset(Int(draft_ms)) }
                    .buttonStyle(.bordered)
                    .accessibilityHint("Saves this offset. The grader applies it to every session on this device.")
                Button("Reset") {
                    model.reset()
                    draft_ms = 0
                }
                .buttonStyle(.borderless)
                .disabled(!model.hasStoredCalibration)
                .accessibilityHint("Removes the calibration — grading falls back to assuming no delay.")
            }

            Text("The sound leaves the speaker and reaches the microphone late, so your voice is heard after the note you were aiming at. A positive offset corrects that. It is saved on this device only and is applied to every session.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
            Text("An automatic loopback measurement (the app plays a click and listens for it) is not implemented yet — this manual offset is the honest way to set it today.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
        .onAppear {
            model.load()
            draft_ms = Double(model.manualOffset_ms)
        }
    }
}

/// Settings → Audio → Latency calibration (the real page — the old Audio
/// row was a static label that promised a control that did not exist).
struct LatencyCalibrationScreen: View {
    var body: some View {
        Form {
            Section("Latency calibration") {
                LatencyCalibrationControls()
                    .padding(.vertical, Token.Spacing.s1)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Latency")
        .navigationBarTitleDisplayMode(.inline)
    }
}
