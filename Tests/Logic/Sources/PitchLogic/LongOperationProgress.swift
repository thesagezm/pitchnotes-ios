import Foundation

// LongOperationProgress (L-618) — the ONE progress state every long operation
// in the app runs on.
//
// THE HUMAN'S RULE (their own words, item 9): "I want progresss indicators
// for everything that is not a toggle... a proces that takes some time should
// show the progress indicator whether download, import, processing etc."
//
// This module is that rule in ONE pure, unit-tested place. The screens
// (storage cleanup, the library's delete, the history, the corrections, the
// model files) all run the SAME state, so no screen can invent its own
// "spinner that never moves" or forget the disabled-while-running rule.
//
// FOUR RULES, ENFORCED HERE (not by convention):
//   1. AN OPERATION CANNOT START TWICE. `begin` on a running operation is
//      REJECTED — the control stays disabled, and a double tap cannot launch
//      two deletes.
//   2. THE FRACTION NEVER GOES BACKWARDS. `advance` is monotonic and clamped
//      to 0...1 — a bar that jumps backwards reads as a broken app.
//   3. AN OPERATION THAT CANNOT SAY HOW FAR IT IS IS INDETERMINATE. `fraction`
//      is nil ⇒ the UI shows a SPINNER, never a fake bar stuck at 0% (the
//      same honesty rule as C-12's "not assessable" — a number we do not have
//      is never rendered as a number we do).
//   4. ONLY A RUNNING OPERATION CHANGES. Every mutation outside the running
//      phase is refused, so a late callback from a finished operation cannot
//      resurrect it.
//
// The copy lives here too (the repo rule: the user-facing strings of a
// feature are unit-tested with its logic — ImportFlowRules' precedent).

// MARK: - The phase

/// Where a long operation is. `rawValue`s are stable (they may be persisted
/// in a log or a screenshot).
public enum LongOperationPhase: String, Equatable, Sendable {
    /// Nothing is running.
    case idle
    /// The operation is running — this is the only phase that shows a
    /// progress indicator.
    case running
    /// The operation finished successfully.
    case finished
    /// The operation stopped with an error.
    case failed
}

// MARK: - The state

/// One long operation's progress state.
public struct LongOperationProgress: Equatable, Sendable {

    /// Where the operation is.
    public private(set) var phase: LongOperationPhase = .idle
    /// The headline ("Deleting the imported songs…").
    public private(set) var title: String = ""
    /// The detail line ("Deleted 3 of 12 songs…") — nil when there is none.
    public private(set) var detail: String?
    /// How far along it is, 0...1. **nil = INDETERMINATE** (rule 3).
    public private(set) var fraction: Double?

    public init() {}

    /// True while the operation runs (the only phase that renders an
    /// indicator).
    public var isRunning: Bool { phase == .running }

    /// True when the operation can say how far along it is.
    public var isDeterminate: Bool { fraction != nil }

    // MARK: Transitions

    /// Starts the operation.
    ///
    /// - Parameters:
    ///   - title: the headline the indicator shows.
    ///   - detail: an optional first detail line.
    ///   - determinate: true when the operation can report a fraction.
    /// - Returns: **false when an operation is already running** (rule 1) —
    ///   the caller keeps its control disabled.
    @discardableResult
    public mutating func begin(title: String, detail: String? = nil,
                                determinate: Bool = false) -> Bool {
        guard !isRunning else { return false }
        phase = .running
        self.title = title
        self.detail = detail
        fraction = determinate ? 0 : nil
        return true
    }

    /// Reports progress.
    ///
    /// The fraction is CLAMPED to 0...1 and never decreases (rule 2). An
    /// operation that was indeterminate becomes determinate the first time it
    /// reports a fraction.
    ///
    /// - Returns: false when the operation is not running (rule 4).
    @discardableResult
    public mutating func advance(to newFraction: Double, detail: String? = nil) -> Bool {
        guard isRunning else { return false }
        let clamped = min(max(newFraction, 0), 1)
        if let current = fraction {
            fraction = max(current, clamped)
        } else {
            fraction = clamped
        }
        if let detail { self.detail = detail }
        return true
    }

    /// Replaces the detail line (the step label) without touching the
    /// fraction.
    @discardableResult
    public mutating func update(detail: String) -> Bool {
        guard isRunning else { return false }
        self.detail = detail
        return true
    }

    /// The operation finished. The fraction becomes 1.0.
    @discardableResult
    public mutating func finish(detail: String? = nil) -> Bool {
        guard isRunning else { return false }
        phase = .finished
        if let detail { self.detail = detail }
        fraction = 1.0
        return true
    }

    /// The operation stopped with an error. The fraction is left where it
    /// stopped (the screen says how far it got — never "100%" after a
    /// failure).
    @discardableResult
    public mutating func fail(_ detail: String) -> Bool {
        guard isRunning else { return false }
        phase = .failed
        self.detail = detail
        return true
    }

    /// Back to idle (the screen drops the indicator).
    public mutating func reset() {
        phase = .idle
        title = ""
        detail = nil
        fraction = nil
    }
}

// MARK: - The copy

/// The user-facing strings of the progress indicators. Unit-tested with the
/// logic above (the repo rule).
public enum LongOperationCopy {

    /// "Working…" as a suffix — the headline is the operation's own name.
    public static func working(_ title: String) -> String { "\(title)…" }

    // Storage (J-204's screen).
    public static let loadingStorage = "Loading the stored songs…"
    public static let deletingAllSongs = "Deleting the imported songs…"
    public static let cleaningUpInterrupts = "Cleaning up the interrupted imports…"

    /// The per-bundle detail of the delete-all ("Deleted 3 of 12 songs…").
    public static func deletedSongs(_ done: Int, of total: Int) -> String {
        guard total > 0 else { return "Nothing to delete." }
        return "Deleted \(done) of \(total) song\(total == 1 ? "" : "s")…"
    }

    // Library (J-202's screen).
    public static let loadingLibrary = "Loading the library…"
    public static func deletingSong(_ title: String) -> String {
        "Deleting “\(title)”…"
    }

    // History (J-404's screen).
    public static let loadingHistory = "Loading the session history…"
    public static let deletingSession = "Deleting the session…"

    // Note tracks / corrections (J-302's screen).
    public static let loadingCorrections = "Loading the saved corrections…"

    // Models (J-207's screen).
    public static let readingModelFile = "Reading the file and verifying its checksum…"

    /// The percentage an indicator speaks.
    public static func percent(_ fraction: Double) -> String {
        "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
    }
}
