// SPDX-License-Identifier: GPL-2.0-or-later
import Observation
import RadiantEditor
import RadiantMap
import RadiantRenderer

/// The trail from an entity to the hole, as the last compile found it.
struct LeakTrail: Equatable, Sendable {
    /// The points, from the entity to the outside.
    let points: [MapPoint]

    /// The entity, or `nil` when it isn't known.
    let entity: MapDocument.ObjectID?

    /// The version of the map that was compiled.
    let version: Int
}

/// The lines that the last compile left in the views.
extension MapScene {
    /// The colour of a leak's trail.
    private static let leakColor: SIMD3<Float> = [1, 0.27, 0.23]

    /// The colour of the portals.
    private static let portalColor: SIMD3<Float> = [0.35, 0.78, 0.98]

    /// Keeps the renderer's guides up to date until the task is cancelled.
    func followGuides() async {
        let changes = Observations { [weak self] () -> [SceneGuide]? in self?.guides }
        for await guides in changes {
            guard let guides else { return }
            renderer.guides = guides
            onChange()
        }
    }

    /// The lines to show now.
    var guides: [SceneGuide] {
        var guides: [SceneGuide] = []
        if showsPortals, !portals.isEmpty {
            guides.append(SceneGuide(paths: portals, isClosed: true, color: Self.portalColor, strength: 0.7))
        }
        if let leak {
            guides.append(
                SceneGuide(paths: [leak.points], color: Self.leakColor, strength: isLeakOutdated ? 0.4 : 1))
        }
        return guides
    }

    /// Whether the map was changed since its leak was found.
    var isLeakOutdated: Bool { leak.map { $0.version != session.settledVersion } ?? false }

    /// The leak for the list of issues, or `nil`.
    var leakFact: IssueFacts.Leak? {
        leak.map { IssueFacts.Leak(entity: $0.entity, isOutdated: isLeakOutdated) }
    }

    /// Shows a leak in place of what the last compile left.
    ///
    /// - Parameters:
    ///   - leak: The leak.
    ///   - document: The map that was compiled.
    ///   - version: Its version.
    func show(_ leak: MapLeak, in document: MapDocument, version: Int) {
        let entity = leak.entity.flatMap { document.entities.indices.contains($0) ? document.entities[$0].id : nil }
        self.leak = LeakTrail(points: leak.trail.map { MapPoint($0) }, entity: entity, version: version)
        (leakPoint, portals) = (nil, [])
    }

    /// Shows the portals of a map without a leak in place of what the last compile left.
    ///
    /// - Parameter portals: Their outlines.
    func show(portals: [[SIMD3<Float>]]) {
        (leak, leakPoint) = (nil, nil)
        self.portals = portals.map { $0.map { MapPoint($0) } }
    }
}
