// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFoundation

/// A hole through which an entity sees the space outside the map.
public struct MapLeak: Equatable, Sendable {
    /// The way out, from the entity through the hole to the outside.
    public let trail: [SIMD3<Float>]

    /// The entity, by its place in the map's file, or `nil` when it isn't known.
    public let entity: Int?

    /// Creates a leak.
    ///
    /// - Parameters:
    ///   - trail: The way out, from the entity to the outside.
    ///   - entity: The entity's place in the map's file.
    public init(trail: [SIMD3<Float>], entity: Int?) { (self.trail, self.entity) = (trail, entity) }
}

/// Why a compile made no map.
public enum MapCompileError: Error, Equatable, Sendable {
    /// Something in the map or a file it uses can't be compiled; the entity it is about, by its place in the map's
    /// file, is given when it's known.
    case broken(MalformedDataError, entity: Int?)

    /// The map has a hole.
    case leak(MapLeak)

    /// The compile was stopped.
    case stopped

    /// Throws when work should stop.
    ///
    /// - Parameter monitor: What follows the work.
    /// - Throws: ``stopped``.
    public static func check(_ monitor: WorkMonitor) throws(MapCompileError) {
        if monitor.isStopped { throw .stopped }
    }

    /// Runs work that reads data, and turns its error into one of a compile.
    ///
    /// - Parameter work: The work.
    /// - Returns: What it made.
    /// - Throws: ``broken(_:entity:)``.
    public static func reading<Output>(
        _ work: () throws(MalformedDataError) -> Output
    ) throws(MapCompileError) -> Output {
        do { return try work() } catch { throw .broken(error, entity: nil) }
    }
}

extension MapCompileError: CustomStringConvertible {
    /// What went wrong, in one line.
    public var description: String {
        switch self {
        case .broken(let error, _): error.description
        case .leak(let leak): leak.description
        case .stopped: "the compile was stopped"
        }
    }
}

extension MapLeak: CustomStringConvertible {
    /// Where the map leaks, in one line.
    public var description: String {
        func text(_ point: SIMD3<Float>) -> String { "(\(point.x) \(point.y) \(point.z))" }
        var line = "the map leaks: the trail has \(trail.count) points"
        if let first = trail.first, let last = trail.last {
            line += " from the entity at \(text(first)) to \(text(last)) outside"
            if trail.count > 2 {
                line += ", through " + trail.dropFirst().dropLast().prefix(6).map(text).joined(separator: " ")
            }
        }
        return line
    }
}
