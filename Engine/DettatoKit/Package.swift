// swift-tools-version: 5.9
import PackageDescription

// DettatoKit (R-07, PAUL lane, under D-67's solo deviation): the Apple-only
// ONNX Runtime seam for dettato's transcriber.
//
// WHY A SEPARATE PACKAGE: same reason as PitchORT — the ORT mirror's ObjC
// bindings are Apple-only (iOS 15 / macOS 14), so a dependency declared inside
// Engine/Package.swift would break `cd Engine && swift test` on Linux and the
// sibling ports (AGENTS §0).  The portable half — the HCQT front end, the
// windowing and the peak picker — lives in EngineCore (Foundation only); this
// package adds only the ONNX session that runs the exported graph.
//
// The model: dettato's transcriber, exported by
// `scripts/models/export_dettato_onnx.py` (opset 17, 69.3 MB, the GRU kept as
// the ONNX GRU op).  Upstream: github.com/kobimusic/dettato (Apache-2.0 CODE;
// the WEIGHTS are TIER B per D-45 — see NOTICE).  The weights NEVER enter git:
// they are fetched by URL + SHA256 through `scripts/models/download.py`.
let package = Package(
    name: "DettatoKit",
    platforms: [.iOS(.v16), .macOS(.v14)],
    products: [
        .library(name: "DettatoKit", targets: ["DettatoKit"]),
    ],
    dependencies: [
        // D-13 pin: mirror tag 1.24.2 (rev 7dbd851, re-hosted binaries D-18.2).
        .package(url: "https://github.com/thesagezm/onnxruntime-swift-package-manager", exact: "1.24.2"),
        // The portable core (the front end, the windowing, the peak picker).
        // The path dependency is `..` — the EngineCore package lives at
        // Engine/ (SPM keys local path deps by the path's basename, "Engine").
        .package(path: ".."),
    ],
    targets: [
        .target(
            name: "DettatoKit",
            dependencies: [
                .product(name: "onnxruntime", package: "onnxruntime-swift-package-manager"),
                .product(name: "EngineCore", package: "Engine"),
            ]),
        .testTarget(
            name: "DettatoKitTests",
            dependencies: [
                "DettatoKit",
                // The windowing lives in the portable core — the test asserts
                // the layout the wrapper uses, so the module is named
                // explicitly (SPM keys local path deps by the path's basename,
                // "Engine" — the same identity PitchORT uses).
                .product(name: "EngineCore", package: "Engine"),
            ]),
    ]
)
