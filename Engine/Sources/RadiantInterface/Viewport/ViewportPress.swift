// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantEditor
import RadiantGeometry
import RadiantMap

/// What a drag with the right or the middle button does.
enum ViewportDrag {
    /// Turns the 3D view's viewer. The pointer is hidden and stays where it is.
    case look

    /// Moves a view's viewer sideways, by the view's position.
    case pan(Int)
}

/// Something that was clicked.
struct ClickTarget: Equatable {
    /// The place in the window.
    let point: CGPoint

    /// The object.
    let id: MapDocument.ObjectID

    /// How far down in what lies under the pointer the object is.
    let depth: Int
}

/// A press of the left button on an object, which may become a drag.
struct LeftPress {
    /// The view's position.
    let view: Int

    /// The place in the window.
    let point: CGPoint

    /// The place in the map.
    let place: PointerPlace

    /// The point of the object under the pointer.
    let grabbed: MapPoint

    /// What to select if the button comes up without a drag, or `nil` when that is done.
    let waitingPicks: [Pick]?

    /// The face under the pointer, when the Faces tool is in use.
    var face: MapFaceID?

    /// The corners or edges under the pointer, when their tool is in use.
    var corners: Set<CornerHandle> = []
}
