import XCTest
@testable import PitchLogic
import EngineCore

// L-611 / L-612 · The import settings store + the copy for the two optional
// choices.
//
// THE STORE'S POSTURE (the GradingSettingsStore / J-405 precedent): absent or
// corrupt ⇒ the defaults; every key optional ⇒ a partial payload keeps the
// default for the missing key; device-local user data that never enters a
// SongBundle.

final class ImportSettingsTests: XCTestCase {

    private func makeDefaults() -> UserDefaults {
        let suite = "import.settings.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - The store

    /// Absent ⇒ the defaults: remove instruments, keep the regulator on.
    /// (These are today's behaviours — the hotfix ADDS the choices, it does
    /// not change what an import does by default.)
    func testAbsentPayloadReadsTheDefaults() {
        let defaults = makeDefaults()
        let settings = ImportSettingsStore.load(from: defaults)
        XCTAssertTrue(settings.removeInstruments)
        XCTAssertTrue(settings.thermalRegulatorEnabled)
    }

    /// A round trip keeps both choices.
    func testRoundTripKeepsBothChoices() {
        let defaults = makeDefaults()
        let settings = ImportSettings(removeInstruments: false, thermalRegulatorEnabled: false)
        ImportSettingsStore.save(settings, from: defaults)
        let loaded = ImportSettingsStore.load(from: defaults)
        XCTAssertFalse(loaded.removeInstruments)
        XCTAssertFalse(loaded.thermalRegulatorEnabled)
    }

    /// A corrupt payload ⇒ the defaults (never a crash, never half a struct).
    func testCorruptPayloadFallsBackToTheDefaults() {
        let defaults = makeDefaults()
        defaults.set("not json at all", forKey: ImportSettingsStore.defaultsKey)
        let settings = ImportSettingsStore.load(from: defaults)
        XCTAssertTrue(settings.removeInstruments)
        XCTAssertTrue(settings.thermalRegulatorEnabled)
    }

    /// A PARTIAL payload keeps the default for the missing key (the absence
    /// posture: an old payload never loses a choice silently).
    func testPartialPayloadKeepsTheMissingDefaults() {
        let defaults = makeDefaults()
        defaults.set("{\"removeInstruments\":false}", forKey: ImportSettingsStore.defaultsKey)
        let settings = ImportSettingsStore.load(from: defaults)
        XCTAssertFalse(settings.removeInstruments, "the stored choice is honoured")
        XCTAssertTrue(settings.thermalRegulatorEnabled, "the absent key keeps its default")
    }

    /// Clear ⇒ the defaults come back.
    func testClearRestoresTheDefaults() {
        let defaults = makeDefaults()
        ImportSettingsStore.save(ImportSettings(removeInstruments: false), from: defaults)
        ImportSettingsStore.clear(from: defaults)
        XCTAssertTrue(ImportSettingsStore.load(from: defaults).removeInstruments)
    }

    // MARK: - The mapping into the engine's vocabulary

    /// The app and the engine name the SAME values (one source of truth).
    func testSettingsMapOntoTheEngineOptions() {
        let defaults = ImportSettings(removeInstruments: false, thermalRegulatorEnabled: false)
        XCTAssertEqual(defaults.instrumentRemovalMode, .bypass)
        XCTAssertEqual(defaults.thermalRegulatorMode, .disabled)
        let options = defaults.importOptions
        XCTAssertEqual(options.instrumentRemoval, .bypass)
        XCTAssertEqual(options.thermalRegulator, .disabled)

        let standard = ImportSettings.default.importOptions
        XCTAssertEqual(standard.instrumentRemoval, .remove)
        XCTAssertEqual(standard.thermalRegulator, .enabled)
    }

    // MARK: - The voice set (L-620)

    /// The DEFAULT voice set is `.mixed` — today's one-vocal-track shape.
    /// The split is opt-in: an import must never start splitting voices
    /// because the app guessed a voicing (D-63 §3).
    func testTheDefaultVoiceSetIsMixed() {
        XCTAssertEqual(ImportSettings.default.voiceSet, .mixed)
        XCTAssertEqual(ImportSettings().voiceSet, .mixed)
    }

    /// A round trip keeps the voice set.
    func testTheVoiceSetSurvivesARoundTrip() {
        let defaults = makeDefaults()
        let settings = ImportSettings(removeInstruments: false,
                                      thermalRegulatorEnabled: true,
                                      voiceSet: .barbershopQuintet)
        ImportSettingsStore.save(settings, from: defaults)
        let loaded = ImportSettingsStore.load(from: defaults)
        XCTAssertEqual(loaded.voiceSet, .barbershopQuintet)
        XCTAssertFalse(loaded.removeInstruments)
        XCTAssertTrue(loaded.thermalRegulatorEnabled)
    }

    /// An OLD payload (written before the voice set existed) reads `.mixed`
    /// — the absence is the default, never a failure.
    func testAnOldPayloadWithoutTheVoiceSetReadsMixed() {
        let defaults = makeDefaults()
        defaults.set("{\"removeInstruments\":false,\"thermalRegulatorEnabled\":false}",
                     forKey: ImportSettingsStore.defaultsKey)
        let settings = ImportSettingsStore.load(from: defaults)
        XCTAssertEqual(settings.voiceSet, .mixed)
        XCTAssertFalse(settings.removeInstruments, "the other choices are untouched")
        XCTAssertFalse(settings.thermalRegulatorEnabled)
    }

    /// An UNKNOWN voice-set name reads `.mixed` — and it must NOT take the
    /// other two choices down with it. A synthesized enum decode would
    /// THROW, the whole payload would fail, and the store would fall back
    /// to `.default` — silently resetting choices the human had already
    /// made.
    func testAnUnknownVoiceSetNameReadsMixedAndKeepsTheOtherChoices() {
        let defaults = makeDefaults()
        defaults.set("{\"removeInstruments\":false,\"thermalRegulatorEnabled\":true,\"voiceSet\":\"aCapellaSextet\"}",
                     forKey: ImportSettingsStore.defaultsKey)
        let settings = ImportSettingsStore.load(from: defaults)
        XCTAssertEqual(settings.voiceSet, .mixed, "an unknown name is never a guess")
        XCTAssertFalse(settings.removeInstruments, "the stored choice survives")
        XCTAssertTrue(settings.thermalRegulatorEnabled, "the stored choice survives")
    }

    /// The voice set reaches the engine's options — the app and the engine
    /// name the SAME value (one source of truth).
    func testTheVoiceSetCarriesIntoTheImportOptions() {
        let settings = ImportSettings(voiceSet: .barbershopQuartet)
        XCTAssertEqual(settings.importOptions.voiceSet, .barbershopQuartet)
        XCTAssertEqual(ImportSettings.default.importOptions.voiceSet, .mixed)
    }

    // MARK: - The copy

    /// The instrument-removal copy states what the NEXT IMPORT will do — the
    /// old line ("Instruments are removed automatically") is what the human
    /// complained about, and it must not come back in the bypass state.
    func testInstrumentRemovalCopyStatesWhatWillHappen() {
        let removing = ImportInstrumentRemovalCopy.summary(for: .remove)
        XCTAssertTrue(removing.contains("removed automatically"))
        XCTAssertTrue(removing.contains("a cappella"))

        let bypassing = ImportInstrumentRemovalCopy.summary(for: .bypass)
        XCTAssertFalse(bypassing.contains("removed automatically"))
        XCTAssertTrue(bypassing.contains("No instrument removal runs"))
        XCTAssertTrue(bypassing.contains("one vocal track"))

        // The explanation names WHY a person would bypass.
        XCTAssertTrue(ImportInstrumentRemovalCopy.explanation(for: .bypass)
            .contains("a cappella"))
        // The result line says what actually happened after the import.
        XCTAssertTrue(ImportInstrumentRemovalCopy.resultLine(for: .bypass)
            .contains("no separation was run"))
    }

    /// The thermal copy states the trade-off in BOTH states — a switch that
    /// silently changes the device's behaviour is not an honest switch.
    func testThermalCopyStatesTheTradeOff() {
        let on = ImportThermalRegulatorCopy.explanation(for: true)
        XCTAssertTrue(on.contains("slows down"))
        XCTAssertTrue(on.contains("warm"))

        let off = ImportThermalRegulatorCopy.explanation(for: false)
        XCTAssertTrue(off.contains("full speed"))
        XCTAssertTrue(off.contains("hotter"), "the cost of turning it off is stated")

        // The state line only appears when the device is actually warm AND
        // the regulator is on (otherwise it would contradict the toggle).
        XCTAssertNil(ImportThermalRegulatorCopy.stateLine(enabled: true, level: .nominal))
        XCTAssertNil(ImportThermalRegulatorCopy.stateLine(enabled: true, level: .fair))
        XCTAssertNotNil(ImportThermalRegulatorCopy.stateLine(enabled: true, level: .serious))
        XCTAssertNotNil(ImportThermalRegulatorCopy.stateLine(enabled: true, level: .critical))
        XCTAssertNil(ImportThermalRegulatorCopy.stateLine(enabled: false, level: .critical),
                     "with the regulator off there is no pacing to announce")
    }
}
