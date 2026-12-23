// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantGames
@testable import RadiantTech3Compiler

/// The editor's shapes against the compiler's, on every F.A.K.K.² map (T3.3, T3.4).
///
/// The compiler's are taken before an entity's brushes are moved to its origin, where the editor shows them.
@Suite("The editor's shapes match the compiler's", .tags(.retailData), MapSources.enabled)
struct EditorShapeTests {
    /// The largest difference allowed between two corners, in the map's units, and two texture places, in texels.
    private static let tolerance = 0.1

    /// How the game's maps are read.
    private static let dialect = GameProfile.fakk2.map

    @Test("Every face has the compiler's corners and texture", arguments: MapSources.mapPaths)
    func brushes(path: String) throws {
        let bytes = try #require(MapSources.bytes(at: path))
        let source = try MapSource(bytes: bytes, file: path)
        let document = try MapDocument(bytes: bytes, file: path, dialect: Self.dialect)
        let shaders = try GeometryTestData.plainShaders()
        var differences: [String] = []
        for (number, entity) in document.entities.enumerated() {
            for (place, primitive) in entity.primitives.enumerated() {
                let compiled = source.entities[number].primitives[place]
                if case .brush(let brush) = primitive, case .brush(let compiled) = compiled {
                    let found = Self.differences(brush, compiled, shaders: shaders)
                    differences += found.map { "entity \(number) primitive \(place): \($0)" }
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.count): \(differences.prefix(8).joined(separator: "; "))")
    }

    @Test("Every patch is divided like the compiler's", arguments: MapSources.mapPaths)
    func patches(path: String) throws {
        let bytes = try #require(MapSources.bytes(at: path))
        let document = try MapDocument(bytes: bytes, file: path, dialect: Self.dialect)
        for entity in document.entities {
            for case .patch(let patch) in entity.primitives {
                let shown = PatchShape(patch.shape, tolerance: 4)
                var mesh = Self.mesh(patch.shape).subdivided(maxError: 4, minLength: 99999)
                mesh.putOnCurve()
                mesh.makeNormals()
                // Every point the editor keeps is one of the compiler's, and looks the same way.
                let isFound = shown.vertices.allSatisfy { Self.isIn(mesh, $0) }
                #expect(isFound && !shown.vertices.isEmpty, "\(patch.shape.texture)")
            }
        }
    }

    /// Compares a brush's faces.
    ///
    /// - Parameters:
    ///   - brush: The editor's brush.
    ///   - source: The compiler's.
    ///   - shaders: No shaders, so that no brush is left out for what it is made of.
    ///   - overhang: How far one solid may stick out of the other for a corner to be let slide along its edge, as a
    ///     very sharp one does when a wall changes in its last digit. With `nil` no corner may.
    /// - Returns: What differs.
    static func differences(
        _ brush: MapDocument.Brush, _ source: MapBrush, shaders: GeometryShaders, overhang: Double? = nil
    ) -> [String] {
        var loader = MapLoader(file: "", shaders: shaders, options: GeometryOptions())
        loader.entities = [GeometryEntity()]
        loader.loadBrush(source, entity: 0, sourceIndex: 0)
        let shown = BrushShape(brush, dialect: dialect)
        guard let compiled = loader.entities[0].brushes.first else {
            return shown.problem == nil ? ["only the editor shows it"] : []
        }
        if let problem = shown.problem { return ["only the compiler keeps it, \(problem)"] }
        var differences: [String] = []
        var matched = 0
        for side in compiled.sides where !side.isBevel {
            guard let winding = side.winding else { continue }
            let plane = loader.planes[side.plane]
            let face = shown.faces.first { face in
                let difference = face.plane.normal - SIMD3<Double>(plane.normal)
                return (difference * difference).sum() < 1e-8
                    && abs(face.plane.distance - Double(plane.distance)) < 0.05
            }
            guard let face else {
                // Rounding decides whether a face that only just touches the brush leaves a sliver.
                if width(of: winding) > tolerance {
                    differences.append("no face for plane \(plane), width \(width(of: winding))")
                }
                continue
            }
            matched += 1
            let allowsSlide = overhang.map { overhang in
                Self.overhang(of: shown, over: compiled, planes: loader.planes) <= overhang
            }
            differences += Self.differences(
                face, winding, side.textureVectors, comparesCorners: !(allowsSlide ?? false))
        }
        if matched < shown.faces.count { differences.append("\(shown.faces.count) faces, \(matched) compiled") }
        return differences
    }

    /// Compares a face's corners, and the texture's place at each.
    ///
    /// - Parameters:
    ///   - face: The editor's face.
    ///   - winding: The compiler's.
    ///   - vectors: The compiler's texture.
    ///   - comparesCorners: `false` to compare only the texture.
    /// - Returns: What differs.
    private static func differences(
        _ face: BrushShape.Face, _ winding: Winding, _ vectors: (SIMD4<Float>, SIMD4<Float>), comparesCorners: Bool
    ) -> [String] {
        let compiled = winding.points.map { MapPoint($0) }
        let farthest = [(face.corners, compiled), (compiled, face.corners)].flatMap { points, others in
            points.map { distance(from: $0, toEdgesOf: others) }
        }.max()
        var differences: [String] = []
        if comparesCorners, let farthest, farthest > tolerance {
            differences.append("face \(face.index): corners \(farthest) apart")
        }
        for corner in face.corners {
            let shown = face.placement.coordinate(at: corner, pictureSize: .one)
            let place = SIMD4(corner, 1)
            let expected = SIMD2(
                (SIMD4<Double>(vectors.0) * place).sum(), (SIMD4<Double>(vectors.1) * place).sum())
            let slide = max(abs(shown.x - expected.x), abs(shown.y - expected.y))
            if slide > tolerance { differences.append("face \(face.index): texture \(slide) apart") }
        }
        return differences
    }

    /// Returns how far the editor's solid and the compiler's stick out of each other.
    ///
    /// - Parameters:
    ///   - shown: The editor's.
    ///   - compiled: The compiler's.
    ///   - planes: The compiler's planes.
    /// - Returns: The largest distance of a corner of one from a wall of the other that it is in front of.
    private static func overhang(of shown: BrushShape, over compiled: Brush, planes: PlaneSet) -> Double {
        let sides = compiled.sides.filter { !$0.isBevel && $0.winding != nil }
        let outside = shown.faces.flatMap(\.corners).flatMap { corner in
            sides.map { side in
                let plane = planes[side.plane]
                return (corner * SIMD3<Double>(plane.normal)).sum() - Double(plane.distance)
            }
        }
        let inside = sides.flatMap { $0.winding?.points ?? [] }.flatMap { point in
            shown.faces.map { $0.plane.height(of: MapPoint(point)) }
        }
        return (outside + inside).max() ?? 0
    }

    /// Returns how wide a long, thin polygon is.
    ///
    /// - Parameter winding: The polygon.
    /// - Returns: Its area divided by half the way around it.
    private static func width(of winding: Winding) -> Double {
        let around = zip(winding.points, winding.points.dropFirst() + winding.points.prefix(1))
            .reduce(0) { $0 + Double(GeometryMath.length($1.1 - $1.0)) }
        return Double(winding.area) / (around / 2)
    }

    /// Returns how far a point is from a polygon's edges.
    ///
    /// Where two edges are almost one line, rounding moves their corner along it without changing the polygon, so
    /// corners aren't compared with corners.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - corners: The polygon.
    /// - Returns: The distance to the nearest edge.
    private static func distance(from point: MapPoint, toEdgesOf corners: [MapPoint]) -> Double {
        let next = corners.dropFirst() + corners.prefix(1)
        return zip(corners, next).map { start, end in
            let line = end - start
            let length = (line * line).sum()
            let part = length > 0 ? min(1, max(0, ((point - start) * line).sum() / length)) : 0
            let offset = start + line * part - point
            return (offset * offset).sum().squareRoot()
        }.min() ?? .infinity
    }

    /// Returns `true` if the compiler's grid has a point of the editor's surface; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - mesh: The compiler's grid.
    ///   - vertex: The editor's point.
    /// - Returns: `true` if a point lies there and looks to the same side. The compiler gives some no direction.
    private static func isIn(_ mesh: Mesh, _ vertex: PatchShape.Vertex) -> Bool {
        mesh.verts.contains { other in
            let offset = vertex.position - MapPoint(other.xyz)
            let turn = (vertex.normal * SIMD3<Double>(other.normal)).sum()
            return (offset * offset).sum() < tolerance * tolerance && turn >= 0
        }
    }

    /// Makes the compiler's grid of a patch.
    ///
    /// - Parameter patch: The patch.
    /// - Returns: The grid.
    private static func mesh(_ patch: MapPatch) -> Mesh {
        var vertices: [DrawVertex] = []
        for row in 0..<patch.height {
            for column in 0..<patch.width {
                guard let vertex = patch.vertex(row: row, column: column) else { continue }
                var drawn = DrawVertex()
                drawn.xyz = Vec3(vertex.position)
                vertices.append(drawn)
            }
        }
        return Mesh(width: patch.width, height: patch.height, verts: vertices)
    }
}
