import Foundation
import EngineCore

// MixerModel (J-203) — the stem mixer's PURE logic: lanes, presets, gains,
// glides, transport. Unit-tested here; the AVAudioEngine path (App layer)
// consumes these values verbatim so the behavior is identical in CI tests,
// on device, and after the P-204 real-engine swap (zero logic changes).
//
// D-12 bleed honesty: the FOCUS preset attenuates other lanes (default
// −12 dB ≈ 25% fader) and never hard-mutes — separated stems bleed, so a
// "solo"-labeled focus would lie. An EXPLICIT user solo is honest (labeled
// as muting the other lanes); the focus preset is not.

/// One mixer lane (one stem = one Part entry in the manifest, C-2.2).
public struct MixerLane: Identifiable, Codable, Equatable, Sendable {
    public var part: Part
    /// UI fader position 0…1 (linear amplitude ratio; dB = 20·log10(fader)).
    public var fader: Double
    public var isMuted: Bool
    public var isSoloed: Bool

    public var id: String { part.rawValue }

    public init(part: Part, fader: Double = 1.0, isMuted: Bool = false, isSoloed: Bool = false) {
        self.part = part
        self.fader = min(max(fader, 0), 1)
        self.isMuted = isMuted
        self.isSoloed = isSoloed
    }
}

public enum MixerPreset: String, CaseIterable, Sendable, Identifiable {
    /// Default (D-12): target lane unity, every other lane −12 dB.
    case focus
    /// All lanes unity.
    case allVoices
    /// User has moved a fader — the custom state (no preset highlighted).
    case custom

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .focus: return "Focus"
        case .allVoices: return "All voices"
        case .custom: return "Custom"
        }
    }
}

/// Pure mixer state + resolution. Sendable struct: the view layer owns a
/// copy and applies resolved linear gains to player nodes.
public struct MixerModel: Equatable, Sendable {

    /// Focus preset attenuation for non-target lanes (UX §5.3, AGENTS honest-mix rule).
    public static let focusAttenuationDB: Double = -12
    /// The fader position that equals −12 dB (20·log10(x) = −12 → x ≈ 0.25).
    public static let focusFaderPosition: Double = pow(10.0, focusAttenuationDB / 20.0)

    public private(set) var lanes: [MixerLane]
    public private(set) var preset: MixerPreset = .focus
    /// The lane focus applies to (nil = all-voices focus → no attenuation).
    public private(set) var focusTarget: Part?

    /// Lanes follow the manifest's parts[] — D-9: NO INSTRUMENTAL lane when
    /// `hasInstrumental == false`. Order = manifest order (C-2.2).
    public init(parts: [Part], focusTarget: Part? = nil) {
        self.lanes = parts.map { MixerLane(part: $0) }
        self.focusTarget = focusTarget
        applyFocus(to: focusTarget)
    }

    /// The lane the mixer should focus by DEFAULT.
    ///
    /// The singer cares about the VOICE, not the accompaniment. The old
    /// default was simply `parts.first` — and for a two-stem bundle (D-9:
    /// INSTRUMENTAL + VOCALS, ordered by C-1's sortOrder) that is the
    /// INSTRUMENTAL, so the app opened with the accompaniment at full level
    /// and the voice 12 dB back.
    ///
    /// THE ORDER OF PRECEDENCE: a singable VOICE part, then the VOCALS
    /// stem, then the first lane. The parts are searched in CONTRACT order
    /// (C-1's `sortOrder`), NOT in the order they happen to arrive in — so
    /// the result does not depend on the manifest's array order.
    public static func preferredFocusTarget(_ parts: [Part]) -> Part? {
        let ordered = parts.sorted { $0.sortOrder < $1.sortOrder }
        if let voice = ordered.first(where: { $0.isSingableVoice }) { return voice }
        if let vocals = ordered.first(where: { $0 == .vocals }) { return vocals }
        return ordered.first
    }

    // MARK: - Presets

    /// Applies the focus preset (DEFAULT on open): target unity, others
    /// −12 dB, no mutes/solos. Bleed-honest — never hard-mutes (D-12).
    public mutating func applyFocus(to target: Part?) {
        focusTarget = target
        let hasTarget = target != nil
        for index in lanes.indices {
            lanes[index].isMuted = false
            lanes[index].isSoloed = false
            lanes[index].fader = (hasTarget && lanes[index].part == target)
                ? 1.0 : (hasTarget ? Self.focusFaderPosition : 1.0)
        }
        preset = .focus
    }

    /// All voices unity (and instrumental lane if present — it IS a lane).
    public mutating func applyAllVoices() {
        focusTarget = nil
        for index in lanes.indices {
            lanes[index].isMuted = false
            lanes[index].isSoloed = false
            lanes[index].fader = 1.0
        }
        preset = .allVoices
    }

    public mutating func setFader(_ value: Double, for part: Part) {
        if let index = lanes.firstIndex(where: { $0.part == part }) {
            lanes[index].fader = min(max(value, 0), 1)
            // The fader NEVER clears the mute (the user's report: "the S and
            // M... are able to change well based on what is pressed"). Moving
            // a fader is a VOLUME change; muting is a separate, explicit
            // decision — silently unmuting a lane the user muted is a lie
            // about what they asked for. The mute button is the only thing
            // that unmutes.
            preset = .custom
        }
    }

    public mutating func setMuted(_ muted: Bool, for part: Part) {
        if let index = lanes.firstIndex(where: { $0.part == part }) {
            lanes[index].isMuted = muted
            // M AND S ARE INDEPENDENT. The old code cleared `isSoloed` when
            // the lane was muted — so pressing M on a soloed lane silently
            // DROPPED the solo and brought every other lane back. That is
            // the "the S and M... do what they are supposed to" complaint
            // (each press must do exactly ONE thing, and the other button's
            // state must stay visible). Muting a soloed lane now silences
            // it and LEAVES the solo armed.
            preset = .custom
        }
    }

    /// EXPLICIT solo: soloed lanes play, ALL other lanes hard-mute. Honest
    /// labeling duty is on the UI ("mutes the other lanes — stems still
    /// bleed into the soloed lane"). Multiple solos = union of soloed lanes.
    public mutating func setSoloed(_ soloed: Bool, for part: Part) {
        if let index = lanes.firstIndex(where: { $0.part == part }) {
            lanes[index].isSoloed = soloed
            // Symmetrically: soloing a MUTED lane leaves the mute armed (the
            // mute wins in the resolution) instead of silently unmuting it.
            preset = .custom
        }
    }

    // MARK: - Gain resolution

    /// The linear amplitude gain ONE lane renders at right now.
    ///
    /// THE ORDER MATTERS:
    ///   · **MUTE WINS.** A lane the user explicitly muted is silent, solo
    ///     or not. The old code checked `anySolo` FIRST and returned
    ///     `lane.fader` for a soloed lane without ever consulting `isMuted`.
    ///   · **THEN SOLO.** With any EFFECTIVE solo (a soloed lane that is not
    ///     itself muted), the soloed lanes play and every other lane is
    ///     silent (explicit-solo honesty).
    ///   · **THEN THE FADER.** Otherwise the lane renders at its fader
    ///     position.
    ///
    /// WHY "EFFECTIVE SOLO": a soloed lane that the user MUTED is silent,
    /// so it cannot silence the rest of the mixer as well — that would
    /// leave the user with NO sound at all and no way to tell why. The
    /// solo still reads as armed on the button, so the state stays visible.
    public func resolvedGain(for part: Part) -> Double {
        guard let lane = lanes.first(where: { $0.part == part }) else { return 0 }
        // Mute first — it is the strongest explicit statement the user made
        // about this lane.
        if lane.isMuted { return 0 }
        let anyEffectiveSolo = lanes.contains { $0.isSoloed && !$0.isMuted }
        if anyEffectiveSolo {
            return (lane.isSoloed && !lane.isMuted) ? lane.fader : 0
        }
        return lane.fader
    }

    /// Is this lane REALLY playing alone right now?
    ///
    /// A soloed-but-muted lane is NOT effectively soloed (it is silent), and
    /// it does not silence the other lanes either. The UI's S button shows
    /// this state, so the lit button always matches what is audible.
    public func isEffectivelySoloed(_ part: Part) -> Bool {
        guard let lane = lanes.first(where: { $0.part == part }) else { return false }
        return lane.isSoloed && !lane.isMuted
    }

    /// Is this lane silent because ANOTHER lane is soloed — NOT because the
    /// user muted it?
    ///
    /// L-625 (the human's device trip, item 4.3/4.4: "pressing solo(s)
    /// activates the mute button and basically does what mute button is
    /// doing above"). **THE UI WAS LYING ABOUT ITS OWN STATE:** a
    /// solo-silenced lane's readout said "muted", so pressing S looked like
    /// pressing M on every other lane. The distinction is real and the UI
    /// must show it:
    ///   · `isMuted`            — the user pressed M on THIS lane;
    ///   · `isSilencedBySolo`   — the user pressed S on ANOTHER lane.
    ///
    /// The two are mutually exclusive: a lane the user muted is muted (the
    /// M button is lit), never "solo-silenced".
    public func isSilencedBySolo(_ part: Part) -> Bool {
        guard let lane = lanes.first(where: { $0.part == part }) else { return false }
        if lane.isMuted { return false }
        if lane.isSoloed { return false }
        return lanes.contains { $0.isSoloed && !$0.isMuted }
    }

    /// dB readout for a lane's resolved gain (−∞ rendered as "muted" upstream).
    public func resolvedGainDB(for part: Part) -> Double {
        let gain = resolvedGain(for: part)
        return gain <= 0 ? -.infinity : 20.0 * log10(gain)
    }

    // MARK: - Glide (no zipper noise)

    /// Linear gain glide samples for ONE lane change (UX §11 A.1.3): ~15 ms
    /// stepped ramp, applied by the audio layer between renders. Steps are
    /// ~2 ms apart (audio-thread friendly); count is deterministic so tests
    /// and the node agree.
    public static func glideSamples(from: Double, to: Double, durationMS: Double = 15,
                                    stepMS: Double = 2) -> [Double] {
        let steps = max(1, Int((durationMS / stepMS).rounded()))
        return (1...steps).map { fraction in
            let t = Double(fraction) / Double(steps)
            return from + (to - from) * t
        }
    }
}

// MARK: - Transport (pure; the audio layer schedules, this decides)

public enum TransportState: Equatable, Sendable {
    case stopped
    case playing
    case paused
}

/// Region loop + position math (J-203 AC "seek/loop stable").
public struct TransportModel: Equatable, Sendable {
    public var state: TransportState = .stopped
    /// Song position in seconds (the audio layer's source of truth; this
    /// mirrors it for UI display and decides loop wraps).
    public var position_s: Double = 0
    public var duration_s: Double
    /// Region loop (A/B); nil = off. start < end, clamped to the duration.
    public var loop: ClosedRange<Double>?

    public init(duration_s: Double) {
        self.duration_s = max(duration_s, 0)
    }

    public mutating func setLoop(start_s: Double, end_s: Double) {
        guard end_s - start_s >= 0.5 else { return } // degenerate drags = no loop
        let lo = min(max(start_s, 0), duration_s)
        let hi = min(max(end_s, 0), duration_s)
        loop = min(lo, hi)...max(lo, hi)
        // Seeking into the region arms it immediately.
        if let loop, !loop.contains(position_s) {
            position_s = loop.lowerBound
        }
    }

    public mutating func clearLoop() {
        loop = nil
    }

    /// THE LOOP TOGGLE (L-624) — arms a ten-second region around the
    /// current position, or releases the armed one.
    ///
    /// **WHY THIS IS A PURE RULE:** the human's device trip found the loop
    /// button behaving like a play/pause button ("the loop is basically
    /// funtioning as a play or pause button it is not registering a togle
    /// function for the loop"), because the app-side toggle changed the
    /// MODEL and never told the AUDIO. The decision (which region is armed
    /// now) belongs here, where it can be pinned; the app's job is to make
    /// the audio's schedule follow this decision.
    ///
    /// - Returns: `true` when a region is armed now, `false` when it was
    ///   released. The app re-cuts the audio schedule either way.
    @discardableResult
    public mutating func toggleLoopAroundCurrent() -> Bool {
        if loop != nil {
            clearLoop()
            return false
        }
        let end = min(position_s + 10, duration_s)
        setLoop(start_s: position_s, end_s: end)
        return loop != nil
    }

    /// Advances playback position (called per UI tick with wall-clock dt).
    /// Loop wrap: crossing `loop.upperBound` restarts at `lowerBound` —
    /// positions NEVER leave the region while a loop is armed (stable loop).
    public mutating func tick(dt: Double) {
        guard state == .playing else { return }
        position_s += dt
        if let loop {
            if position_s >= loop.upperBound || position_s < loop.lowerBound {
                position_s = loop.lowerBound + (position_s - loop.upperBound)
                    .truncatingRemainder(dividingBy: loop.length)
            }
        } else if position_s >= duration_s {
            position_s = duration_s
            state = .stopped
        }
    }

    public mutating func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), duration_s)
        position_s = clamped
        if let current = loop, !current.contains(clamped) {
            // Seeking outside the region releases the loop (predictable).
            loop = nil
        }
    }

    /// Publishes a position MEASURED FROM THE AUDIO (the player node's
    /// render timeline), replacing the old wall-clock `tick(dt:)`.
    ///
    /// WHY (the human's report: "the song continues playing but the seeker
    /// does not move well"): the old path advanced the position by a FIXED
    /// `dt` per timer fire, so every late timer fire LOST time — the seeker
    /// fell behind the song and then jumped. The position now comes from the
    /// audio clock, so it cannot drift.
    ///
    /// The loop wrap lives HERE (the same rule as `tick`): the position never
    /// leaves the armed region.
    public mutating func setPosition(_ seconds: Double) {
        guard state == .playing else { return }
        var position = min(max(seconds, 0), duration_s)
        if let loop {
            if position >= loop.upperBound || position < loop.lowerBound {
                position = loop.lowerBound + (position - loop.upperBound)
                    .truncatingRemainder(dividingBy: loop.length)
            }
        } else if position >= duration_s {
            position = duration_s
            state = .stopped
        }
        position_s = position
    }
}

private extension ClosedRange where Bound == Double {
    var length: Double { upperBound - lowerBound }
}
