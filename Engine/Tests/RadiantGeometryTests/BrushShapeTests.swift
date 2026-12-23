// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// The polygons of brushes (T3.3).
@Suite("Brush shapes")
struct BrushShapeTests {
    @Test("A box has six faces of four corners, each looking outward and counterclockwise from outside")
    func box() throws {
        let shape = BrushShape(ShapeSamples.box([0, 0, 0], [64, 32, 128]), dialect: ShapeSamples.dialect)
        #expect(shape.problem == nil)
        #expect(shape.box == MapBox(minimum: [0, 0, 0], maximum: [64, 32, 128]))
        #expect(shape.unusedFaces.isEmpty)
        #expect(shape.faces.map(\.index) == Array(0..<6))
        for face in shape.faces {
            #expect(face.corners.count == 4)
            let normal = try #require(
                (face.corners[1] - face.corners[0]).cross(face.corners[2] - face.corners[1]).unit)
            #expect((normal - face.plane.normal).length < 1e-9)
            #expect((face.corners[0] - shape.box.center).dot(face.plane.normal) > 0)
        }
    }

    @Test("A slanted cut makes a wedge with its corners in the right places")
    func wedge() throws {
        var faces = ShapeSamples.faces(of: MapBox(minimum: [0, 0, 0], maximum: [64, 64, 64]))
        // The slope runs from the bottom's east edge to the top's west edge, and replaces the top and east faces.
        faces[0] = ShapeSamples.face([0, 64, 64], [64, 64, 0], [64, 0, 0])
        faces.remove(at: 2)
        let shape = ShapeSamples.shape(faces)
        let slope = try #require(shape.faces.first)
        let expected: [MapPoint] = [[0, 0, 64], [0, 64, 64], [64, 64, 0], [64, 0, 0]]
        #expect(slope.corners.count == 4)
        #expect(expected.allSatisfy { corner in slope.corners.contains { ($0 - corner).length < 1e-9 } })
        #expect(shape.faces.map(\.corners.count).sorted() == [3, 3, 4, 4, 4])
    }

    @Test("A repeated face, a face on one line and a face outside the brush are named and change nothing")
    func unusedFaces() {
        var faces = ShapeSamples.faces(of: MapBox(minimum: [0, 0, 0], maximum: [64, 64, 64]))
        let plain = ShapeSamples.shape(faces)
        faces.append(faces[0])
        faces.append(ShapeSamples.face([0, 0, 0], [1, 1, 1], [2, 2, 2]))
        faces.append(ShapeSamples.face([0, 64, 100], [64, 64, 100], [64, 0, 100]))
        let shape = ShapeSamples.shape(faces)
        #expect(shape.unusedFaces == [6, 7, 8])
        #expect(shape.faces == plain.faces)
    }

    @Test("Brushes that enclose nothing say why and have no faces")
    func broken() {
        let box = ShapeSamples.faces(of: MapBox(minimum: [0, 0, 0], maximum: [64, 64, 64]))
        #expect(ShapeSamples.shape(Array(box.dropFirst())).problem == .isOpen)
        #expect(ShapeSamples.shape([]).problem == .hasNoVolume)
        let opposed = box + [ShapeSamples.face([64, 0, 64], [64, 64, 64], [0, 64, 64])]
        #expect(ShapeSamples.shape(opposed).problem == .facesOpposed(0, 6))
        // The top lies below the bottom.
        let insideOut = [ShapeSamples.face([0, 64, -8], [64, 64, -8], [64, 0, -8])] + box.dropFirst()
        #expect(ShapeSamples.shape(insideOut).problem == .hasNoVolume)
        #expect(ShapeSamples.shape(insideOut).faces.isEmpty)
    }

    @Test("Numbers that make no sense give a broken brush, not a crash")
    func senselessNumbers() {
        let box = ShapeSamples.faces(of: MapBox(minimum: [0, 0, 0], maximum: [64, 64, 64]))
        for value in [Double.nan, .infinity, -.infinity, 1e300, 1e-300] {
            for index in box.indices {
                var faces = box
                faces[index].points.first = MapPoint(repeating: value)
                faces[index].points.third.y = value
                let shape = ShapeSamples.shape(faces)
                #expect(shape.box.isEmpty == (shape.problem != nil))
                #expect(shape.faces.allSatisfy { $0.corners.allSatisfy { $0.x.isFinite && $0.y.isFinite } })
            }
        }
    }

    @Test("Planes nearly on an axis or a whole distance are put there, as the compilers do")
    func snapping() throws {
        let plane = try #require(FacePlane(MapPlanePoints([0, 64, 64.004], [64, 64, 64.004], [64, 0, 64.004])))
        #expect(plane == FacePlane(normal: [0, 0, 1], distance: 64))
        let between = try #require(FacePlane(MapPlanePoints([0, 64, 64.5], [64, 64, 64.5], [64, 0, 64.5])))
        #expect(between.distance == 64.5)
    }
}
