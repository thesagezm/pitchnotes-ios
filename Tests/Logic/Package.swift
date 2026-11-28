// swift-tools-version: 5.9
import PackageDescription

// Pure-Swift logic core: scoring math, cents conversion, note-track parsing,
// UltraStar import/export, unison detection (AGENTS §6 logic-tests job).
// Runs with `swift test` on CI without audio hardware or Xcode.
//
// X-003/X-006 topology: contract TYPES (Part, NoteTrack, PitchFrame, validators)
// have ONE definition — Paul's EngineCore (CONTRACTS C-1 "no lane-local copies").
// PitchLogic consumes them via a local path dependency and adds Jess-lane logic
// on top (PitchMath, UnisonDetector). EngineCore is Foundation-only, so this
// package still compiles and tests on Linux with no audio hardware.
//
// Path: Engine/ is at the repo ROOT — two levels up from Tests/Logic (X-006
// correction of the original ../Engine quote; ruled by Leto in LOG).
// NOTE (J-FIX-101): for PATH dependencies SPM keys the package by its PATH
// identity (directory name 'Engine'), NOT the declared package name
// ('EngineCore') — and tools ≥5.2 makes the `package:` argument MANDATORY on
// .product(name:package:). So the correct reference is
// .product(name: "EngineCore", package: "Engine"): product name from
// Engine/Package.swift, package identity from the folder path.
//
// GRDB (J-404, D-55): the session-history store. PIN RULING D-55 —
// exactVersion 7.6.1 spelled `exact: "7.6.1"` in SwiftPM; a version bump is a
// Leto ruling (project.yml declares the SAME pin so the graph resolves ONE
// version). MIT; local-only persistence, never synced.
let package = Package(
    name: "PitchLogic",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "PitchLogic", targets: ["PitchLogic"]),
    ],
    dependencies: [
        .package(path: "../../Engine"),
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.6.1"),
    ],
    targets: [
        .target(
            name: "PitchLogic",
            dependencies: [
                .product(name: "EngineCore", package: "Engine"),
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            path: "Sources/PitchLogic"
        ),
        .testTarget(
            name: "PitchLogicTests",
            dependencies: [
                "PitchLogic",
                .product(name: "EngineCore", package: "Engine"),
            ],
            path: "Tests/PitchLogicTests"
        ),
    ]
)
