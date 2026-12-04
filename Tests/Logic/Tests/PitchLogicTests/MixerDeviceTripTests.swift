import XCTest
import EngineCore
@testable import PitchLogic

/// MixerDeviceTripTests (L-624 + L-625 — the human's device trip, items
/// 4.3/4.4/4.6/4.8/4.9).
///
/// **THE PURE MODEL WAS NOT THE BUG — THE AUDIO LAYER WAS.** These tests pin
/// the two decisions the app's audio layer now follows, so the layer cannot
/// drift away from them again:
///
///   · **L-624 — the loop toggle.** The button used to change the model and
///     never the audio, so the region loop moved the SLIDER and not the
///     sound ("the loop is basically funtioning as a play or pause button").
///     The decision (which region is armed) is pinned here; the app re-cuts
///     the audio schedule on every toggle, in both directions.
///
///   · **L-625 — the solo-silenced lane.** A lane that is silent because
///     ANOTHER lane is soloed is NOT "muted" — the user did not press M
///     there. The UI must be able to say so, and the resolution must not
///     leave the mixer with no sound at all.
final class MixerDeviceTripTests: XCTestCase {

    private func mixer(parts: [Part] = [.vocals, .instrumental]) -> MixerModel {
        MixerModel(parts: parts, focusTarget: nil)
    }

    // MARK: - L-624: the loop toggle is a TOGGLE

    /// The first press arms a ten-second region around the current position.
    func testFirstToggleArmsTenSecondsAroundTheCurrentPosition() {
        var transport = TransportModel(duration_s: 100)
        transport.seek(to: 30)
        XCTAssertTrue(transport.toggleLoopAroundCurrent(), "the first press ARMS a region")
        XCTAssertEqual(transport.loop?.lowerBound ?? -1, 30, accuracy: 1e-9)
        XCTAssertEqual(transport.loop?.upperBound ?? -1, 40, accuracy: 1e-9)
    }

    /// The second press RELEASES it — the button is a toggle, not a
    /// play/pause.
    func testSecondToggleReleasesTheRegion() {
        var transport = TransportModel(duration_s: 100)
        transport.seek(to: 30)
        transport.toggleLoopAroundCurrent()
        XCTAssertFalse(transport.toggleLoopAroundCurrent(), "the second press RELEASES it")
        XCTAssertNil(transport.loop)
    }

    /// The region is clamped to the song's end (a ten-second region at 95 s
    /// in a 100 s song is 95…100).
    func testRegionIsClampedToTheSongEnd() {
        var transport = TransportModel(duration_s: 100)
        transport.seek(to: 95)
        transport.toggleLoopAroundCurrent()
        XCTAssertEqual(transport.loop?.lowerBound ?? -1, 95, accuracy: 1e-9)
        XCTAssertEqual(transport.loop?.upperBound ?? -1, 100, accuracy: 1e-9)
    }

    /// A release REALLY releases: the position is no longer wrapped into a
    /// region (the slider may leave the old region and the audio plays on).
    func testReleaseLetsThePositionLeaveTheOldRegion() {
        var transport = TransportModel(duration_s: 100)
        transport.state = .playing
        transport.seek(to: 30)
        transport.toggleLoopAroundCurrent()
        transport.setPosition(38)
        transport.toggleLoopAroundCurrent()          // release
        transport.setPosition(60)                    // now free to move on
        XCTAssertEqual(transport.position_s, 60, accuracy: 1e-9,
                       "with the region released the position is the measured one")
    }

    // MARK: - L-625: muted vs silenced-by-solo

    /// A lane silenced by ANOTHER lane's solo is NOT "muted" — the user did
    /// not press M there (the human read the solo as "the mute button
    /// activated").
    func testSoloSilencedLaneIsNotMuted() {
        var model = mixer()
        model.setSoloed(true, for: .vocals)
        XCTAssertTrue(model.isSilencedBySolo(.instrumental),
                      "the instrumental is silent because the vocals are soloed")
        XCTAssertFalse(model.lanes.first { $0.part == .instrumental }!.isMuted,
                       "the user never pressed M on the instrumental")
        XCTAssertFalse(model.isSilencedBySolo(.vocals),
                       "the soloed lane itself is not solo-silenced")
    }

    /// A lane the user MUTED is muted — never "silenced by solo" (the two
    /// states are mutually exclusive and the UI must not confuse them).
    func testMutedLaneIsMutedNotSoloSilenced() {
        var model = mixer()
        model.setSoloed(true, for: .vocals)
        model.setMuted(true, for: .instrumental)
        XCTAssertTrue(model.lanes.first { $0.part == .instrumental }!.isMuted)
        XCTAssertFalse(model.isSilencedBySolo(.instrumental))
    }

    /// MUTING THE SOLOED LANE DISARMS THE SOLO — so the other lanes come
    /// BACK. **This is the exact case that produced "pressing mute for one
    /// track mutes both tracks" on the device: the model released the solo,
    /// but the audio layer never re-applied the other lanes' gains, so they
    /// stayed at the solo's zero ⇒ TOTAL SILENCE.** The model's decision is
    /// pinned here; the audio layer must follow it.
    func testMutingTheSoloedLaneBringsTheOthersBack() {
        var model = mixer()
        model.setSoloed(true, for: .vocals)
        XCTAssertEqual(model.resolvedGain(for: .instrumental), 0, accuracy: 1e-9,
                       "the solo silences the other lane")
        model.setMuted(true, for: .vocals)
        XCTAssertGreaterThan(model.resolvedGain(for: .instrumental), 0,
                             "muting the soloed lane releases the solo — the other lane plays again")
        XCTAssertEqual(model.resolvedGain(for: .vocals), 0, accuracy: 1e-9,
                       "the muted lane stays silent")
    }

    /// A fader move NEVER unmutes (L-615's rule, re-pinned here because the
    /// human's report touched it: "moving the db slider for the unmuted
    /// track resumes the unmuted tracks playback without resuming the muted
    /// track playback" — THAT is the desired behaviour).
    func testFaderMoveNeverUnmutes() {
        var model = mixer()
        model.setMuted(true, for: .instrumental)
        model.setFader(0.5, for: .instrumental)
        XCTAssertTrue(model.lanes.first { $0.part == .instrumental }!.isMuted)
        XCTAssertEqual(model.resolvedGain(for: .instrumental), 0, accuracy: 1e-9)
    }

    /// The solo's effect on the other lane is visible: the other lane's
    /// resolved gain is zero, and it is zero BECAUSE of the solo.
    func testSoloSilencesTheOtherLaneAndSaysSo() {
        var model = mixer()
        model.setSoloed(true, for: .vocals)
        XCTAssertEqual(model.resolvedGain(for: .instrumental), 0, accuracy: 1e-9)
        XCTAssertTrue(model.isSilencedBySolo(.instrumental))
        XCTAssertTrue(model.isEffectivelySoloed(.vocals))
    }
}
