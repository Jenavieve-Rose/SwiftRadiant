// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
public import RadiantMap

extension EditorTools {
    /// What a press of the button does.
    public enum Tool: CaseIterable, Sendable {
        /// Selects, moves and resizes.
        case select

        /// Draws a brush.
        case draw

        /// Cuts what is selected.
        case clip

        /// Moves the corners of what is selected.
        case vertices

        /// Moves the edges of what is selected.
        case edges

        /// Selects single faces, and moves a wall.
        case faces

        /// Turns what is selected.
        case rotate

        /// Stretches what is selected.
        case scale

        /// Slants what is selected.
        case shear

        /// Bends the selected curves. It is in the menu for curves, and not in ``mainTools``.
        case bend

        /// The tools of the toolbar, which every game has.
        public static let mainTools = allCases.filter { $0 != .bend }
    }

    /// A wall whose texture slid, because the map's format can't hold it in place.
    public struct SlidingWall: Equatable, Sendable {
        /// The brush.
        public let brush: MapDocument.ObjectID

        /// The wall's position in the brush.
        public let face: Int

        /// The texture's name.
        public let texture: String
    }

    /// A drag.
    enum Drag {
        /// Of objects.
        case move(MoveDrag)

        /// Of a side.
        case resize(ResizeDrag)

        /// Of a face.
        case face(FaceDrag)

        /// Of corners or edges.
        case corners(CornerDrag)

        /// Of a new brush.
        case draw(DrawDrag, like: MapDocument.Face)

        /// Of a ring, with how far it has turned in degrees.
        case turn(TurnDrag, degrees: Double)

        /// Of a side or a corner that stretches.
        case scale(ScaleDrag)

        /// Of a side that slants.
        case shear(ShearDrag)

        /// Of the end of curves.
        case bend(BendDrag)

        /// Of faces and curves on their picture.
        case texture(UVDrag)
    }
}
