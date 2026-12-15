// The VAMP host's Swift seam (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHY THE `PERSONAL_RESEARCH_STACK` GUARD: D-68 §1 — in the COMMERCIAL
// configuration this file compiles to nothing and the app cannot reach a
// plugin at all.  The exclusion is a flip of one compilation condition, not
// a rip-out of the sources.
//
// WHAT IT EXPOSES: the two CONTRACT types the host converts the plugins'
// features into — a note event (a NoteTrack row) and a pitch frame (a
// PitchFrames row) — plus the plugin list with each plugin's licence and
// its D-68 distribution verdict.  The app shows that verdict in its
// licences screen; the licence is never laundered by the flag (D-68 §3).

#if PERSONAL_RESEARCH_STACK && canImport(VampHostShim)

import Foundation
import VampHostShim

/// One statically registered plugin.
public struct VampPluginDescriptor: Equatable {
    public let identifier: String
    public let name: String
    public let maker: String
    public let copyright: String
    public let licence: String
    public let sourceURL: String
    /// "ship" | "personal" | "study" — the D-68 distribution verdict.
    public let distribution: String
}

/// One note, in the contract's time domain.
public struct VampNoteEvent: Equatable {
    public let startS: Double
    public let endS: Double
    public let midi: Int
    public let confidence: Float
}

/// One pitch frame, in the contract's time domain.
public struct VampPitchFrame: Equatable {
    public let t: Double
    public let hz: Double
    public let confidence: Float
}

/// The result of one run.
public struct VampRunResult {
    public let notes: [VampNoteEvent]
    public let pitchFrames: [VampPitchFrame]
    public let elapsedSeconds: Double
    public let sampleRate: Double
    public let blockSize: Int
    public let stepSize: Int
}

/// The host's errors.
public enum VampHostError: Error, CustomStringConvertible {
    case unknownPlugin(String)
    case unsupported(String)
    case outOfMemory
    case unavailable(String)

    public var description: String {
        switch self {
        case .unknownPlugin(let message): return "unknown Vamp plugin: \(message)"
        case .unsupported(let message): return "the Vamp plugin could not run: \(message)"
        case .outOfMemory: return "the Vamp host ran out of memory"
        case .unavailable(let message): return "the Vamp host is unavailable: \(message)"
        }
    }
}

/// The static Vamp host, as Swift sees it.
public enum VampHost {
    /// Every statically registered plugin, in registry order.
    public static func availablePlugins() -> [VampPluginDescriptor] {
        let count = pitchnotes_vamp_plugin_count()
        guard count > 0 else { return [] }
        var plugins: [VampPluginDescriptor] = []
        plugins.reserveCapacity(Int(count))
        for index in 0..<count {
            var info = PitchnotesVampPluginInfo()
            guard pitchnotes_vamp_plugin_info(index, &info) == PITCHNOTES_VAMP_OK else { continue }
            plugins.append(VampPluginDescriptor(
                identifier: string(from: info.identifier),
                name: string(from: info.name),
                maker: string(from: info.maker),
                copyright: string(from: info.copyright),
                licence: string(from: info.licence),
                sourceURL: string(from: info.source_url),
                distribution: string(from: info.distribution)))
        }
        return plugins
    }

    /// Run a plugin over interleaved audio.
    public static func run(pluginID: String,
                           interleaved: [Float],
                           channelCount: Int,
                           sampleRate: Double) throws -> VampRunResult {
        var result = PitchnotesVampResult()
        let status = interleaved.withUnsafeBufferPointer { buffer in
            pitchnotes_vamp_run(pluginID,
                                buffer.baseAddress,
                                Int32(channelCount),
                                Int32(buffer.count / max(channelCount, 1)),
                                sampleRate,
                                &result)
        }
        defer { pitchnotes_vamp_result_free(&result) }
        switch status {
        case PITCHNOTES_VAMP_OK:
            break
        case PITCHNOTES_VAMP_ERR_UNKNOWN_PLUGIN:
            throw VampHostError.unknownPlugin(lastError())
        case PITCHNOTES_VAMP_ERR_UNSUPPORTED:
            throw VampHostError.unsupported(lastError())
        case PITCHNOTES_VAMP_ERR_OUT_OF_MEMORY:
            throw VampHostError.outOfMemory
        case PITCHNOTES_VAMP_ERR_UNAVAILABLE:
            throw VampHostError.unavailable(lastError())
        default:
            throw VampHostError.unsupported(lastError())
        }

        var notes: [VampNoteEvent] = []
        if let pointer = result.notes {
            for index in 0..<Int(result.note_count) {
                let note = pointer[index]
                notes.append(VampNoteEvent(startS: note.start_s,
                                           endS: note.end_s,
                                           midi: Int(note.midi),
                                           confidence: note.confidence))
            }
        }
        var pitchFrames: [VampPitchFrame] = []
        if let pointer = result.pitch_frames {
            for index in 0..<Int(result.pitch_frame_count) {
                let frame = pointer[index]
                pitchFrames.append(VampPitchFrame(t: frame.t,
                                                  hz: frame.hz,
                                                  confidence: frame.confidence))
            }
        }
        return VampRunResult(notes: notes,
                             pitchFrames: pitchFrames,
                             elapsedSeconds: result.elapsed_seconds,
                             sampleRate: result.sample_rate,
                             blockSize: Int(result.block_size),
                             stepSize: Int(result.step_size))
    }

    /// The host's version string.
    public static var version: String {
        string(from: pitchnotes_vamp_version())
    }

    private static func lastError() -> String {
        string(from: pitchnotes_vamp_last_error())
    }

    private static func string(from pointer: UnsafePointer<CChar>?) -> String {
        guard let pointer = pointer else { return "" }
        return String(cString: pointer)
    }
}

#endif // PERSONAL_RESEARCH_STACK && canImport(VampHostShim)
