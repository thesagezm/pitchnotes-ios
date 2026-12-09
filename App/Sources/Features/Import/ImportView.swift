import SwiftUI
import EngineCore
import PitchLogic

// ImportView (J-201) — the import flow sheet (UX §5.1): setup → staged
// progress (C-8: decode → separate → assemble) → done, with cancel and every
// error state. Accessibility: every control labeled; the progress bar exposes
// value + stage via accessibilityValue; all text uses Token fonts (dynamic
// type). VoiceOver reads the stage row states.

struct ImportFlowSheet: View {
    @ObservedObject var model: ImportModel

    var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .idle:
                    EmptyView()
                case .setup(let info):
                    setupView(info)
                case .running, .cancelling:
                    progressView
                case .completed(let title):
                    doneView(title)
                case .failed(let error):
                    failureView(error)
                }
            }
            .background(Color.pnBackground)
            // J-208: the badge must reflect reality when the human comes back
            // from Settings → Models with the weights downloaded (UX §10.2
            // step 0 checks the badge BEFORE the import).
            .onAppear { model.refreshAvailability() }
            .navigationTitle("Import song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // L-630 (D-65): while an import runs there is no [Close] —
                // there is [Hide]: the sheet goes away and the import KEEPS
                // RUNNING ([Cancel import] is the way to stop it). With
                // nothing in flight [Close] resets, as it always did.
                if model.isImportInFlight {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ImportContinuationCopy.hideTitle) { model.hideImport() }
                            .accessibilityHint(ImportContinuationCopy.hideHint)
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { model.reset() }
                    }
                }
            }
            // L-630: the sheet CAN be swiped away while an import runs — the
            // dismissal is routed through ImportModel.sheetDismissed(), which
            // keeps the import alive (until L-630 a dismissal cancelled it, so
            // the swipe had to be blocked).
        }
    }

    // MARK: - Setup (UX §5.1: title prefilled, format, size)

    private func setupView(_ info: ImportModel.SetupInfo) -> some View {
        Form {
            Section {
                HStack(spacing: Token.Spacing.s3) {
                    Image(systemName: "waveform")
                        .font(.title2)
                        .foregroundStyle(Color.pnAccent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                        Text(info.url.lastPathComponent)
                            .font(Token.Fonts.body)
                            .fontWeight(.semibold)
                            .lineLimit(2)
                        Text("\(info.formatLabel) · \(ByteCountFormatter.string(fromByteCount: info.sizeBytes, countStyle: .file))")
                            .font(Token.Fonts.caption)
                            .foregroundStyle(Color.pnTextSecondary)
                    }
                }
                TextField("Song title", text: $model.setupTitle)
                    .font(Token.Fonts.body)
                    .accessibilityLabel("Song title")
            } header: {
                Text("File")
            }

            Section {
                // L-611: the instrument-removal choice is the user's again.
                // It was an ASSERTED LINE ("Instruments are removed
                // automatically") because D-9 made two-stem separation
                // unconditional in M2 — but the human asked for a bypass for
                // the songs that are already a cappella (there is no
                // accompaniment to remove, and forcing the separator to prove
                // it costs a whole separation pass on a long song).
                //
                // The summary line below the toggle always states what the
                // NEXT import will do, so the toggle never lies.
                Toggle(isOn: Binding(
                    get: { model.importSettings.removeInstruments },
                    set: { model.setRemoveInstruments($0) })) {
                    Text(ImportInstrumentRemovalCopy.toggleTitle)
                        .font(Token.Fonts.body)
                }
                .accessibilityHint(ImportInstrumentRemovalCopy.explanation(
                    for: model.importSettings.instrumentRemovalMode))
                Text(ImportInstrumentRemovalCopy.summary(
                    for: model.importSettings.instrumentRemovalMode))
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                Text(ImportInstrumentRemovalCopy.explanation(
                    for: model.importSettings.instrumentRemovalMode))
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)

                // L-612: the thermal regulator is optional too. The honest
                // trade is spelled out under the toggle (full speed, hotter
                // device; iOS still protects the device on its own).
                Toggle(isOn: Binding(
                    get: { model.importSettings.thermalRegulatorEnabled },
                    set: { model.setThermalRegulatorEnabled($0) })) {
                    Text(ImportThermalRegulatorCopy.toggleTitle)
                        .font(Token.Fonts.body)
                }
                .accessibilityHint(ImportThermalRegulatorCopy.explanation(
                    for: model.importSettings.thermalRegulatorEnabled))
                Text(ImportThermalRegulatorCopy.explanation(
                    for: model.importSettings.thermalRegulatorEnabled))
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                if let stateLine = ImportThermalRegulatorCopy.stateLine(
                    enabled: model.importSettings.thermalRegulatorEnabled,
                    level: model.currentThermalLevel) {
                    Text(stateLine)
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.octaveWarn)
                }

                // L-620: the VOICE-SET picker. It is a PICKER, never a
                // toggle: the number of voices cannot be read off a mix
                // reliably (a unison looks like one voice, a five-part stack
                // on one pitch looks like one voice), and the WRONG choice
                // produces a wrong reference — a "T1" that is really the bass
                // is worse than no T1 at all. So the human says what the song
                // is (D-63 §3) and the assignment fits the voices to it.
                Picker(selection: Binding(get: { model.importSettings.voiceSet },
                                           set: { model.setVoiceSet($0) })) {
                    ForEach(VoiceSetPreset.allCases, id: \.rawValue) { set in
                        Text(set.displayName).tag(set)
                    }
                } label: {
                    Text(ImportVoiceSplitCopy.pickerTitle)
                        .font(Token.Fonts.body)
                }
                Text(ImportVoiceSplitCopy.explanation(for: model.importSettings.voiceSet))
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)

                // J-208: the badge the demo reads BEFORE the import (UX §10.2
                // step 0 — "the badge must read 'Real engine'"). It says what
                // the NEXT import will actually do, so a mock demo can never
                // be dressed up as a real one and a real build never looks
                // like a mock one (D-12 honesty in BOTH directions).
                Text(model.availability.statusLine)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(model.availability.isReal ? Color.pnTextSecondary : Color.octaveWarn)
                    .accessibilityLabel("Engine: \(model.availability.statusLine)")
            } header: {
                Text("What happens")
            }

            if model.thermalAdvice.message != nil {
                Section {
                    thermalBanner
                }
            }

            Section("Recent imports") {
                if model.recentRecords.isEmpty {
                    Text("No songs imported yet.")
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                } else {
                    ForEach(model.recentRecords.prefix(5)) { record in
                        HStack {
                            Text(record.title)
                                .font(Token.Fonts.body)
                                .lineLimit(1)
                            Spacer()
                            Text(record.sourceFileName)
                                .font(Token.Fonts.caption)
                                .foregroundStyle(Color.pnTextSecondary)
                                .lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            Section {
                Button {
                    model.beginImport()
                } label: {
                    Text("Start import")
                        .frame(maxWidth: .infinity)
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .listRowBackground(Color.clear)
                .accessibilityHint(ImportContinuationCopy.startHint)
            }
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var thermalBanner: some View {
        if let message = model.thermalAdvice.message {
            Label(message, systemImage: model.thermalAdvice.isDeferred ? "thermometer.high" : "thermometer.medium")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.octaveWarn)
                .accessibilityLabel("Thermal notice: \(message)")
        }
    }

    // MARK: - Progress (C-8 stages, monotonic overall bar)

    private var progressView: some View {
        VStack(spacing: Token.Spacing.s5) {
            Spacer()
            engineBadge
            stageList
            progressBar
            detailLine
            liveMetricsLine
            // L-630 (D-65): shown for the WHOLE import — it is the line the
            // human reads BEFORE deciding to put the sheet away or leave the
            // app. (Until L-630 a background line appeared only while the app
            // was in the background, where nobody could read it.) It names no
            // duration and promises no resumption: iOS decides.
            Text(ImportContinuationCopy.runningCaption)
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Token.Spacing.s4)
            Spacer()
            cancelButton
        }
        .padding()
    }

    /// J-208: says out loud WHICH engine runs — a mock demo must never look
    /// like a real separation (D-12 honesty; the M2 gate requires the real
    /// path).
    private var engineBadge: some View {
        Text(model.engineKind.statusLine)
            .font(Token.Fonts.caption)
            .foregroundStyle(model.engineKind.isReal ? Color.pnTextSecondary : Color.octaveWarn)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Token.Spacing.s4)
            .accessibilityLabel("Engine: \(model.engineKind.statusLine)")
    }

    /// J-206: the live peak footprint while the import runs.
    private var liveMetricsLine: some View {
        Text("Peak memory so far: \(ImportMetricsFormatter.residentBytes(model.livePeakResidentBytes))")
            .font(Token.Fonts.caption)
            .foregroundStyle(Color.pnTextSecondary)
            .accessibilityLabel("Peak memory so far: \(ImportMetricsFormatter.residentBytes(model.livePeakResidentBytes))")
    }

    private var stageList: some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s3) {
            ForEach(Array(ImportStage.allCases.enumerated()), id: \.element) { index, stage in
                stageRow(stage: stage, index: index)
            }
        }
        .padding(.horizontal, Token.Spacing.s4)
    }

    private func stageRow(stage: ImportStage, index: Int) -> some View {
        let currentIndex = ImportStage.allCases.firstIndex(of: model.progress?.stage ?? .decoding) ?? 0
        let state: StageRowState = index < currentIndex
            ? .done
            : (index == currentIndex ? (model.progress == nil ? .pending : .active) : .pending)

        return HStack(spacing: Token.Spacing.s3) {
            Image(systemName: state.icon)
                .foregroundStyle(state.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(stage.displayTitle).font(Token.Fonts.body)
                Text(state.caption(for: stage))
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            Spacer()
        }
        .opacity(state == .pending ? 0.55 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stage.displayTitle): \(state.spokenLabel)")
    }

    private var progressBar: some View {
        VStack(spacing: Token.Spacing.s2) {
            ProgressView(value: model.progress?.fraction ?? 0)
                .progressViewStyle(.linear)
                .tint(Color.pnAccent)
                .accessibilityLabel("Import progress")
                .accessibilityValue(progressSpokenValue)
            HStack {
                Text("\(Int((model.progress?.fraction ?? 0) * 100))%")
                    .font(Token.Fonts.numeric)
                Spacer()
                if let startedAt = elapsedStart {
                    TimelineView(.periodic(from: startedAt, by: 1)) { context in
                        Text(elapsedText(since: startedAt, at: context.date))
                            .font(Token.Fonts.numeric)
                            .foregroundStyle(Color.pnTextSecondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(.horizontal, Token.Spacing.s4)
    }

    private var elapsedStart: Date? {
        model.isImportInFlight ? model.importStartedAt : nil
    }

    private var progressSpokenValue: String {
        let percent = Int((model.progress?.fraction ?? 0) * 100)
        let stage = model.progress?.stage.displayTitle ?? "preparing"
        return "\(percent) percent, stage: \(stage)"
    }

    private var detailLine: some View {
        Text(model.progress?.detail ?? "Preparing…")
            .font(Token.Fonts.caption)
            .foregroundStyle(Color.pnTextSecondary)
            .lineLimit(1)
            .accessibilityLabel("Detail: \(model.progress?.detail ?? "preparing")")
    }

    private var cancelButton: some View {
        Button {
            model.cancelImport()
        } label: {
            if case .cancelling = model.phase {
                Text("Cancelling…").frame(maxWidth: .infinity)
            } else {
                Text("Cancel import").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .disabled(model.phase == .cancelling)
        .accessibilityHint("Nothing partial is saved if you cancel.")
    }

    private func elapsedText(since start: Date, at now: Date) -> String {
        let interval = max(0, now.timeIntervalSince(start))
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%d:%02d elapsed", minutes, seconds)
    }

    private func doneView(_ title: String) -> some View {
        VStack(spacing: Token.Spacing.s5) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.inTune)
                .accessibilityHidden(true)
            Text("Added to Library")
                .font(Token.Fonts.heading)
            Text(title)
                .font(Token.Fonts.body)
                .foregroundStyle(Color.pnTextSecondary)
            Text("Mixing and per-part learning open from the song's page.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
            // L-611: say WHAT the import actually did — a bypassed import must
            // never look like a separated one (D-12 honesty).
            Text(ImportInstrumentRemovalCopy.resultLine(
                for: model.lastImportInstrumentRemoval))
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
            // L-613: say whether the bundle carries reference notes — and
            // say WHY when it does not (the basic-pitch weights were not on
            // this device). Never a silent absence (D-12 honesty).
            Text(model.lastImportNoteTracks.resultLine)
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
            // L-620: the honest report of what the import did with the
            // VOICES — which voices were assigned and how many notes each
            // got, the "best guess / other voices may bleed through"
            // caveat, the named DOUBLED lane when the chosen voice set was
            // bigger than the song, or the reason the split did not run (the
            // bundle is then the mixed shape). The mixed set says NOTHING.
            ForEach(ImportVoiceSplitCopy.report(for: model.lastImportVoiceSplit), id: \.self) { line in
                Text(line)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                    .multilineTextAlignment(.center)
            }
            // J-206: the import-pass numbers the M2 gate records (separation
            // RTF, peak footprint, thermal). Copyable so the demo script can
            // paste them into the QUEUE LOG verbatim.
            if let metrics = model.metrics {
                VStack(spacing: Token.Spacing.s1) {
                    Text(ImportMetricsFormatter.summary(metrics))
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                        .accessibilityLabel("Import metrics: \(ImportMetricsFormatter.summary(metrics))")
                    Text(model.engineKind.statusLine)
                        .font(Token.Fonts.caption)
                        .foregroundStyle(model.engineKind.isReal ? Color.pnTextSecondary : Color.octaveWarn)
                        .multilineTextAlignment(.center)
                        // The badge keeps its OWN label: combining the two
                        // would let the metrics label swallow the engine
                        // line, and "which engine ran" is the one thing a
                        // VoiceOver user must hear on this screen.
                        .accessibilityLabel("Engine: \(model.engineKind.statusLine)")
                }
                .padding(.horizontal, Token.Spacing.s4)
            }
            Spacer()
            Button {
                model.reset()
            } label: {
                Text("Done").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func failureView(_ error: ImportError) -> some View {
        VStack(spacing: Token.Spacing.s5) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.octaveWarn)
                .accessibilityHidden(true)
            Text(error.title)
                .font(Token.Fonts.heading)
            // The SPECIFIC reason (session 8). The app has always written
            // actionable messages into the error cases ("download it in
            // Settings → Models"); the failure screen rendered only the
            // title and the recovery line, so the reason never reached the
            // human.
            if let detail = error.detail {
                Text(detail)
                    .font(Token.Fonts.body)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Token.Spacing.s4)
                    .accessibilityLabel("Details: \(detail)")
            }
            Text(error.recoverySuggestion)
                .font(Token.Fonts.body)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Token.Spacing.s4)
            Spacer()
            Button {
                model.reset()
            } label: {
                Text("OK").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

// MARK: - Stage row state (display-only mapping)

private enum StageRowState {
    case pending, active, done

    var icon: String {
        switch self {
        case .pending: return "circle"
        case .active: return "circle.dotted"
        case .done: return "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .pending: return Color.pnTextSecondary
        case .active: return Color.pnAccent
        case .done: return Color.inTune
        }
    }

    var spokenLabel: String {
        switch self {
        case .pending: return "waiting"
        case .active: return "in progress"
        case .done: return "done"
        }
    }

    func caption(for stage: ImportStage) -> String {
        switch self {
        case .pending: return "waiting"
        case .active: return "running…"
        case .done:
            switch stage {
            case .decoding: return "44.1 kHz mix ready"
            case .separating: return "vocals + instrumental"
            case .assembling: return "bundle written"
            }
        }
    }
}

extension ImportStage {
    /// User-facing stage titles (UX §5.1 wording folded onto C-8 stages).
    var displayTitle: String {
        switch self {
        case .decoding: return "Decode"
        case .separating: return "Remove instruments"
        case .assembling: return "Build song bundle"
        }
    }
}

extension ImportThermalGate.Advice {
    var isDeferred: Bool {
        if case .deferRecommended = self { return true }
        return false
    }
}
