// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: QuakeTextureVecs, id's q3map/map.c, and PutMeshOnCurve, id's q3map/mesh.c, with the rounding of
// Ritual's build

import RadiantFoundation
import Testing

@testable import RadiantTech3Compiler

@Suite("Where Ritual's compiler rounds")
struct RoundingTests {
    @Test("A texture rotation's sine and cosine are Ritual's to the bit")
    func rotation() {
        let turned = MapLoader.sineAndCosine(degrees: -315)
        #expect(turned.0 == 0.7071067095)
        #expect(turned.1 == 0.7071070075)
        let half = MapLoader.sineAndCosine(degrees: -180)
        #expect(abs(half.0 - 7.60717e-8) < 1e-13)
        #expect(half.1 == -1)
        #expect(MapLoader.sineAndCosine(degrees: 180) == (0, -1))
    }

    @Test("A patch point is put on the curve with one rounding, not three")
    func curve() {
        // Near 4096 a float steps by 1/4096 and above it by 1/2048, so a rounded sum loses the last bit.
        let step: Float = 1.0 / 4096
        let xs = [4000 + step, 4000 + 2 * step, 4000 + 5 * step]
        var mesh = Mesh(width: 3, height: 1, verts: xs.map { DrawVertex(xyz: Vec3($0, 0, 0)) })
        mesh.putOnCurve()
        let exact = (2 * Double(xs[1]) + Double(xs[0]) + Double(xs[2])) / 4
        #expect(mesh[1, 0].xyz.x == Float(exact))
    }
}
