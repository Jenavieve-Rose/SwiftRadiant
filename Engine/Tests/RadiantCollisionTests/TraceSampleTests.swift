// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantCollision

/// Checks the traces by hand on the small sample map: a solid cube over x 8…24, a solid flat curve over
/// x and y 0…16 at z 0, and a water cube as submodel 1 over x −24…−8.
@Suite("Traces on the sample map")
struct TraceSampleTests {
    /// The sample's clip map.
    let clip: ClipMap

    /// Loads the sample.
    init() throws { clip = try ClipSampleMap().clipMap() }

    @Test("A point falling on the cube stops a clip epsilon above it")
    func pointStopsOnCube() throws {
        var context = TraceContext(map: clip)
        let trace = try clip.trace(from: Vector3(16, 0, 30), to: Vector3(16, 0, -30), mask: .solid, context: &context)
        #expect(trace.endPosition.z == 8.125)
        #expect(trace.plane.normal == Vector3(0, 0, 1))
        #expect(trace.contents == .solid)
        #expect(!trace.startSolid && !trace.allSolid)
    }

    @Test("A box sweeps into the cube's side and stops with its face a clip epsilon away")
    func boxStopsAtSide() throws {
        var context = TraceContext(map: clip)
        let trace = try clip.trace(
            from: Vector3(-4, 0, 4), to: Vector3(30, 0, 4), mins: Vector3(-2, -2, -2), maxs: Vector3(2, 2, 2),
            mask: .solid, context: &context)
        #expect(abs(trace.endPosition.x - 5.875) < 1e-5)
        #expect(trace.plane.normal == Vector3(-1, 0, 0))
    }

    @Test("A box inside the cube starts and stays in solid")
    func positionTestInCube() throws {
        var context = TraceContext(map: clip)
        let point = Vector3(16, 0, 0)
        let inside = try clip.trace(
            from: point, to: point, mins: Vector3(-1, -1, -1), maxs: Vector3(1, 1, 1), mask: .solid, context: &context)
        #expect(inside.startSolid && inside.allSolid && inside.fraction == 0)
        let outside = try clip.trace(from: Vector3(-16, 0, 0), to: Vector3(-16, 0, 0), mask: .solid, context: &context)
        #expect(!outside.startSolid && outside.fraction == 1)
        #expect(try clip.sightTrace(from: Vector3(-16, 0, 0), to: Vector3(-16, 0, 0), mask: .solid, context: &context))
    }

    @Test("Curves stop traces unless they are turned off")
    func curvesCanBeTurnedOff() throws {
        var context = TraceContext(map: clip)
        let start = Vector3(4, 4, 20)
        let end = Vector3(4, 4, -20)
        let hit = try clip.trace(
            from: start, to: end, mins: Vector3(-1, -1, -1), maxs: Vector3(1, 1, 1), mask: .solid, context: &context)
        #expect(hit.fraction < 1)
        #expect(hit.contents == .solid)
        context.curves = TraceCurves(collide: false, clipPoints: true)
        let through = try clip.trace(
            from: start, to: end, mins: Vector3(-1, -1, -1), maxs: Vector3(1, 1, 1), mask: .solid, context: &context)
        #expect(through.fraction == 1)
        #expect(through.endPosition == end)
    }

    @Test("A placed model is traced where it is put, and only by the contents asked for")
    func transformedModelTrace() throws {
        var context = TraceContext(map: clip)
        let water = ClipModelHandle(rawValue: 1)
        let moved = try clip.transformedTrace(
            from: Vector3(100, 0, 30), to: Vector3(100, 0, -30), model: water, mask: .water,
            origin: Vector3(116, 0, 0), angles: .zero, context: &context)
        #expect(moved.endPosition.z == 8.125)
        #expect(moved.contents == .water)
        let missed = try clip.transformedTrace(
            from: Vector3(100, 0, 30), to: Vector3(100, 0, -30), model: water, mask: .solid,
            origin: Vector3(116, 0, 0), angles: .zero, context: &context)
        #expect(missed.fraction == 1)
        let turned = try clip.transformedTrace(
            from: Vector3(116, 0, 30), to: Vector3(116, 0, -30), model: water, mask: .water,
            origin: Vector3(116, 0, 0), angles: Vector3(0, 180, 0), context: &context)
        #expect(turned.fraction == 1)
    }

    @Test("The temporary box stops a capsule where it stops the capsule's box, as its sides are all axial")
    func boxModelAndCapsule() throws {
        var context = TraceContext(map: clip)
        let box = ClipBox(mins: Vector3(-8, -8, -8), maxs: Vector3(8, 8, 8), contents: .body)
        let mins = Vector3(-4, -4, -8)
        let maxs = Vector3(4, 4, 8)
        let corner = Vector3(40, 40, 40)
        let boxTrace = try clip.trace(
            from: corner, to: .zero, mins: mins, maxs: maxs, model: .box, mask: .body, box: box, context: &context)
        let capsuleTrace = try clip.trace(
            from: corner, to: .zero, mins: mins, maxs: maxs, model: .box, mask: .body, capsule: true, box: box,
            context: &context)
        #expect(boxTrace.contents == .body && capsuleTrace.contents == .body)
        #expect(boxTrace.fraction < 1 && capsuleTrace.fraction < 1)
        #expect(capsuleTrace.fraction == boxTrace.fraction)
        #expect(capsuleTrace.plane.normal == boxTrace.plane.normal)
    }
}
