// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGeometry
import RadiantMap

/// A drag in the UV editor, worked out each time from how the texture lay when it began.
struct UVDrag {
    /// The steps that a turn goes in, in degrees.
    private static let turnStep = 15.0

    /// What was taken hold of.
    let handle: TextureHandle

    /// Where the pointer began, in pictures.
    private let start: SIMD2<Double>

    /// The distance between two lines of the grid, in pictures.
    private let grid: Double

    /// The faces and curves when the drag began.
    private let original: TexturedSurfaces

    /// Where they lay on the picture.
    private let outline: TextureOutline

    /// The faces and curves as they are shown.
    private(set) var current: TexturedSurfaces

    /// How far they have turned, in degrees.
    private(set) var degrees = 0.0

    /// Begins a drag.
    ///
    /// - Parameters:
    ///   - handle: What is taken hold of.
    ///   - surfaces: The faces and curves.
    ///   - start: The pointer, in pictures.
    ///   - grid: The distance between two lines of the grid.
    init(_ handle: TextureHandle, of surfaces: TexturedSurfaces, at start: SIMD2<Double>, grid: Double) {
        self.handle = handle
        self.start = start
        self.grid = grid
        original = surfaces
        current = surfaces
        outline = surfaces.outline
    }

    /// The name of the undo step.
    var name: String {
        switch handle {
        case .inside: "Shift Texture"
        case .edge: "Scale Texture"
        case .ring: "Rotate Texture"
        }
    }

    /// Follows the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer, in pictures.
    ///   - modifiers: The keys that are held.
    /// - Returns: `false` when the texture lies as it did when the drag began.
    mutating func move(to place: SIMD2<Double>, modifiers: DragModifiers) -> Bool {
        let change =
            switch handle {
            case .inside: shift(to: place, modifiers)
            case .edge(let toward): scale(toward, to: place, modifiers)
            case .ring: turn(to: place, modifiers)
            }
        current = change.isNothing ? original : original.changed(by: change)
        return !change.isNothing
    }

    // MARK: Changes

    /// Works out a shift, which puts the corner nearest to where the pointer began on the grid.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: The change.
    private func shift(to place: SIMD2<Double>, _ modifiers: DragModifiers) -> TextureChange {
        var way = place - start
        let size = outline.pictureSize
        if modifiers.contains(.straight) { way[abs(way.x * size.x) < abs(way.y * size.y) ? 0 : 1] = 0 }
        let corner = outline.points.min { distance($0) < distance($1) } ?? start
        for part in 0..<2 where way[part] != 0 {
            way[part] = snapped(corner[part] + way[part], part, modifiers, from: corner[part]) - corner[part]
        }
        return .shift(way)
    }

    /// Works out a scale, which puts the side or corner that is dragged on the grid.
    ///
    /// The opposite side or corner stays, and nothing gets smaller than a pixel.
    ///
    /// - Parameters:
    ///   - toward: Which side or corner is dragged.
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: The change.
    private func scale(
        _ toward: SIMD2<Double>, to place: SIMD2<Double>, _ modifiers: DragModifiers
    ) -> TextureChange {
        var (factors, anchor) = (SIMD2<Double>.one, outline.center)
        for part in 0..<2 where toward[part] != 0 {
            let isHigh = toward[part] > 0
            let (moved, fixed) = isHigh ? (outline.high, outline.low) : (outline.low, outline.high)
            let length = moved[part] - fixed[part]
            guard abs(length) > 1e-9 else { continue }
            anchor[part] = fixed[part]
            let end = snapped(moved[part] + place[part] - start[part], part, modifiers, from: moved[part])
            factors[part] = max((end - fixed[part]) / length, 1 / (abs(length) * outline.pictureSize[part]))
        }
        if modifiers.contains(.straight), toward.x != 0, toward.y != 0 {
            // The axis that changed more decides.
            factors = SIMD2(repeating: abs(log(factors.x)) > abs(log(factors.y)) ? factors.x : factors.y)
        }
        return .scale(factors, about: anchor)
    }

    /// Works out a turn around the middle, in steps or freely.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    /// - Returns: The change.
    private mutating func turn(to place: SIMD2<Double>, _ modifiers: DragModifiers) -> TextureChange {
        let angles = [start, place].map { place in
            let way = (place - outline.center) * original.unit
            return atan2(way.y, way.x) * 180 / .pi
        }
        var turned = (angles[1] - angles[0]).remainder(dividingBy: 360)
        if !modifiers.contains(.free) { turned = (turned / Self.turnStep).rounded() * Self.turnStep }
        degrees = turned + 0
        return .turn(degrees, about: outline.center)
    }

    // MARK: Helpers

    /// Returns how far a place is from where the pointer began, in pixels, squared.
    ///
    /// - Parameter place: The place.
    /// - Returns: The distance.
    private func distance(_ place: SIMD2<Double>) -> Double {
        let way = (place - start) * outline.pictureSize
        return (way * way).sum()
    }

    /// Returns the place on the grid, or on a whole pixel, that is nearest to another.
    ///
    /// - Parameters:
    ///   - place: The place along an axis.
    ///   - part: The axis: 0 across, and 1 down.
    ///   - modifiers: The keys that are held.
    ///   - old: The place before the drag, which counts as on the grid too, so that a small drag changes nothing.
    /// - Returns: The nearest place.
    private func snapped(_ place: Double, _ part: Int, _ modifiers: DragModifiers, from old: Double) -> Double {
        let step = modifiers.contains(.free) ? 1 / outline.pictureSize[part] : grid
        let nearest = (place / step).rounded() * step
        return abs(old - place) <= abs(nearest - place) ? old : nearest
    }
}
