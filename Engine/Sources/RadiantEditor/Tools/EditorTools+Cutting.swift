// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
import RadiantGeometry
import RadiantMap

extension EditorTools {
    // MARK: Cutting

    /// The points of the cut that is being laid out.
    public var clipPoints: [MapPoint] { session.isPreviewing ? clip?.points ?? [] : [] }

    /// A Boolean value that indicates whether there is a cut to make.
    ///
    /// Both parts are shown then, and the one that stays is selected.
    public var canClip: Bool { !clipPoints.isEmpty && isCutting }

    /// Adds a point to the cut through what is selected.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - wall: The point of a wall under the pointer and the direction the wall faces, or `nil` for the floor at 0.
    ///   - level: Where the point lies along the axis that a flat view looks along.
    ///   - grid: The grid's step.
    public func addClipPoint(
        at place: PointerPlace, on wall: (point: MapPoint, normal: SIMD3<Double>)?, level: Double = 0, grid: Int
    ) {
        guard let new = ClipPlan.point(at: place, on: wall, level: level, grid: Double(grid)) else { return }
        var plan = clipPoints.isEmpty ? ClipPlan() : clip ?? ClipPlan()
        if clipPoints.isEmpty {
            cancel()
            guard !session.selection.isEmpty else { return }
            session.beginPreview()
        }
        plan.add(new.point, depth: new.depth, limit: new.limit)
        clip = plan
        showCut()
    }

    /// Moves a point of the cut.
    ///
    /// - Parameters:
    ///   - index: Its position in ``clipPoints``.
    ///   - place: The pointer.
    ///   - wall: The point of a wall under the pointer and the direction the wall faces, or `nil` for the floor at 0.
    ///   - level: Where the point lies along the axis that a flat view looks along.
    ///   - grid: The grid's step.
    public func moveClipPoint(
        _ index: Int, to place: PointerPlace, on wall: (point: MapPoint, normal: SIMD3<Double>)?, level: Double = 0,
        grid: Int
    ) {
        guard clipPoints.indices.contains(index),
            let new = ClipPlan.point(at: place, on: wall, level: level, grid: Double(grid)),
            new.point != clipPoints[index]
        else { return }
        clip?.move(index, to: new.point)
        showCut()
    }

    /// Keeps the other side of the cut.
    public func switchClipSide() {
        guard canClip else { return }
        clip?.keepsFront.toggle()
        showCut()
    }

    /// Makes the cut, in one undo step.
    ///
    /// - Parameter keepsBoth: Whether both parts stay.
    public func finishClip(keepsBoth: Bool) {
        guard canClip, let clip, let plane = clip.plane else { return }
        session.preview { document, selection throws(MapEditError) in
            try document.cut(&selection, by: plane, keepsFront: clip.keepsFront, stage: keepsBoth ? .both : .one)
        }
        self.clip = nil
        session.endPreview("Clip")
    }

    /// Shows the cut as it is laid out.
    private func showCut() {
        isCutting = false
        session.resetPreview()
        guard let clip, let plane = clip.plane else { return }
        session.preview { document, selection throws(MapEditError) in
            isCutting = try document.cut(&selection, by: plane, keepsFront: clip.keepsFront, stage: .preview)
            return isCutting
        }
    }
}
