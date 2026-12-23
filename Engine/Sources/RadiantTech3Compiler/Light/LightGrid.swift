// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SetupGrid, LightContributionToPoint and TraceGrid, id's q3map/light.c
import Foundation
import RadiantBSP
import RadiantFoundation

/// Where the light grid's points lie: a box of points spaced evenly over the world model.
struct LightGridLayout: Equatable, Sendable {
    /// The spacing (`gridSize`).
    var size: Vector3

    /// The first point (`gridMins`).
    var mins: Vector3

    /// The number of points along each axis (`gridBounds`).
    var counts: SIMD3<Int>

    /// The number of points.
    var pointCount: Int { counts.x * counts.y * counts.z }

    /// Lays out the grid over the world model's bounds (`SetupGrid`).
    ///
    /// - Parameters:
    ///   - world: The world model, or `nil` for an empty grid.
    ///   - size: The spacing.
    init(world: BSPModel?, size: Vector3) {
        self.size = size
        guard let world, size.x > 0, size.y > 0, size.z > 0 else {
            mins = .zero
            counts = .zero
            return
        }
        var mins = Vector3.zero
        var counts = SIMD3<Int>.zero
        for axis in 0..<3 {
            mins[axis] = Float(Double(size[axis]) * ceil(Double(world.mins[axis] / size[axis])))
            let maxs = Float(Double(size[axis]) * floor(Double(world.maxs[axis] / size[axis])))
            counts[axis] = max(Int((maxs - mins[axis]) / size[axis]) + 1, 0)
        }
        self.mins = mins
        self.counts = counts
    }

    /// Returns a point's position from its index, x fastest.
    ///
    /// - Parameter index: The index.
    /// - Returns: The position.
    func position(_ index: Int) -> Vector3 {
        let z = index / (counts.x * counts.y)
        let rest = index - z * counts.x * counts.y
        let y = rest / counts.x
        let x = rest - y * counts.x
        return Vector3(mins.x + Float(x) * size.x, mins.y + Float(y) * size.y, mins.z + Float(z) * size.z)
    }
}

extension LightStage {
    /// The most lights a grid point keeps (`MAX_CONTRIBUTIONS`).
    static let maximumContributions = 1024

    /// Lights one grid point: ambient colour, directed colour and the main light direction (`TraceGrid`).
    ///
    /// - Parameters:
    ///   - index: The point's index.
    ///   - scratch: The worker's scratch space.
    /// - Returns: Eight bytes: ambient RGB, directed RGB, longitude and latitude.
    func lightGridPoint(_ index: Int, scratch: inout LightTraceScratch) -> [UInt8] {
        guard let origin = gridSamplePosition(grid.position(index)) else { return [UInt8](repeating: 0, count: 8) }
        return gridLight(at: origin, scratch: &scratch)
    }

    /// Lights a grid point at a place in open space (the rest of `TraceGrid`).
    ///
    /// - Parameters:
    ///   - origin: The place.
    ///   - scratch: The worker's scratch space.
    /// - Returns: Eight bytes: ambient RGB, directed RGB, longitude and latitude.
    func gridLight(at origin: Vector3, scratch: inout LightTraceScratch) -> [UInt8] {
        var contributions: [(direction: Vector3, color: Vector3)] = []
        var summedDirection = Vector3.zero
        for light in world.lights {
            guard let add = contribution(of: light, at: origin, scratch: &scratch) else { continue }
            let direction = LightMath.normalized(light.origin - origin)
            contributions.append((direction, add))
            summedDirection = GeometryMath.multiplyAdd(summedDirection, LightMath.wideLength(add), direction)
            if contributions.count == Self.maximumContributions - 1 { break }
        }
        let sunColor = world.sun.light(at: origin, tracer: world.tracer, scratch: &scratch)
        let sunSize = LightMath.wideLength(sunColor)
        if sunSize > 0 {
            contributions.append((world.sun.direction, sunColor))
            summedDirection = GeometryMath.multiplyAdd(summedDirection, sunSize, world.sun.direction)
        }
        LightMath.normalize(&summedDirection)
        var color = world.ambient
        var directed = Vector3.zero
        for contribution in contributions {
            let d = max(Float(GeometryMath.wideDot(contribution.direction, summedDirection)), 0)
            directed = GeometryMath.multiplyAdd(directed, Double(d), contribution.color)
            color = GeometryMath.multiplyAdd(color, 0.25 * (1.0 - Double(d)), contribution.color)
        }
        color = GeometryMath.multiplyAdd(color, 0.25, directed)
        LightMath.normalize(&summedDirection)
        let ambientBytes = Self.colorBytes(color, wideRed: true)
        let directedBytes = Self.colorBytes(directed, wideRed: true)
        let (longitude, latitude) = LightMath.latLong(summedDirection)
        return [
            ambientBytes.x, ambientBytes.y, ambientBytes.z, directedBytes.x, directedBytes.y, directedBytes.z,
            longitude, latitude,
        ]
    }

    /// Returns where a grid point is lit: the centre of the cell above it, or the first open point found
    /// toward the cell's corners (Ritual's change to the start of `TraceGrid`).
    ///
    /// Id's code lights the point itself and nudges it 9 and 18 units toward the 8 corners. Ritual's grids are
    /// lit at the cell's centre, and the search steps out from there in ninths of the cell's size, so its last
    /// step is an eighteenth of the cell short of the corners. Retail's grids agree at every point.
    ///
    /// - Parameter base: The grid point.
    /// - Returns: The position, or `nil` when the cell is solid.
    private func gridSamplePosition(_ base: Vector3) -> Vector3? {
        let centre = base + grid.size * 0.5
        if !world.tracer.tree.isSolid(centre) { return centre }
        for step in 1...Self.gridSearchSteps {
            let fraction = Double(step) * Double(Self.gridSearchStep)
            for i in 0..<8 {
                var origin = centre
                for k in 0..<3 {
                    let toward = i & (1 << k) != 0 ? fraction : -fraction
                    origin[k] = Float(Double(centre[k]) + toward * Double(grid.size[k]))
                }
                if !world.tracer.tree.isSolid(origin) { return origin }
            }
        }
        return nil
    }

    /// The length of one step of the search for open space, as a part of the cell's size.
    static let gridSearchStep: Float = 1.0 / 9

    /// The number of steps from a cell's centre to its corners in the search for open space.
    static let gridSearchSteps = 4

    /// Returns the light one light adds at a grid point, or `nil` when it adds none
    /// (`LightContributionToPoint`).
    ///
    /// - Parameters:
    ///   - light: The light.
    ///   - origin: The point.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The light added.
    private func contribution(of light: LightSource, at origin: Vector3, scratch: inout LightTraceScratch) -> Vector3? {
        if light.kind == .area {
            if !light.twoSided && GeometryMath.wideDot(origin, light.normal) - Double(light.distance) < 1 { return nil }
            if world.tracer.trace(origin, light.origin, testAll: false, scratch: &scratch).passSolid { return nil }
            var normal = light.origin - origin
            if LightMath.normalize(&normal) == 0 { return nil }
            var factor = LightWorld.formFactor(
                origin, normal, light.winding, exactPi: world.exactFormFactorPi)
            if factor <= 0 {
                if !light.twoSided { return nil }
                factor = -factor
            }
            return GeometryMath.multiplyAdd(.zero, Double(factor), light.emitColor)
        }
        let distance = max(LightMath.wideLength(light.origin - origin), 16)
        let add: Double
        if light.linear {
            add = max(Double(Float(light.photons * Double(LightScale.linear) - distance)), 0)
        } else {
            add = Double(Float(light.photons / (distance * distance)))
        }
        if add <= 1 { return nil }
        if world.tracer.trace(origin, light.origin, testAll: false, scratch: &scratch).passSolid { return nil }
        return GeometryMath.multiplyAdd(.zero, add, light.color)
    }
}
