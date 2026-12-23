// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantCollision

/// Checks that the trace stage gives the same results in parallel as one after another (T4.3), and that a
/// trace allocates nothing once its context is made (A4.1).
@Suite("Trace stage")
struct TraceStageTests {
    @Test("T4.3: the same trace batch with com_parallel 0 and 1 gives identical results")
    func parallelMatchesSerialOnSample() throws {
        let clip = try ClipSampleMap().clipMap()
        try Self.expectSameResults(
            clip, Self.mixedRequests(clip, mins: Vector3(-32, -32, -32), maxs: Vector3(32, 32, 32)))
    }

    @Test(
        "T4.3: the same trace batch on Ritual's example maps with com_parallel 0 and 1 gives identical results",
        ExampleMaps.enabled)
    func parallelMatchesSerialOnExampleMaps() throws {
        for name in ExampleMaps.names {
            let map = try TraceTests.exampleMap(name)
            let clip = try ClipMap(map: map)
            try Self.expectSameResults(
                clip, Self.mixedRequests(clip, mins: map.models[0].mins, maxs: map.models[0].maxs))
        }
    }

    @Test(
        "A4.1: no trace allocates once its context is made",
        .enabled(
            if: AllocationCounter.isAvailable, "Allocation counting is unavailable when a sanitizer replaces malloc"))
    func tracesDoNotAllocate() throws {
        var maps = [(try ClipSampleMap().clipMap(), Vector3(-32, -32, -32), Vector3(32, 32, 32))]
        // a map with fourteen curves, when Ritual's example maps are here
        if ExampleMaps.names.contains("patrol") {
            let map = try TraceTests.exampleMap("patrol")
            maps.append((try ClipMap(map: map), map.models[0].mins, map.models[0].maxs))
        }
        for (clip, mins, maxs) in maps {
            let requests = Self.mixedRequests(clip, mins: mins, maxs: maxs)
            var context = TraceContext(map: clip)
            var results = [Trace](repeating: Trace(), count: requests.count)
            var sights = [Bool](repeating: false, count: requests.count)
            Self.run(clip, requests, &context, &results, &sights)
            let allocations = AllocationCounter.count { Self.run(clip, requests, &context, &results, &sights) }
            #expect(allocations == 0)
            #expect(results.contains { $0.fraction < 1 })
            #expect(sights.contains(false) && sights.contains(true))
        }
    }

    /// Runs every request as a trace and as a sight trace into storage made beforehand.
    ///
    /// - Parameters:
    ///   - clip: The clip map.
    ///   - requests: The traces.
    ///   - context: The scratch they share.
    ///   - results: One slot for each trace's result.
    ///   - sights: One slot for each sight trace's answer.
    static func run(
        _ clip: ClipMap, _ requests: [TraceRequest], _ context: inout TraceContext, _ results: inout [Trace],
        _ sights: inout [Bool]
    ) {
        // indices rather than enumerated(), whose unspecialised form allocates in a debug build
        for index in requests.indices {
            let request = requests[index]
            results[index] = (try? clip.trace(request, context: &context)) ?? Trace()
            sights[index] =
                (try? clip.sightTrace(
                    from: request.start, to: request.end, mins: request.mins, maxs: request.maxs, model: request.model,
                    mask: request.mask, capsule: request.capsule, box: request.box, context: &context)) ?? false
        }
    }

    /// Expects a batch to give the same results, bit for bit, one after another and in parallel.
    ///
    /// - Parameters:
    ///   - clip: The clip map.
    ///   - requests: The traces.
    /// - Throws: The stage's error.
    static func expectSameResults(_ clip: ClipMap, _ requests: [TraceRequest]) throws {
        let serial = try clip.traces(requests, isParallel: false)
        let parallel = try clip.traces(requests, isParallel: true)
        #expect(serial.count == requests.count)
        #expect(serial.map(bits) == parallel.map(bits))
        #expect(serial.contains { $0.fraction < 1 })
    }

    /// Returns every number of a trace's result as bits, so that -0 and 0 differ.
    ///
    /// - Parameter trace: The result.
    /// - Returns: Its flags, fraction, end, plane and contents.
    static func bits(_ trace: Trace) -> [UInt32] {
        let numbers =
            [trace.fraction, trace.endPosition.x, trace.endPosition.y, trace.endPosition.z]
            + [trace.plane.normal.x, trace.plane.normal.y, trace.plane.normal.z, trace.plane.distance]
        return [trace.allSolid ? 1 : 0, trace.startSolid ? 1 : 0, trace.contents.rawValue, trace.surfaceFlags.rawValue]
            + numbers.map(\.bitPattern)
    }

    /// Returns 2,000 seeded traces of every kind: points, boxes and capsules, still and moving, through the world,
    /// placed and turned models, and the temporary box.
    ///
    /// - Parameters:
    ///   - clip: The clip map.
    ///   - mins: The least corner of the space the traces start and end in.
    ///   - maxs: The greatest corner.
    /// - Returns: The requests.
    static func mixedRequests(_ clip: ClipMap, mins: Vector3, maxs: Vector3) -> [TraceRequest] {
        var random = TraceRandom(seed: 4_031_967)
        return (0..<2000).map { index in
            var start = Vector3.zero
            var end = Vector3.zero
            for axis in 0..<3 {
                start[axis] = random.range(mins[axis], maxs[axis])
                end[axis] = random.range(mins[axis], maxs[axis])
            }
            if index % 11 == 0 { end = start }
            let (low, high) = TraceGolden.boxes[index % 4]
            var request = TraceRequest(
                from: start, to: end, mins: low, maxs: high, mask: [.solid, .playerClip, .water])
            request.capsule = index % 3 == 0
            switch index % 5 {
            case 1 where clip.modelCount > 1:
                request.model = ClipModelHandle(rawValue: 1 + index % (clip.modelCount - 1))
                request.placement = (Vector3(random.range(-64, 64), 0, 0), Vector3(0, random.range(-180, 180), 0))
            case 2:
                request.model = .box
                request.box = ClipBox(mins: start - 40, maxs: start + 40, contents: .solid)
                request.start = start + Vector3(random.range(-200, 200), random.range(-200, 200), 0)
                request.end = start
            default:
                break
            }
            return request
        }
    }
}
