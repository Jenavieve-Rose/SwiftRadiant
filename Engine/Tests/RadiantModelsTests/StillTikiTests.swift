// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// A loaded TIKI model gives a still shape in its idle animation's first frame.
@Suite("Still TIKI models")
struct StillTikiTests {
    /// The `.tik` file: the surface lines decide the skins and which surfaces are drawn.
    private static let script = """
        TIKI
        setup
        {
            scale 2
            origin 0 0 1
            path models/x
            surface all shader everything
            surface body shader late.tga
            surface hidden flags nodraw
        }
        animations
        {
            attack attack.tan
            idle idle.tan
        }
        """

    /// A `.tan` with surfaces `body` and `hidden`, whose corners are the sample's lifted by `height`.
    private static func tan(height: UInt16) -> [UInt8] {
        var file = ByteBuilder()
        file.append(UInt32(0x204E_4154))
        file.append(Int32(2))
        file.append(text: "x", paddedTo: 64)
        for number: Int32 in [1, 0, 2] { file.append(number) }
        for value: Float in [0.1, 0, 0, 0] { file.append(value) }
        for number: Int32 in [176, 244] { file.append(number) }
        for _ in 0..<16 { file.append(Int32(0)) }
        file.append(Int32(244 + 2 * surfaceSize))
        for value: Float in [0, 0, 0, 4, 4, 4, 1, 1, 1, 0, 0, 0, 0, 0, 0, 4, 0.1] { file.append(value) }
        for name in ["body", "hidden"] { appendSurface(named: name, height: height, to: &file) }
        return [UInt8](file.data)
    }

    /// The size of each sample surface.
    private static let surfaceSize: Int32 = 104 + 12 + 12 + 24 + 24

    /// Appends one triangle.
    private static func appendSurface(named name: String, height: UInt16, to file: inout ByteBuilder) {
        file.append(UInt32(0))
        file.append(text: name, paddedTo: 64)
        for number: Int32 in [1, 3, 0, 1, 104, 116, 128, 152, surfaceSize] { file.append(number) }
        for index: Int32 in [0, 1, 2, 0, 1, 2] { file.append(index) }
        for value: Float in [0, 0, 1, 0, 0, 1] { file.append(value) }
        for corner in StillSampleFiles.corners {
            for value in [UInt16(corner.x), UInt16(corner.y), height, 0] { file.append(value) }
        }
    }

    /// Loads the sample model.
    private static func model(_ script: String) throws -> TikiModel {
        let files = [
            "models/x.tik": [UInt8](script.utf8), "models/x/idle.tan": tan(height: 3),
            "models/x/attack.tan": tan(height: 9),
        ]
        return try #require(TikiModel(named: "models/x.tik", reader: { files[$0] }))
    }

    @Test("The idle frame, scaled and moved, with the last shaders and without the surfaces not drawn")
    func idle() throws {
        let still = try StillModel(tiki: try Self.model(Self.script))
        let surface = try #require(still.surfaces.first)
        #expect(still.surfaces.map(\.name) == ["body"])
        // Two lines name the surface: a map compile takes the first, the game the last.
        #expect(surface.skin == .file("models/x/late.tga"))
        #expect(surface.indices.count == 3)
        #expect(still.bounds == Bounds(minimum: Vector3(0, 0, 8), maximum: Vector3(8, 8, 8)))
        let points = surface.indices.map { surface.vertices[Int($0)].position }
        let (a, b) = (points[1] - points[0], points[2] - points[0])
        #expect(a.x * b.y - a.y * b.x > 0)
        #expect(surface.vertices.allSatisfy { abs(($0.normal * $0.normal).sum() - 1) < 0.001 })
    }

    @Test("Without an idle animation, the first one; without a surface line, no skin")
    func firstAnimation() throws {
        let script = Self.script.replacingOccurrences(of: "idle idle.tan", with: "walk idle.tan")
            .replacingOccurrences(of: "surface all shader everything", with: "")
            .replacingOccurrences(of: "surface body shader late.tga", with: "")
        let still = try StillModel(tiki: try Self.model(script))
        #expect(still.surfaces.map(\.skin) == [.none])
        #expect(still.bounds.minimum.z == 20)
    }

    @Test("A skeletal mesh faces where its triangles do, whatever normals the file has")
    func skeletalNormal() throws {
        let script = "TIKI\nsetup\n{\n skelmodel x.skb\n}\nanimations\n{\n idle x.ska\n}\n"
        let files = [
            "models/x.tik": [UInt8](script.utf8), "x.skb": ModelSampleFiles.skeletalModel(),
            "x.ska": ModelSampleFiles.skeletalAnimation(),
        ]
        var tiki = try #require(TikiModel(named: "models/x.tik", reader: { files[$0] }))
        // The second frame turns the root a quarter turn; give every normal a part across the axis of the turn.
        guard case .skeletal(var animation) = tiki.animations.first?.frames else {
            Issue.record("no skeletal animation")
            return
        }
        animation.frames.removeFirst()
        tiki.animations[0].frames = .skeletal(animation)
        var skeleton = try #require(tiki.skeleton)
        // The sample's corners lie in one place.
        let places = [Vector3(0, 0, 0), Vector3(0, 8, 0), Vector3(0, 0, 8)]
        for index in skeleton.surfaces[0].vertices.indices {
            skeleton.surfaces[0].vertices[index].normal = Vector3(1, 0, 0)
            skeleton.surfaces[0].vertices[index].weights[0].offset = places[index]
        }
        tiki.skeleton = skeleton
        let still = try StillModel(tiki: tiki)
        let surface = try #require(still.surfaces.first)
        let corners = surface.indices.prefix(3).map { surface.vertices[Int($0)] }
        let (a, b) = (corners[1].position - corners[0].position, corners[2].position - corners[0].position)
        let cross = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        let length = (cross * cross).sum().squareRoot()
        #expect(length > 0)
        for corner in corners { #expect(abs((corner.normal * cross).sum() - length) < 0.001 * length) }
    }
}
