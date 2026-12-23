// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `TanFramePositions`, `TanLerpPositions` and `TanDecodeNormal` in the reference's
// `engine/formats/src/tan.cpp`; `TanTag` in `engine/fakkcompat/fc_tiki.cpp`
import Foundation
import RadiantFoundation

extension TANModel {
    /// Returns the model-space positions of a surface's vertices in a frame (`TanFramePositions`).
    ///
    /// - Parameters:
    ///   - surface: One of the model's surfaces.
    ///   - frame: A frame index, inside ``frames``.
    /// - Returns: One position per vertex.
    public func positions(of surface: TANSurface, frame: Int) -> [Vector3] {
        positions(of: surface, from: frame, to: frame, fraction: 0)
    }

    /// Returns a surface's vertex positions part of the way between two frames (`TanLerpPositions`).
    ///
    /// - Parameters:
    ///   - surface: One of the model's surfaces.
    ///   - first: The frame at fraction 0, inside ``frames``.
    ///   - second: The frame at fraction 1, inside ``frames``.
    ///   - fraction: How far to go, from 0 to 1.
    /// - Returns: One position per vertex.
    public func positions(of surface: TANSurface, from first: Int, to second: Int, fraction: Float) -> [Vector3] {
        let t = fraction
        let count = surface.vertexCount
        let (a, b) = (frames[first], frames[second])
        return (0..<count).map { vertex in
            let pa = decoded(surface.packedPositions, at: (first * count + vertex) * 3, frame: a)
            let pb = decoded(surface.packedPositions, at: (second * count + vertex) * 3, frame: b)
            return Vector3(pa.x + (pb.x - pa.x) * t, pa.y + (pb.y - pa.y) * t, pa.z + (pb.z - pa.z) * t)
        }
    }

    /// Returns a tag's placement in a frame, the frame clamped to the tag's (`TanTag`, `fc_tiki.cpp`).
    ///
    /// The query that scales it for the game is ``TagOrientation/scaled(by:)``.
    ///
    /// - Parameters:
    ///   - index: The tag's index in ``tags``.
    ///   - frame: The frame.
    /// - Returns: The placement, or `nil` when there is no such tag.
    public func tag(_ index: Int, frame: Int) -> TagOrientation? {
        guard tags.indices.contains(index), !tags[index].frames.isEmpty else { return nil }
        let frames = tags[index].frames
        let clamped = frame < 0 ? 0 : (frame >= frames.count ? frames.count - 1 : frame)
        return frames[clamped]
    }

    /// Returns the index of the first tag with a name, ignoring case.
    ///
    /// - Parameter wanted: The tag's name.
    /// - Returns: The index, or `nil` when no tag has the name.
    public func tagIndex(named wanted: String) -> Int? {
        let key = wanted.lowercasedASCII
        return tags.firstIndex { $0.name.lowercasedASCII == key }
    }

    /// Returns the unit normal a packed latitude and longitude encode (`TanDecodeNormal`).
    ///
    /// - Parameter packed: Latitude in the high byte and longitude in the low, each over 255 of a turn.
    /// - Returns: The normal.
    public static func decodedNormal(_ packed: Int16) -> Vector3 {
        let bits = UInt16(bitPattern: packed)
        let step: Float = 6.28318530718 / 255
        let latitude = Float((bits >> 8) & 0xFF) * step
        let longitude = Float(bits & 0xFF) * step
        return Vector3(cos(latitude) * sin(longitude), sin(latitude) * sin(longitude), cos(longitude))
    }

    /// Returns one packed position decoded with a frame's scale and offset.
    ///
    /// - Parameters:
    ///   - packed: The surface's packed positions.
    ///   - index: The index of the position's first value.
    ///   - frame: The frame it belongs to.
    /// - Returns: The position in model units.
    private func decoded(_ packed: [UInt16], at index: Int, frame: TANFrame) -> Vector3 {
        Vector3(
            Float(packed[index]) * frame.scale.x + frame.offset.x,
            Float(packed[index + 1]) * frame.scale.y + frame.offset.y,
            Float(packed[index + 2]) * frame.scale.z + frame.offset.z)
    }
}
