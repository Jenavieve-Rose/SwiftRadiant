// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

/// A round trip through a map, for measuring how smoothly it is drawn.
///
/// It passes by the map's entities, which stand where players go, so it stays in the rooms for the most part. The same
/// map always gives the same flight.
struct Flight {
    /// The largest number of places to pass by.
    private static let stopLimit = 40

    /// The places, in order.
    ///
    /// The last leads back to the first.
    private let stops: [MapPoint]

    /// How long the flight takes, in seconds.
    let duration: Double

    /// Plans a flight.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - duration: How long it takes, in seconds.
    init?(through document: MapDocument, duration: Double) {
        var places = document.entities.compactMap(\.origin)
        guard places.count > 3 else { return nil }
        if places.count > Self.stopLimit {
            let step = Double(places.count) / Double(Self.stopLimit)
            places = (0..<Self.stopLimit).map { places[Int(Double($0) * step)] }
        }
        var stops = [places.removeFirst()]
        // Always on to the nearest place that hasn't been passed.
        while let last = stops.last,
            let next = places.indices.min(by: {
                simd_distance_squared(places[$0], last) < simd_distance_squared(places[$1], last)
            })
        {
            stops.append(places.remove(at: next))
        }
        self.stops = stops
        self.duration = duration
    }

    /// Returns the viewer at a time.
    ///
    /// - Parameter time: The time since the start, in seconds.
    /// - Returns: The viewer, who looks where the flight goes.
    func camera(at time: Double) -> PerspectiveCamera {
        let (position, ahead) = (place(at: time), place(at: time + 0.4))
        let way = ahead - position
        let flat = max(1e-6, simd_length(SIMD2(way.x, way.y)))
        return PerspectiveCamera(
            position: position, yaw: atan2(way.y, way.x) * 180 / .pi,
            pitch: atan2(way.z, flat) * 180 / .pi * 0.5)
    }

    /// Returns the place at a time, on a smooth curve through the stops.
    ///
    /// - Parameter time: The time in seconds.
    /// - Returns: The place.
    private func place(at time: Double) -> MapPoint {
        let way = time / duration * Double(stops.count)
        let index = Int(way.rounded(.down))
        let part = way - Double(index)
        let points = (-1...2).map { stops[((index + $0) % stops.count + stops.count) % stops.count] }
        // A Catmull-Rom spline.
        let linear = points[2] - points[0]
        let square = points[0] * 2 - points[1] * 5 + points[2] * 4 - points[3]
        let cube = points[1] * 3 - points[0] - points[2] * 3 + points[3]
        return points[1] + (linear + (square + cube * part) * part) * (part * 0.5)
    }
}
