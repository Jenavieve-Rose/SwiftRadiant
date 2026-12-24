// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
public import RadiantGeometry
public import RadiantMap

extension EditorTools {
    // MARK: Beginning

    /// Begins to move what is selected.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - point: The point that was grabbed.
    ///   - grid: The grid's step.
    ///   - copies: Whether copies are moved, and the originals stay.
    public func beginMove(at place: PointerPlace, grabbed point: MapPoint, grid: Int, copies: Bool = false) {
        cancel()
        guard !session.selection.isEmpty else { return }
        let originals = copies ? units.folded(session.selection) : nil
        begin(.move(MoveDrag(at: place, grabbed: point, grid: Double(grid), originals: originals)))
    }

    /// Begins to move a side of what is selected.
    ///
    /// - Parameters:
    ///   - axis: The axis the side moves along.
    ///   - isHigh: Whether it is the side with the larger coordinate.
    ///   - box: The box around the selection.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    public func beginResize(_ axis: MapAxis, isHigh: Bool, of box: MapBox, at place: PointerPlace, grid: Int) {
        cancel()
        guard !box.isEmpty, let drag = ResizeDrag(axis, isHigh: isHigh, of: box, at: place, grid: Double(grid))
        else { return }
        begin(.resize(drag))
    }

    /// Begins to turn what is selected.
    ///
    /// - Parameters:
    ///   - axis: The axis to turn around.
    ///   - box: The box around the selection.
    ///   - place: The pointer.
    public func beginTurn(_ axis: MapAxis, of box: MapBox, at place: PointerPlace) {
        cancel()
        guard !box.isEmpty, let drag = TurnDrag(axis, of: box, at: place) else { return }
        begin(.turn(drag, degrees: 0))
    }

    /// Begins to stretch what is selected.
    ///
    /// - Parameters:
    ///   - toward: The side or corner of the box that is dragged: −1 or 1 along each axis it moves along, and 0 along
    ///     the others.
    ///   - box: The box around the selection.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    public func beginScale(toward: SIMD3<Double>, of box: MapBox, at place: PointerPlace, grid: Int) {
        cancel()
        guard !box.isEmpty, let drag = ScaleDrag(toward: toward, of: box, at: place, grid: Double(grid)) else { return }
        begin(.scale(drag))
    }

    /// Begins to slant what is selected.
    ///
    /// - Parameters:
    ///   - axis: The axis at right angles to the side that is dragged.
    ///   - isHigh: Whether it is the side with the larger coordinate.
    ///   - box: The box around the selection.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    public func beginShear(_ axis: MapAxis, isHigh: Bool, of box: MapBox, at place: PointerPlace, grid: Int) {
        cancel()
        guard !box.isEmpty, let drag = ShearDrag(axis, isHigh: isHigh, of: box, at: place, grid: Double(grid))
        else { return }
        begin(.shear(drag))
    }

    /// Begins to draw a brush.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - wall: The point of a wall under the pointer and the direction the wall faces, or `nil` for the floor at 0.
    ///   - depth: What the brush fills along the axis a flat view looks along.
    ///   - grid: The grid's step.
    public func beginDraw(
        at place: PointerPlace, on wall: (point: MapPoint, normal: SIMD3<Double>)?, depth: ClosedRange<Double>,
        grid: Int
    ) {
        cancel()
        guard let drag = DrawDrag(at: place, on: wall, depth: depth, grid: Double(grid)) else { return }
        begin(.draw(drag, like: faceForNewBrush()))
    }

    /// Begins to move the wall of a face.
    ///
    /// - Parameters:
    ///   - face: The face.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    public func beginFaceMove(_ face: MapFaceID, at place: PointerPlace, grid: Int) {
        cancel()
        guard let brush = session.document.brush(face.brush),
            let drag = FaceDrag(face, of: brush, at: place, grid: Double(grid), dialect: session.document.dialect)
        else { return }
        begin(.face(drag))
    }

    /// Begins a drag.
    ///
    /// - Parameter drag: The drag.
    func begin(_ drag: Drag) {
        session.beginPreview()
        self.drag = drag
    }

    // MARK: What the views show of a drag

    /// How far the ring that is dragged has turned, in degrees, or `nil` when none is.
    public var turnedDegrees: Double? {
        guard isDragging else { return nil }
        return switch drag {
        case .turn(_, let degrees): degrees
        case .bend(let bend): bend.degrees
        case .texture(let texture) where texture.handle == .ring: texture.degrees
        default: nil
        }
    }

    /// Whether a drawn brush is waiting for its height, which the next click sets.
    public var isPullingHeight: Bool {
        guard isDragging, case .draw(let draw, _)? = drag else { return false }
        return draw.phase == .height
    }
}
