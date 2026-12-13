import Foundation

// ModelFileLocator (D-72) — WHERE the app finds a model's VERIFIED file:
// the ON-DEVICE CACHE first, then a copy inside the app bundle, then nil.
//
// THE HUMAN'S RULING (D-72, superseding D-64 ruling 4 / L-629): "going
// forward the weights/models/sourcefiles that are needed should be
// linked(weblink/source) to the download in the models section... coming
// preinstalled is making the ipa bigger than it needs to be". So the DEFAULT
// build ships NO weights: the app bundle carries the code and the manifest
// (a few KB), and each model is fetched ONCE from the Models section,
// verified against the manifest's SHA256 there, cached, and never needed
// again — airplane mode works from then on (AGENTS hard constraint 1).
//
// THE BUNDLE IS STILL CHECKED, SECOND. A future build may deliberately ship a
// weight (a "core lite" build), and the bundle's copy is then the one
// verified for THAT build. The order is CACHE → BUNDLE → nil, so a download
// the human made is never second-guessed by a bundle copy, and a bundled
// copy is used when nothing was downloaded.
//
// THE ONE NAMING SCHEME: a bundled file carries the SAME canonical name as a
// cached one — `<name>-<sha256[:16]>` — because the name is derived from the
// manifest entry alone. That is what makes the lookup self-checking: the app
// asks for the name the manifest IMPLIES, so a file from an older manifest
// (an older sha) is simply not found, and nothing is trusted on the
// strength of a bare model name.
//
// A MISSING MODEL IS A STATED STATE, never a silent no-op: `locate` returns
// nil, the Models screen says "Not downloaded yet." and points at the
// download, and an import that needs the model says exactly which model is
// missing and where to get it.
//
// Nothing here reads a file — the decision is pure, and the caller injects
// `fileExists`.

/// Where a model's verified file is.
public enum ModelFileLocator {

    /// A verified model file and where it is.
    public enum Location: Equatable {
        /// In the app's on-device cache — a one-time download, or a file the
        /// human chose (L-628); verified when it was cached. THE DEFAULT
        /// BUILD'S SOURCE (D-72).
        case cached(URL)
        /// Inside the app bundle — a build that deliberately ships a weight
        /// set. Rides with the build; never downloaded.
        case bundled(URL)

        /// The file, wherever it is.
        public var url: URL {
            switch self {
            case .cached(let url), .bundled(let url): return url
            }
        }
    }

    /// The folder a bundled weight set would occupy: `<App>/bundled/`.
    ///
    /// The DEFAULT build has no such folder (D-72 — `project.yml` no longer
    /// references `Models/bundled`, and CI no longer downloads or embeds the
    /// weights). The name stays because a future build that DOES ship a
    /// weight set needs one canonical place for it.
    public static let bundledFolderName = "bundled"

    /// The path a model's bundled copy has under a bundle root — whether or
    /// not it is there.
    public static func bundledURL(for entry: ModelManifestEntry, in bundleRoot: URL) -> URL {
        bundleRoot.appendingPathComponent(bundledFolderName, isDirectory: true)
            .appendingPathComponent(ModelCacheNaming.fileName(name: entry.name, sha256: entry.sha256))
    }

    /// Find a model's verified file: the CACHED copy first, then the one in
    /// the bundle, then nil (the model is not on this device).
    ///
    /// - Parameters:
    ///   - bundleRoot: the app bundle's resource root, or nil when there is
    ///     no bundle to look in (a preview, a test).
    ///   - fileExists: injected so the rule is testable without a filesystem.
    public static func locate(
        _ entry: ModelManifestEntry,
        bundleRoot: URL?,
        cacheDirectory: URL,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> Location? {
        let cached = ModelCacheNaming.cachedURL(
            name: entry.name, sha256: entry.sha256, in: cacheDirectory)
        if fileExists(cached) { return .cached(cached) }
        if let bundleRoot {
            let bundled = bundledURL(for: entry, in: bundleRoot)
            if fileExists(bundled) { return .bundled(bundled) }
        }
        return nil
    }
}

/// The Models screen's copy for a model that is not installed yet, and for
/// one that a build chose to ship (unit-tested with the rule — the repo
/// rule).
public enum ModelFileLocatorCopy {

    /// The row's status when the model is NOT on this device — never
    /// "ready" (it is not), never "bundled" (the default build ships no
    /// weights, D-72), and never "clean": where a weight lives changes
    /// nothing about a weight set's tier (D-46), and the row keeps its
    /// manifest license line.
    public static let missingStatus =
        "Not downloaded yet — download it once below (or use a file from Files), and it is verified against the manifest checksum."

    /// The row's status when a build deliberately ships the weight — never
    /// "Downloaded" (nothing was).
    public static let bundledStatus =
        "Bundled with this build — verified against the manifest checksum when the app was built."

    /// The section note for the default build: the weights are NOT here.
    public static let downloadNote =
        "The weights are not installed with the app: each one is downloaded once from the project "
        + "model repo, verified against the manifest checksum, cached, and never needed again — "
        + "after that, airplane mode works end to end (AGENTS hard constraint 1). Model files never "
        + "enter git, and each row links the source it is fetched from."

    /// The section note when this build carries its weights.
    public static let bundledNote =
        "This build carries some of its model weights, each verified against the manifest checksum "
        + "when the app was built. A model this build does not carry is downloaded once or taken from "
        + "a file you choose; either way its checksum is verified before anything is cached."

    /// The source shown to the human for a model (D-72): the URL's host + its
    /// path, without the scheme and without a bare "https://" — the full URL
    /// is long, the row is narrow, and the human still needs to recognise
    /// where the bytes come from. The LINK itself carries the full URL.
    public static func sourceText(for url: URL) -> String {
        guard let host = url.host, !host.isEmpty else { return url.absoluteString }
        let path = url.path.isEmpty ? "/" : url.path
        return "\(host)\(path)"
    }
}
