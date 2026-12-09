import Foundation
import EngineCore

// L-611 / L-612 / L-620 · The IMPORT SETTINGS — the device-local store
// behind the human's optional choices.
//
//   · "that instrument remover should allow an option to bypass it — it
//     should be optional"  → `removeInstruments` (default TRUE = today's
//     behaviour; FALSE = the bypass).
//   · "that thermal throttling or regulator should also be optional" →
//     `thermalRegulatorEnabled` (default TRUE = today's behaviour; FALSE = no
//     artificial waits between separation windows).
//   · "… is not being seperated based on the voice e.g T1" → `voiceSet`
//     (default `.mixed` = today's one-vocal-track shape; a per-voice set
//     asks the import to split the voices — the USER's choice, never a
//     detection, D-63 §3).
//
// PERSISTENCE (the GradingSettingsStore / J-405 precedent): ONE UserDefaults
// key holding a JSON payload; absent or corrupt ⇒ the defaults; the values
// are BOUNDED BY TYPE (two booleans), so there is no out-of-range value to
// clamp and nothing to reject at save.
//
// IT IS DEVICE-LOCAL USER DATA: it never enters a SongBundle and never
// changes a contract field. A bypassed import is a bundle with
// `hasInstrumental = false` and one VOCALS part — the same shape D-9 already
// defines for an a cappella import (V15).

public struct ImportSettings: Codable, Equatable, Sendable {

    /// TRUE (default): the separator runs and the bundle carries vocals +
    /// (possibly) an instrumental stem (D-9).
    public var removeInstruments: Bool
    /// TRUE (default): the driver paces itself against the thermal state
    /// (AGENTS §8). FALSE: no artificial waits.
    public var thermalRegulatorEnabled: Bool
    /// L-620: the song's VOICE SET — the user's choice, never a detection
    /// (D-63 §3). `.mixed` is today's one-vocal-track shape; a per-voice set
    /// asks the import to split the voices (each gets its own notes and its
    /// own best-effort stem — D-63 §4).
    public var voiceSet: VoiceSetPreset

    public static let `default` = ImportSettings()

    public init(removeInstruments: Bool = true,
                thermalRegulatorEnabled: Bool = true,
                voiceSet: VoiceSetPreset = .mixed) {
        self.removeInstruments = removeInstruments
        self.thermalRegulatorEnabled = thermalRegulatorEnabled
        self.voiceSet = voiceSet
    }

    /// The engine-facing mode for the instrument-removal choice.
    public var instrumentRemovalMode: InstrumentRemovalMode {
        removeInstruments ? .remove : .bypass
    }

    /// The engine-facing mode for the thermal-regulator choice.
    public var thermalRegulatorMode: ThermalRegulatorMode {
        thermalRegulatorEnabled ? .enabled : .disabled
    }

    /// The options handed to the engine for the NEXT import.
    public var importOptions: ImportOptions {
        ImportOptions(instrumentRemoval: instrumentRemovalMode,
                      thermalRegulator: thermalRegulatorMode,
                      voiceSet: voiceSet)
    }

    // MARK: Codable — EVERY key is optional in the payload: ABSENT ⇒ the
    // default applies. The synthesized decoder would demand every key; this
    // one never rejects a partial payload (the GradingSettings posture).
    //
    // L-620: the VOICE SET is decoded LENIENTLY, as a raw STRING: an
    // unknown name is `.mixed` (never a guess — D-63 §3) and it must NOT
    // take the other two choices down with it. A synthesized `decode` of
    // the enum would THROW on an unknown name, the whole payload would
    // fail, and the store would fall back to `.default` — silently
    // resetting the instrument-removal and thermal choices the human had
    // already made. So the raw string is read and mapped.

    private enum CodingKeys: String, CodingKey {
        case removeInstruments, thermalRegulatorEnabled, voiceSet
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawVoiceSet = try container.decodeIfPresent(String.self, forKey: .voiceSet)
        self.init(
            removeInstruments: try container.decodeIfPresent(Bool.self, forKey: .removeInstruments) ?? true,
            thermalRegulatorEnabled: try container.decodeIfPresent(Bool.self, forKey: .thermalRegulatorEnabled) ?? true,
            voiceSet: rawVoiceSet.flatMap(VoiceSetPreset.init(rawValue:)) ?? .mixed)
    }
}

/// The device-local store (the GradingSettingsStore pattern, J-405).
public enum ImportSettingsStore {

    /// The UserDefaults key (one payload; the version IS the key's name — a
    /// future schema change gets a new key and a migration, never a silent
    /// re-read of old data).
    public static let defaultsKey = "import.settings.v1"

    /// Reads the stored settings. ABSENT or CORRUPT ⇒ `.default` (never a
    /// crash, never a half-decoded struct).
    public static func load(from defaults: UserDefaults = .standard) -> ImportSettings {
        guard let payload = defaults.string(forKey: defaultsKey),
              let data = payload.data(using: .utf8) else { return .default }
        do {
            return try JSONDecoder().decode(ImportSettings.self, from: data)
        } catch {
            return .default
        }
    }

    /// Persists the settings. Both values are booleans, so there is nothing to
    /// reject at save (the C-19 weights rule has no analogue here).
    public static func save(_ settings: ImportSettings,
                            from defaults: UserDefaults = .standard) {
        guard let payload = try? JSONEncoder().encode(settings),
              let text = String(data: payload, encoding: .utf8) else { return }
        defaults.set(text, forKey: defaultsKey)
    }

    /// Clears the key — the next load reads `.default` (the defaults live in
    /// the type, not in the store).
    public static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }
}
