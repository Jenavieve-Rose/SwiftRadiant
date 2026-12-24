// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantShaders
import Testing

@testable import RadiantGames

/// Every profile agrees with the capability table of the design doc's section 6.
///
/// The table is written out again here, so a change to a profile that nobody meant fails.
@Suite("Capability table")
struct CapabilityTableTests {
    /// One game's column of the table.
    struct Column: Sendable, CustomTestStringConvertible {
        /// The game.
        let game: GameID
        /// The bytes that begin a BSP, or an empty string when the version comes first.
        let signature: String
        /// The BSP's version.
        let version: Int32
        /// Where textures come from.
        let textures: TextureSource
        /// What the editor offers.
        let features: Set<EditingFeature>
        /// The kinds of model.
        let models: Set<ModelFormat>
        /// The compile stages, in order.
        let stages: [CompileStage.Kind]

        var testDescription: String { game.rawValue }
    }

    /// The table for the four games of version 0.9.
    static let table = [
        Column(
            game: .quake, signature: "", version: 29, textures: .wad, features: [], models: [.mdl, .bsp],
            stages: [.geometry, .visibility, .light]),
        Column(
            game: .quake2, signature: "IBSP", version: 38, textures: .wal,
            features: [.detailBrushes, .areaPortals, .faceFlags, .faceLightValue], models: [.md2],
            stages: [.geometry, .visibility, .light]),
        Column(
            game: .quake3, signature: "IBSP", version: 46, textures: .shaders(.first),
            features: [.patches, .detailBrushes, .areaPortals], models: [.md3],
            stages: [.geometry, .visibility, .light, .botAreas]),
        Column(
            game: .fakk2, signature: "FAKK", version: 12, textures: .shaders(.last),
            features: [
                .patches, .detailBrushes, .areaPortals, .faceParameters, .faceLighting, .faceSubdivision, .scripts,
            ],
            models: [.tiki],
            stages: [.geometry, .visibility, .light]),
    ]

    @Test("Each profile equals its column", arguments: table)
    func matches(_ column: Column) {
        let profile = GameProfile.profile(for: column.game)
        #expect(profile.id == column.game)
        #expect(profile.bsp == BSPFormat(signature: column.signature, version: column.version))
        #expect(profile.textures == column.textures)
        #expect(profile.features == column.features)
        #expect(profile.models == column.models)
        #expect(profile.stages.map(\.kind) == column.stages)
    }

    @Test("There is one profile for each game")
    func oneEach() {
        #expect(GameProfile.all.map(\.id) == GameID.allCases)
        #expect(Set(Self.table.map(\.game)) == Set(GameID.allCases))
        #expect(Set(GameProfile.all.map(\.name)).count == GameID.allCases.count)
    }
}
