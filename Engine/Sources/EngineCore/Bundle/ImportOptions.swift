import Foundation

// L-611 / L-612 · The import OPTIONS (the user's two optional choices).
//
// THE HUMAN'S WORDS (2026-11-30): "that instrument remover should allow an
// option to bypass it — it should be optional" and "that thermal throttling or
// regulator should also be optional".
//
// WHY THESE TYPES LIVE IN THE PORTABLE CORE: the choice is made in the APP
// (a toggle in the import setup sheet) and consumed by the ENGINE (the
// separator that runs, the pacing between windows). EngineCore is the only
// layer both sides can name (AGENTS §1's portability rail: no UIKit, no
// SwiftUI, no AVFoundation — so the sibling apps can carry the same options).
//
// THEY ARE NOT CONTRACT FIELDS: nothing in `song.json` changes. A bypassed
// import is a bundle with `hasInstrumental = false` and ONE part (VOCALS) —
// which is exactly the D-9/V15 shape an a cappella import already has. The
// manifest therefore needs no new key (C-2.1 stays frozen).

/// Whether the import REMOVES the accompaniment or keeps the source as-is.
public enum InstrumentRemovalMode: String, Codable, Equatable, Sendable {
    /// The default: the separator runs and the bundle carries vocals +
    /// (possibly) an instrumental stem (D-9).
    case remove
    /// The BYPASS: no separation runs at all. The decoded source becomes the
    /// vocals stem; the bundle carries ONE part and `hasInstrumental = false`.
    ///
    /// FOR AN A CAPPELLA SONG THIS IS THE HONEST PATH: there is no
    /// accompaniment to remove, and forcing the separator to prove it (by
    /// measuring a near-silent instrumental) costs the whole separation pass
    /// on a long song.
    case bypass
}

/// Whether the between-window THERMAL PACING (AGENTS §8) is applied.
public enum ThermalRegulatorMode: String, Codable, Equatable, Sendable {
    /// The default: the driver slows down as the device gets warm.
    case enabled
    /// The regulator is OFF: the driver never waits between windows.
    ///
    /// THE HONEST TRADE (said out loud in the UI, not hidden): the import runs
    /// at full speed, the device may run hotter, and the system may throttle
    /// the app on its own if it needs to. PitchNotes never disables the
    /// SYSTEM's thermal protection — this switch only removes PitchNotes'
    /// own artificial waits.
    case disabled
}

/// The per-import options the app resolves and the engine consumes.
public struct ImportOptions: Sendable, Equatable {
    public var instrumentRemoval: InstrumentRemovalMode
    public var thermalRegulator: ThermalRegulatorMode

    public init(instrumentRemoval: InstrumentRemovalMode = .remove,
                thermalRegulator: ThermalRegulatorMode = .enabled) {
        self.instrumentRemoval = instrumentRemoval
        self.thermalRegulator = thermalRegulator
    }

    /// The defaults: remove instruments, keep the thermal regulator on.
    public static let `default` = ImportOptions()
}

/// The between-window pacing table (AGENTS §8: "pace work against
/// `ProcessInfo.thermalState`").
///
/// THE TABLE WAS HARD-WIRED in `ChunkedSeparationDriver.Config` (nominal 0,
/// fair 0, serious 0.5, critical 2.0) — so the regulator could not be turned
/// off at all. It is now a NAMED, TESTED value: the driver still owns the
/// pacing (it is the only thing that knows the window boundaries), but the
/// TABLE is chosen by the caller.
public enum ThermalPacing {

    /// The shipped default (the values that were hard-wired before L-612).
    public static let standard: [ThermalState: Double] = [
        .nominal: 0.0, .fair: 0.0, .serious: 0.5, .critical: 2.0,
    ]

    /// The regulator OFF: no artificial wait in any thermal state.
    public static let disabled: [ThermalState: Double] = [
        .nominal: 0.0, .fair: 0.0, .serious: 0.0, .critical: 0.0,
    ]

    /// The table for a mode.
    public static func delays(for mode: ThermalRegulatorMode) -> [ThermalState: Double] {
        switch mode {
        case .enabled: return standard
        case .disabled: return disabled
        }
    }
}
