// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantGeometry

/// Every brush of every F.A.K.K.² map, rebuilt from its corners (T5.4).
@Suite("Brushes rebuilt from their corners", .tags(.retailData), MapSources.enabled)
struct RebuiltBrushTests {
    /// How the game's maps are read.
    private static let dialect = GameProfile.fakk2.map

    @Test(
        "A brush whose every wall is made from its corners has its shape and its textures",
        arguments: MapSources.mapPaths)
    func rebuilt(path: String) throws {
        let document = try MapDocument(
            bytes: #require(MapSources.bytes(at: path)), file: path, dialect: Self.dialect)
        var (count, refused, wrong, unheld, fewer) = (0, [String](), [String](), 0, 0)
        for entity in document.entities {
            for case .brush(let brush) in entity.primitives {
                let shape = BrushShape(brush, dialect: Self.dialect)
                guard shape.problem == nil else { continue }
                count += 1
                guard let corners = BrushCorners(brush, dialect: Self.dialect),
                    let change = brush.movingCorners(
                        Set(corners.points.indices), of: corners, by: .zero, dialect: Self.dialect,
                        locksTextures: true, keepsWalls: false)
                else {
                    refused.append("\(shape.box)")
                    continue
                }
                let new = BrushShape(change.brush, dialect: Self.dialect)
                if new.faces.count < shape.faces.count { fewer += 1 }
                let difference = Self.difference(shape, new)
                switch difference {
                case .none: break
                case .texture where !change.slidingWalls.isEmpty: unheld += 1
                default: wrong.append("\(shape.box): \(difference)")
                }
            }
        }
        #expect(refused.isEmpty, "\(refused.count) of \(count) refused: \(refused.prefix(3))")
        #expect(wrong.isEmpty, "\(wrong.count) of \(count) differ: \(wrong.prefix(5).joined(separator: "; "))")
        if unheld + fewer > 0 { print("T5.4 \(path): \(count) brushes, \(unheld) unheld, \(fewer) lost a sliver") }
    }

    /// How a rebuilt brush differs from the one before.
    private enum Difference {
        /// Not by more than the limits.
        case none

        /// A corner of one isn't on the surface of the other, by this many units.
        case corner(Double)

        /// A texture slid by this many texels.
        case texture(Double)
    }

    /// Returns how a rebuilt brush differs from the one before.
    ///
    /// - Parameters:
    ///   - old: The shape before.
    ///   - new: The shape after.
    /// - Returns: The difference.
    private static func difference(_ old: BrushShape, _ new: BrushShape) -> Difference {
        for (one, other) in [(old, new), (new, old)] {
            for corner in one.faces.flatMap(\.corners) {
                let miss = abs(other.faces.map { $0.plane.height(of: corner) }.max() ?? .infinity)
                if miss > 0.1 { return .corner(miss) }
            }
        }
        for face in old.faces where new.faces.count >= old.faces.count {
            guard let twin = new.faces.max(by: { twin(face, $0) < twin(face, $1) }) else { return .corner(.infinity) }
            let slide = face.corners.map { corner in
                let shift =
                    face.placement.coordinate(at: corner, pictureSize: .one)
                    - twin.placement.coordinate(at: corner, pictureSize: .one)
                return max(abs(shift.x), abs(shift.y))
            }
            let limit = 1.1 + (face.corners.map { abs(twin.plane.height(of: $0)) }.max() ?? 0)
            if let slide = slide.max(), slide > limit { return .texture(slide) }
        }
        return .none
    }

    /// Returns how much a wall is like another.
    ///
    /// - Parameters:
    ///   - face: The wall.
    ///   - other: The other wall.
    /// - Returns: The cosine of the angle between them.
    private static func twin(_ face: BrushShape.Face, _ other: BrushShape.Face) -> Double {
        (face.plane.normal * other.plane.normal).sum()
    }
}
