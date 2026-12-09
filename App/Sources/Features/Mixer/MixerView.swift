import SwiftUI
import EngineCore
import PitchLogic

// MixerView (J-203, UX §5.3) — per-lane faders + M/S + presets, transport
// with instant seek and A/B region loop. All gain/loop DECISIONS live in
// PitchLogic (MixerModel/TransportModel, unit-tested); this view renders and
// forwards intent only.
//
// D-12 honesty copy: Focus = "others quieter" (−12 dB), never a solo promise;
// the explicit Solo button IS labeled as muting the other lanes (stems bleed
// — the caption says so).

struct MixerView: View {
    @StateObject private var player: MixerPlayer
    @Environment(\.dismiss) private var dismiss
    /// The DRAG position (nil = not dragging). While the finger is down the
    /// slider shows THIS, not the audio clock's position — otherwise the
    /// thumb fights the incoming position updates and the drag feels sticky.
    @State private var scrubPosition_s: Double?

    init(song: LibrarySong) {
        _player = StateObject(wrappedValue: MixerPlayer(song: song))
    }

    /// The position the UI shows: the drag's position while dragging, the
    /// audio clock's position otherwise.
    private var displayedPosition_s: Double {
        scrubPosition_s ?? player.transport.position_s
    }

    var body: some View {
        List {
            transportSection
            presetSection
            laneSection
            honestyFooter
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle(player.song.manifest.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { player.prepare() }
        .onDisappear { player.pause() }
    }

    // MARK: - Transport (instant seek; A/B region loop)

    private var transportSection: some View {
        Section {
            VStack(spacing: Token.Spacing.s2) {
                HStack {
                    Text(displayedPosition_s, format: .number.precision(.fractionLength(1)))
                        .font(Token.Fonts.numeric)
                    Spacer()
                    Text(player.resolvedDuration, format: .number.precision(.fractionLength(1)))
                        .font(Token.Fonts.numeric)
                        .foregroundStyle(Color.pnTextSecondary)
                }
                Slider(
                    value: Binding(
                        get: { displayedPosition_s },
                        set: { newValue in
                            // THE DRAG PREVIEW: the playhead follows the
                            // finger, the AUDIO does not move yet. The old
                            // path re-scheduled every lane on every drag
                            // frame — the audible restart the user reported.
                            scrubPosition_s = newValue
                            player.scrub(to: newValue)
                        }
                    ),
                    in: 0...max(player.resolvedDuration, 0.001),
                    onEditingChanged: { editing in
                        guard !editing else { return }
                        // THE FINGER LIFTED: jump the audio ONCE.
                        player.commitScrub()
                        scrubPosition_s = nil
                    }
                )
                .accessibilityLabel("Song position")
                .accessibilityValue("\(Int(displayedPosition_s)) of \(Int(player.resolvedDuration)) seconds")

                HStack(spacing: Token.Spacing.s3) {
                    Button {
                        if player.transport.state == .playing {
                            player.pause()
                        } else {
                            player.play()
                        }
                    } label: {
                        Image(systemName: player.transport.state == .playing
                              ? "pause.circle.fill" : "play.circle.fill")
                            .font(.largeTitle)
                    }
                    .accessibilityLabel(player.transport.state == .playing ? "Pause" : "Play")

                    Button {
                        player.toggleLoopAroundCurrent()
                    } label: {
                        Label(player.transport.loop != nil ? "Loop on" : "Loop",
                              systemImage: "arrow.triangle.capsule.endpath")
                            .font(Token.Fonts.caption)
                            .fontWeight(.semibold)
                            .padding(.horizontal, Token.Spacing.s3)
                            .padding(.vertical, Token.Spacing.s2)
                            .background(
                                player.transport.loop != nil
                                    ? Color.pnAccent.opacity(0.2) : Color.pnTrack,
                                in: Capsule())
                    }
                    .accessibilityLabel("Region loop")
                    .accessibilityHint("Loops ten seconds from the current position. Tap again to release.")

                    Spacer()

                    if let loop = player.transport.loop {
                        Text(String(format: "A %.1f — B %.1f", loop.lowerBound, loop.upperBound))
                            .font(Token.Fonts.caption)
                            .foregroundStyle(Color.pnTextSecondary)
                            .accessibilityLabel("Looping from \(Int(loop.lowerBound)) to \(Int(loop.upperBound)) seconds")
                    }
                }
            }
            .padding(.vertical, Token.Spacing.s1)

            if let notice = player.backgroundNotice {
                Label(notice, systemImage: "iphone.and.arrow.forward")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
        }
    }

    // MARK: - Presets (focus is the DEFAULT — D-12)

    private var presetSection: some View {
        Section("Mix preset") {
            Picker("Preset", selection: presetBinding) {
                Text(MixerPreset.focus.label).tag(0)
                Text(MixerPreset.allVoices.label).tag(1)
                Text(MixerPreset.custom.label).tag(2)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Mix preset")
            .accessibilityHint("Focus keeps the selected part forward and the others quieter, not silent")
        }
    }

    /// The picker's selection.
    ///
    /// The OLD mapping was `preset == .focus ? 0 : 1` — so a CUSTOM mix (any
    /// S/M press or fader move) showed "All voices" as selected, which is a
    /// LIE about the state (the human's "make sure the S and M... are able to
    /// change well based on what is pressed"). The custom state now has its
    /// own segment, so the picker always shows what is actually in effect.
    private var presetBinding: Binding<Int> {
        Binding(
            get: {
                switch player.mixer.preset {
                case .focus: return 0
                case .allVoices: return 1
                case .custom: return 2
                }
            },
            set: { tag in
                switch tag {
                case 0:
                    player.applyFocus(to: player.mixer.focusTarget
                        ?? MixerModel.preferredFocusTarget(player.mixer.lanes.map(\.part)))
                case 1:
                    player.applyAllVoices()
                default:
                    // "Custom" is a STATE, not an action — selecting it must
                    // not change the mix.
                    break
                }
            })
    }

    // MARK: - Lanes

    private var laneSection: some View {
        Section("Stems") {
            ForEach(player.mixer.lanes) { lane in
                LaneRow(
                    lane: lane,
                    isFocusTarget: player.mixer.focusTarget == lane.part,
                    isEffectivelySoloed: isEffectivelySoloed(lane),
                    isSilencedBySolo: player.mixer.isSilencedBySolo(lane.part),
                    resolvedGain: player.mixer.resolvedGain(for: lane.part)) { intent in
                    switch intent {
                    case .fader(let value):
                        player.setFader(value, for: lane.part)
                    case .mute(let muted):
                        player.setMuted(muted, for: lane.part)
                    case .solo(let soloed):
                        player.setSoloed(soloed, for: lane.part)
                    case .focus:
                        player.applyFocus(to: lane.part)
                    }
                }
            }
        }
    }

    /// The SOLO state of the WHOLE mixer — a lane is only highlighted as
    /// soloed when it is REALLY the one that plays alone.
    ///
    /// The old code highlighted the button from `lane.isSoloed` alone, so a
    /// muted-but-soloed lane showed a lit S while it was silent (mute wins
    /// over solo — the resolution rule). The lane row now shows the state
    /// that is actually in effect (the model's own decision).
    private func isEffectivelySoloed(_ lane: MixerLane) -> Bool {
        player.mixer.isEffectivelySoloed(lane.part)
    }

    private var honestyFooter: some View {
        Section {
            // L-620: when THIS bundle's voices were split, the mixer says
            // so — one line, above the standing honesty text. The label is
            // DERIVED from the manifest (the parts + the engine's version
            // name — C-2.1 frozen, no contract field is added), and it names
            // the split for what it is: a best-effort separation with audible
            // bleed, and a near-silent lane where a voice has no notes.
            if let splitLine = ImportVoiceSplitCopy.laneFooter(
                parts: player.song.manifest.parts.map(\.part),
                engineVersion: player.song.manifest.engineVersion) {
                Text(splitLine)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            Text("Focus keeps every other stem audible at −12 dB — separated stems bleed into each other, so no preset promises isolation. Solo does mute the other lanes, but bleed into the soloed stem remains. Audio is never retuned (D-22).")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
            Text("M silences one stem. S plays one stem alone and silences the rest. M and S are independent — silencing a stem keeps its solo armed, and a stem that is both soloed and muted stays silent. Moving a fader never unmutes a stem — use M for that.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
    }
}

// MARK: - One lane row

private struct LaneRow: View {
    enum Intent {
        case fader(Double)
        case mute(Bool)
        case solo(Bool)
        case focus
    }

    let lane: MixerLane
    let isFocusTarget: Bool
    /// Whether the lane REALLY plays alone right now (the mute wins over
    /// the solo in the resolution, so a muted soloed lane is not "soloed").
    let isEffectivelySoloed: Bool
    /// Whether this lane is silent because ANOTHER lane is soloed (L-625:
    /// the readout must not call that "muted" — the user did not press M
    /// here, and the human read the solo as "the mute button activated").
    let isSilencedBySolo: Bool
    let resolvedGain: Double
    let onIntent: (Intent) -> Void

    /// WHAT THIS LANE'S GAIN SAYS — and it distinguishes the two ways a
    /// lane can be silent (L-625):
    ///   · **"muted"** — the user pressed M on THIS lane;
    ///   · **"silenced by solo"** — the user pressed S on ANOTHER lane.
    ///
    /// The old code said "muted" for both, so pressing Solo looked exactly
    /// like pressing Mute on every other lane (the human's 4.3/4.4).
    private var gainReadout: String {
        if lane.isMuted { return "muted" }
        if isSilencedBySolo { return "silenced by solo" }
        if resolvedGain <= 0 { return "muted" }
        return String(format: "%.1f dB", 20.0 * log10(max(resolvedGain, 1e-6)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s2) {
            HStack {
                Button {
                    onIntent(.focus)
                } label: {
                    HStack(spacing: Token.Spacing.s1) {
                        Image(systemName: isFocusTarget ? "person.wave.2.fill" : "person.wave.2")
                            .accessibilityHidden(true)
                        Text(lane.part.displayName)
                            .fontWeight(isFocusTarget ? .bold : .regular)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(lane.part.displayName) — make this the focus part")
                .accessibilityAddTraits(isFocusTarget ? [.isSelected] : [])

                Spacer()

                Button {
                    onIntent(.solo(!lane.isSoloed))
                } label: {
                    Text("S")
                        .fontWeight(.bold)
                        .frame(width: 32, height: 32)
                        .background(isEffectivelySoloed ? Color.pnAccent : Color.pnTrack, in: Circle())
                }
                .accessibilityLabel("\(lane.part.displayName) solo — mutes the other lanes; stems still bleed")
                .accessibilityAddTraits(isEffectivelySoloed ? [.isSelected] : [])
                .accessibilityValue(lane.isSoloed
                    ? (lane.isMuted ? "soloed but muted — muted wins, this lane is silent"
                                    : "soloed")
                    : "not soloed")
                .accessibilityHint(isEffectivelySoloed
                    ? "Playing alone; the other lanes are silent."
                    : "Tap to play this stem alone and silence the others.")

                Button {
                    onIntent(.mute(!lane.isMuted))
                } label: {
                    Text("M")
                        .fontWeight(.bold)
                        .frame(width: 32, height: 32)
                        .background(lane.isMuted ? Color.octaveWarn : Color.pnTrack, in: Circle())
                }
                .accessibilityLabel("\(lane.part.displayName) mute")
                .accessibilityAddTraits(lane.isMuted ? [.isSelected] : [])
                .accessibilityValue(lane.isMuted ? "muted" : "not muted")
            }

            Slider(value: Binding(
                get: { lane.fader },
                set: { onIntent(.fader($0)) }
            ), in: 0...1)
            .accessibilityLabel("\(lane.part.displayName) volume")
            .accessibilityValue(gainReadout)

            Text(gainReadout)
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
        .padding(.vertical, Token.Spacing.s1)
    }
}
