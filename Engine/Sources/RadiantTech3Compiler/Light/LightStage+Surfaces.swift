// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: VertexLighting, ColorToBytes and TraceLtm, id's q3map/light.c
import RadiantBSP
import RadiantFoundation

/// The light computed for one surface: its vertex colours and its block of lightmap texels.
struct LightSurfaceResult: Sendable {
    /// The new colours of the surface's vertices, or `nil` to keep the old ones.
    var vertexColors: [SIMD4<UInt8>]?

    /// The lightmap block, `lightmapWidth` × `lightmapHeight` RGB texels row by row, or `nil` for none.
    var texels: [UInt8]?

    /// Whether a patch's sample mesh didn't match its lightmap's size, so its lightmap was left dark.
    var meshMismatch = false
}

extension LightStage {
    /// The positions, in sixteenths of a texel, tried in turn for a sample that lies in solid (`nudge`).
    private static let nudges: [(Float, Float)] = [
        (0, 0), (-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1),
    ]

    /// Lights one surface: its vertices and its lightmap block (`TraceLtm`).
    ///
    /// - Parameters:
    ///   - index: The surface's index.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The surface's light.
    func lightSurface(_ index: Int, scratch: inout LightTraceScratch) -> LightSurfaceResult {
        let surface = input.surfaces[index]
        if surface.kind == .triangleSoup {
            return LightSurfaceResult(vertexColors: vertexLighting(index, testOcclusion: true, scratch: &scratch))
        }
        if surface.lightmap == -1 { return LightSurfaceResult() }
        var result = LightSurfaceResult()
        result.vertexColors = vertexLighting(index, testOcclusion: false, scratch: &scratch)
        if surface.lightmap < 0 { return result }
        guard let samples = samplePoints(index) else {
            result.meshMismatch = true
            return result
        }
        result.texels = Self.texelBytes(lightmapColors(surface, samples, scratch: &scratch), of: surface)
        return result
    }

    /// Returns a surface's lightmap sample size in world units: its light definition's, else the default.
    ///
    /// - Parameter index: The surface's index.
    /// - Returns: The size.
    func sampleSize(_ index: Int) -> Int {
        let resolution = index < input.lightDefs.count ? input.lightDefs[index].lightmapResolution : 0
        return resolution > 0 ? resolution : options.sampleSize
    }

    /// Lights a surface's vertices without shadows unless asked (`VertexLighting`).
    ///
    /// Id's code lights a brush model's vertices where they are stored, around the model's origin; Ritual's
    /// lights them where the entity puts them (homes2evil's `script_object` models, lit 160–255 in retail,
    /// get only the ambient light at their stored positions), so the origin is added.
    ///
    /// - Parameters:
    ///   - index: The surface's index.
    ///   - testOcclusion: Whether to trace shadows.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The colours; alpha is kept.
    func vertexLighting(_ index: Int, testOcclusion: Bool, scratch: inout LightTraceScratch) -> [SIMD4<UInt8>] {
        let surface = input.surfaces[index]
        let origin = surfaceOrigins[index]
        return (surface.firstVertex..<(surface.firstVertex + surface.vertexCount)).map { vertexIndex in
            let vertex = input.drawVerts[vertexIndex]
            let normal =
                surface.patchWidth != 0 || surface.kind == .triangleSoup ? vertex.normal : surface.lightmapNormal
            let sample = world.lighting(
                at: vertex.position + origin, normal: normal, testOcclusion: testOcclusion, forceSunLight: false,
                scratch: &scratch)
            let bytes = Self.colorBytes(sample)
            return SIMD4(bytes.x, bytes.y, bytes.z, vertex.color.w)
        }
    }

    /// Clamps a colour to bytes, scaling it down to keep its hue when a channel passes 255 (`ColorToBytes`).
    ///
    /// The original tool narrows each scaled channel to `float` before truncating it, but in the lightmaps and the
    /// grid it truncates the red channel's product unnarrowed. For a saturated red that decides between 254 and
    /// 255. Vertex colours narrow all three.
    ///
    /// - Parameters:
    ///   - color: The colour, in lightmap units.
    ///   - wideRed: Whether the red channel is truncated without narrowing it first.
    /// - Returns: The bytes, each truncated.
    static func colorBytes(_ color: Vector3, wideRed: Bool = false) -> SIMD3<UInt8> {
        let largest = Double(max(color.x, max(color.y, color.z)))
        let scale = largest > 255 ? 255 / largest : 1
        func byte(_ channel: Float, wide: Bool = false) -> UInt8 {
            let product = scale * Double(channel)
            let value = wide ? product : Double(Float(product))
            return value >= 255 ? 255 : (value > 0 ? UInt8(value) : 0)
        }
        return SIMD3(byte(color.x, wide: wideRed), byte(color.y), byte(color.z))
    }

    /// A lightmap sample position: the point on the surface, and the unit normal and texel axes there.
    struct SamplePoint: Sendable {
        /// The point, a unit off the surface.
        var base: Vector3

        /// The surface's normal.
        var normal: Vector3

        /// The world step of one texel along the lightmap's width.
        var sAxis: Vector3

        /// The world step of one texel along the lightmap's height.
        var tAxis: Vector3
    }

    /// Returns the sample positions of a surface's lightmap, column by column.
    ///
    /// With extra sampling there are two samples a texel each way, a quarter texel either side of its
    /// centre (`-extra`).
    ///
    /// - Parameter index: The surface's index.
    /// - Returns: `lightmapWidth` × `lightmapHeight` samples (twice each with extra sampling), index
    ///   `i * height + j`; `nil` when a patch's mesh doesn't fit its lightmap.
    func samplePoints(_ index: Int) -> [SamplePoint]? {
        let surface = input.surfaces[index]
        return surface.kind == .patch ? patchSamplePoints(index) : faceSamplePoints(surface, surfaceOrigins[index])
    }

    /// Returns the sample positions of a patch's lightmap, from its sample mesh.
    ///
    /// - Parameter index: The surface's index.
    /// - Returns: The samples, column by column; `nil` when the mesh doesn't fit the lightmap.
    private func patchSamplePoints(_ index: Int) -> [SamplePoint]? {
        let surface = input.surfaces[index]
        let width = surface.lightmapWidth
        let height = surface.lightmapHeight
        let origin = surfaceOrigins[index]
        var mesh = LightSurfaceTest.patchMesh(surface, input)
            .subdividedQuads(minimumLength: Float(sampleSize(index)), maximumSize: 128)
        guard mesh.width == width && mesh.height == height else { return nil }
        if options.extraSampling { mesh = mesh.doubledLinearly().transposed.doubledLinearly().transposed }
        var samples: [SamplePoint] = []
        samples.reserveCapacity(width * height)
        for i in 0..<mesh.width {
            for j in 0..<mesh.height {
                let point = mesh[i, j]
                let axes = LightMath.normalVectors(point.normal)
                samples.append(
                    SamplePoint(
                        base: point.position + point.normal * 1 + origin, normal: point.normal, sAxis: axes.right,
                        tAxis: axes.up))
            }
        }
        return samples
    }

    /// Returns the sample positions of a face's lightmap, from its lightmap vectors.
    ///
    /// - Parameters:
    ///   - surface: The face.
    ///   - origin: Where its entity puts it.
    /// - Returns: The samples, column by column.
    private func faceSamplePoints(_ surface: BSPSurface, _ origin: Vector3) -> [SamplePoint] {
        let width = surface.lightmapWidth
        let height = surface.lightmapHeight
        var samples: [SamplePoint] = []
        samples.reserveCapacity(width * height)
        let normal = surface.lightmapNormal
        var start = surface.lightmapOrigin
        var s = surface.lightmapSVector
        var t = surface.lightmapTVector
        let scale = options.extraSampling ? 2 : 1
        if options.extraSampling {
            s = s * 0.5
            t = t * 0.5
            start = start + s * -0.5
            start = start + t * -0.5
        }
        for i in 0..<(width * scale) {
            for j in 0..<(height * scale) {
                let (x, y) = (Double(i), Double(j))
                var base = Vector3.zero
                for k in 0..<3 {
                    base[k] = Float(Double(start[k]) + Double(normal[k]) + x * Double(s[k]) + y * Double(t[k]))
                }
                samples.append(SamplePoint(base: base + origin, normal: normal, sAxis: s, tAxis: t))
            }
        }
        return samples
    }

    /// Lights a surface's lightmap samples, filling occluded samples from their neighbours (`TraceLtm`).
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - samples: Its sample positions.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The texels' colours, column by column (index `i * lightmapHeight + j`).
    func lightmapColors(
        _ surface: BSPSurface, _ samples: [SamplePoint], scratch: inout LightTraceScratch
    ) -> [Vector3] {
        let scale = options.extraSampling ? 2 : 1
        let width = surface.lightmapWidth * scale
        let height = surface.lightmapHeight * scale
        var colors = [Vector3](repeating: .zero, count: samples.count)
        var occluded = [Bool](repeating: false, count: samples.count)
        for (index, sample) in samples.enumerated() {
            // Nobody reads the light of a stopped compile, so its colours need not be right.
            if index.isMultiple(of: 64), scratch.monitor.isStopped { break }
            guard let origin = unoccludedPosition(sample) else {
                occluded[index] = true
                continue
            }
            colors[index] = world.lighting(
                at: origin, normal: sample.normal, testOcclusion: true, forceSunLight: false, scratch: &scratch)
        }
        Self.fillOccluded(&colors, occluded, width: width, height: height)
        return options.extraSampling ? Self.averagedExtraSamples(colors, width: width, height: height) : colors
    }

    /// Turns a surface's texel colours into its lightmap block (the end of `TraceLtm`).
    ///
    /// - Parameters:
    ///   - colors: The colours, column by column.
    ///   - surface: The surface.
    /// - Returns: The block's bytes, row by row.
    private static func texelBytes(_ colors: [Vector3], of surface: BSPSurface) -> [UInt8] {
        var texels = [UInt8](repeating: 0, count: colors.count * 3)
        for i in 0..<surface.lightmapWidth {
            for j in 0..<surface.lightmapHeight {
                let bytes = colorBytes(colors[i * surface.lightmapHeight + j], wideRed: true)
                let offset = (j * surface.lightmapWidth + i) * 3
                texels[offset] = bytes.x
                texels[offset + 1] = bytes.y
                texels[offset + 2] = bytes.z
            }
        }
        return texels
    }

    /// Returns the first of a sample's nudged positions that isn't in solid, or `nil` when all are.
    ///
    /// - Parameter sample: The sample.
    /// - Returns: The position.
    private func unoccludedPosition(_ sample: SamplePoint) -> Vector3? {
        for (ds, dt) in Self.nudges {
            let (a, b) = (Double(ds / 16), Double(dt / 16))
            var origin = Vector3.zero
            for k in 0..<3 {
                origin[k] = Float(
                    Double(sample.base[k]) + a * Double(sample.sAxis[k]) + b * Double(sample.tAxis[k]))
            }
            if options.noTrace || !world.tracer.tree.isSolid(origin) { return origin }
        }
        return nil
    }

    /// Sets each occluded sample to the average of its unoccluded neighbours, where it has any.
    ///
    /// - Parameters:
    ///   - colors: The samples, index `i * height + j`; changed.
    ///   - occluded: Which samples are occluded.
    ///   - width: The block's width.
    ///   - height: The block's height.
    private static func fillOccluded(_ colors: inout [Vector3], _ occluded: [Bool], width: Int, height: Int) {
        for i in 0..<width {
            for j in 0..<height where occluded[i * height + j] {
                var count = 0
                var sum = SIMD3<Double>.zero
                for column in max(i - 1, 0)...min(i + 1, width - 1) {
                    for row in max(j - 1, 0)...min(j + 1, height - 1) where !occluded[column * height + row] {
                        count += 1
                        sum += SIMD3<Double>(colors[column * height + row])
                    }
                }
                if count > 0 { colors[i * height + j] = Vector3(sum * (1.0 / Double(count))) }
            }
        }
    }
}
