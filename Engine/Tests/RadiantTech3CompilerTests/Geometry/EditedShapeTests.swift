// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry
@testable import RadiantTech3Compiler

/// What the compiler builds from every F.A.K.K.² brush after it was changed, saved and read again (T4.3, T4.4).
@Suite("Edited brushes compile to what the editor shows", .tags(.retailData), MapSources.enabled)
struct EditedShapeTests {
    /// A change to try on every brush.
    enum Change: String, CaseIterable, Sendable {
        /// A move by an odd number of units.
        case move

        /// A quarter turn about the vertical.
        case quarterTurn

        /// A turn that leaves no wall on the grid.
        case turn

        /// A mirror image.
        case flip

        /// The change.
        var transform: MapTransform {
            switch self {
            case .move: .move(by: [13, -27, 5])
            case .quarterTurn: .turn(.z, degrees: 90, about: [8, 24, 0])
            case .turn: .turn(.z, degrees: 15, about: [8, 24, 0]).then(.turn(.x, degrees: 30, about: .zero))
            case .flip: .flip(.x, about: [8, 0, 0])
            }
        }

        /// The farthest a texture may slide, in texels, or `nil` where the format can't hold it.
        var largestSlide: Double? { self == .turn ? nil : 0.55 }
    }

    /// How the game's maps are read.
    private static let dialect = GameProfile.fakk2.map

    @Test("Changed brushes compile as shown, and their textures stay", arguments: MapSources.mapPaths, Change.allCases)
    func changes(path: String, change: Change) throws {
        var document = try open(path)
        let transform = change.transform
        var (slides, count, refused, farthest, unheld) = ([String](), 0, 0, 0.0, 0)
        let ids = Set(document.entities.flatMap(\.primitives).map(\.id))
        try document.updatePrimitives(ids) { primitive in
            guard case .brush(let brush) = primitive else { return }
            let before = BrushShape(brush, dialect: Self.dialect)
            guard before.problem == nil else { return }
            count += 1
            guard let changed = brush.transformed(by: transform, dialect: Self.dialect, locksTextures: true) else {
                refused += 1
                return
            }
            primitive = .brush(changed)
            let after = BrushShape(changed, dialect: Self.dialect)
            for old in before.faces {
                guard let new = after.faces.first(where: { $0.index == old.index }) else { continue }
                let slide = old.corners.map { Self.slide(from: old, to: new, at: $0, transform) }.max() ?? 0
                farthest = max(farthest, slide)
                guard let limit = change.largestSlide, slide > limit else { continue }
                if Self.isLaidAnotherWay(old.plane, new.plane, transform) {
                    unheld += 1
                } else {
                    slides.append("brush \(count) \(old.plane) \(new.plane): \(slide)")
                }
            }
        }
        #expect(refused == 0, "\(refused) of \(count) refused")
        #expect(slides.isEmpty, "\(slides.count): \(slides.prefix(5).joined(separator: "; "))")
        try expectCompiles(document, path)
        if unheld > 0 { print("T4.4 \(path) \(change): \(unheld) walls the format can't hold") }
        if change == .turn { print("T4.4 \(path): \(count) brushes, textures slide by \(farthest) texels at most") }
    }

    @Test("Both halves of every cut brush compile as shown", arguments: MapSources.mapPaths)
    func cuts(path: String) throws {
        var document = try open(path)
        for entity in document.entities {
            var halves: [MapDocument.Primitive] = []
            var whole: Set<MapDocument.ObjectID> = []
            for case .brush(let brush) in entity.primitives {
                let shape = BrushShape(brush, dialect: Self.dialect)
                guard shape.problem == nil else { continue }
                let middle = shape.box.center
                let plane = MapPlanePoints(middle + [0, 32, 11], middle, middle + [32, 0, 7])
                guard let parts = brush.cut(by: plane, dialect: Self.dialect) else { continue }
                guard let front = parts.front, let back = parts.back else { continue }
                whole.insert(brush.id)
                halves += [.brush(front), .brush(back)]
            }
            try document.add(halves, to: entity.id)
            try document.remove(whole)
        }
        try expectCompiles(document, path)
    }

    /// Reads a map.
    ///
    /// - Parameter path: The map.
    /// - Returns: The map.
    /// - Throws: An error when it can't be read.
    private func open(_ path: String) throws -> MapDocument {
        try MapDocument(bytes: #require(MapSources.bytes(at: path)), file: path, dialect: Self.dialect)
    }

    /// Saves a map, and checks that the compiler builds every brush the way the editor shows it.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - path: Its name.
    /// - Throws: An error when the saved map can't be read.
    private func expectCompiles(_ document: MapDocument, _ path: String) throws {
        let bytes = document.bytes
        let source = try MapSource(bytes: bytes, file: path)
        let saved = try MapDocument(bytes: bytes, file: path, dialect: Self.dialect)
        let shaders = try GeometryTestData.plainShaders()
        var differences: [String] = []
        for (number, entity) in saved.entities.enumerated() {
            for (place, primitive) in entity.primitives.enumerated() {
                guard case .brush(let brush) = primitive,
                    case .brush(let compiled) = source.entities[number].primitives[place]
                else { continue }
                let found = EditorShapeTests.differences(brush, compiled, shaders: shaders, overhang: 0.02)
                differences += found.map { "entity \(number) primitive \(place): \($0)" }
            }
        }
        #expect(differences.isEmpty, "\(differences.count): \(differences.prefix(5).joined(separator: "; "))")
    }

    /// Returns `true` if a wall faces two axes alike, and the change made the compiler choose the other one.
    ///
    /// The oldest format can only lay a texture along the axis the compiler chooses.
    ///
    /// - Parameters:
    ///   - old: The wall's plane before.
    ///   - new: The wall's plane after.
    ///   - change: The change.
    /// - Returns: `true` if the texture is laid along another side of the wall than before.
    private static func isLaidAnotherWay(_ old: FacePlane, _ new: FacePlane, _ change: MapTransform) -> Bool {
        var axis = SIMD3<Double>.zero
        axis[old.textureAxis] = 1
        let sizes = [old.normal.x, old.normal.y, old.normal.z].map(abs).sorted()
        return sizes[2] - sizes[1] < 1e-4 && abs(change.turned(axis)[new.textureAxis]) < 0.5
    }

    /// Returns how far a corner's place on the picture went.
    ///
    /// - Parameters:
    ///   - old: The face before.
    ///   - new: The face after.
    ///   - corner: The corner before.
    ///   - change: The change.
    /// - Returns: The distance across or down, the larger, in texels.
    private static func slide(
        from old: BrushShape.Face, to new: BrushShape.Face, at corner: MapPoint, _ change: MapTransform
    ) -> Double {
        let first = old.placement.coordinate(at: corner, pictureSize: .one)
        let second = new.placement.coordinate(at: change(corner), pictureSize: .one)
        return max(abs(first.x - second.x), abs(first.y - second.y))
    }
}
