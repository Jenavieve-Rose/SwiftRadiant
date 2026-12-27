// swift-tools-version: 6.4
// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import PackageDescription

/// The settings every SwiftRadiant module compiles with.
///
/// They turn on four upcoming language features and strict memory safety, and make every warning an error.
/// Strictness is a project rule, not a per-target choice (design doc, Standards).
let strictSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .strictMemorySafety(),
    .treatAllWarnings(as: .error),
]

/// An engine module and the modules it may import.
///
/// ``engineModules`` lists one for each module, and the package makes a library product, a target and a test
/// target from each entry.
///
/// ```swift
/// EngineModule(name: "RadiantMap", dependencies: ["RadiantFoundation"])
/// ```
struct EngineModule {
    /// The module's name, which is also its target, its library product and its folder in `Sources`.
    let name: String

    /// The names of the engine modules this one may import.
    let dependencies: [String]

    /// A Boolean value that indicates whether the module has a `Resources` folder, which is copied beside it.
    var hasResources = false

    /// A Boolean value that indicates whether the module has symbols of its own, in `Symbols.xcassets`.
    var hasSymbols = false
}

/// The engine's modules, from the lowest layer to the highest.
///
/// This table *is* the layering of the design doc's architecture: a module can only reach what is listed here,
/// so nothing depends upward. A phase adds its modules with their first code.
let engineModules: [EngineModule] = [
    // Base
    EngineModule(name: "RadiantFoundation", dependencies: []),
    EngineModule(name: "RadiantFileSystem", dependencies: ["RadiantFoundation"]),
    // Data
    EngineModule(name: "RadiantImages", dependencies: ["RadiantFoundation"]),
    EngineModule(name: "RadiantShaders", dependencies: ["RadiantFoundation"]),
    EngineModule(name: "RadiantModels", dependencies: ["RadiantFoundation"]),
    EngineModule(name: "RadiantBSP", dependencies: ["RadiantFoundation"]),
    EngineModule(name: "RadiantCollision", dependencies: ["RadiantBSP", "RadiantFoundation"]),
    EngineModule(name: "RadiantMap", dependencies: ["RadiantFoundation"]),
    EngineModule(name: "RadiantGeometry", dependencies: ["RadiantMap", "RadiantFoundation"]),
    EngineModule(name: "RadiantEntities", dependencies: ["RadiantFoundation"], hasResources: true),
    EngineModule(name: "RadiantScripts", dependencies: ["RadiantFoundation"], hasResources: true),
    // Games
    EngineModule(
        name: "RadiantGames",
        dependencies: [
            "RadiantEntities", "RadiantFileSystem", "RadiantGeometry", "RadiantImages", "RadiantMap", "RadiantModels",
            "RadiantShaders", "RadiantFoundation",
        ]),
    // Editing
    EngineModule(
        name: "RadiantEditor",
        dependencies: [
            "RadiantGames", "RadiantGeometry", "RadiantEntities", "RadiantMap", "RadiantScripts", "RadiantFoundation",
        ]),
    EngineModule(
        name: "RadiantRenderer",
        dependencies: ["RadiantGeometry", "RadiantImages", "RadiantMap", "RadiantFoundation"]),
    // Interface
    EngineModule(
        name: "RadiantInterface",
        dependencies: [
            "RadiantCompile", "RadiantEditor", "RadiantRenderer", "RadiantGames", "RadiantGeometry", "RadiantEntities",
            "RadiantFileSystem", "RadiantImages", "RadiantMap", "RadiantScripts", "RadiantFoundation",
        ], hasSymbols: true),
    // Compilers
    EngineModule(
        name: "RadiantTech3Compiler",
        dependencies: [
            "RadiantMap", "RadiantBSP", "RadiantModels", "RadiantShaders", "RadiantImages", "RadiantFileSystem",
            "RadiantFoundation",
        ]),
    EngineModule(
        name: "RadiantCompile",
        dependencies: [
            "RadiantTech3Compiler", "RadiantGames", "RadiantFileSystem", "RadiantMap", "RadiantFoundation",
        ]),
]

/// What a module's tests import besides the module, its own dependencies and `RadiantTestSupport`.
let extraTestDependencies: [String: [String]] = [
    "RadiantImages": ["RadiantFileSystem"],
    "RadiantScripts": ["RadiantFileSystem"],
    "RadiantShaders": ["RadiantBSP", "RadiantFileSystem"],
    "RadiantModels": ["RadiantFileSystem"],
    "RadiantBSP": ["RadiantFileSystem"],
    "RadiantGeometry": ["RadiantGames"],
    "RadiantCollision": ["RadiantFileSystem"],
    "RadiantRenderer": ["RadiantGames"],
    "RadiantTech3Compiler": [
        "RadiantCollision", "RadiantEditor", "RadiantEntities", "RadiantGames", "RadiantGeometry",
    ],
]

/// The names of the modules whose test folder has a `Fixtures` folder, which the build leaves out.
///
/// Tests read fixtures from the source tree beside them, so the folder is kept out of the target rather than
/// copied into it.
let modulesWithFixtures = engineModules.map(\.name).filter { name in
    FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Tests/\(name)Tests/Fixtures")
}

/// The engine package: a library and a test target for each engine module, and the `radianttool` executable.
let package = Package(
    name: "SwiftRadiantEngine",
    platforms: [.macOS(.v27)],
    products: engineModules.map { .library(name: $0.name, targets: [$0.name]) } + [
        .executable(name: "radianttool", targets: ["radianttool"])
    ],
    targets: engineModules.map { module in
        .target(
            name: module.name,
            dependencies: module.dependencies.map { .byName(name: $0) },
            resources: (module.hasResources ? [.copy("Resources")] : [])
                + (module.hasSymbols ? [.process("Symbols.xcassets")] : []),
            swiftSettings: strictSwiftSettings
        )
    } + [
        .executableTarget(
            name: "radianttool",
            dependencies: [
                "RadiantCompile", "RadiantTech3Compiler", "RadiantEditor", "RadiantGames", "RadiantEntities",
                "RadiantFileSystem", "RadiantGeometry", "RadiantImages", "RadiantMap", "RadiantFoundation",
            ],
            swiftSettings: strictSwiftSettings),
        .target(
            name: "RadiantTestSupport", dependencies: ["RadiantFileSystem", "RadiantFoundation"],
            path: "Tests/RadiantTestSupport", swiftSettings: strictSwiftSettings),
        .testTarget(
            name: "RadiantTestSupportTests", dependencies: ["RadiantTestSupport"],
            swiftSettings: strictSwiftSettings),
    ]
        + engineModules.map { module in
            .testTarget(
                name: "\(module.name)Tests",
                dependencies: ([module.name, "RadiantTestSupport"] + module.dependencies
                    + (extraTestDependencies[module.name] ?? [])).map { .byName(name: $0) },
                exclude: modulesWithFixtures.contains(module.name) ? ["Fixtures"] : [],
                swiftSettings: strictSwiftSettings
            )
        },
    swiftLanguageModes: [.v6]
)
