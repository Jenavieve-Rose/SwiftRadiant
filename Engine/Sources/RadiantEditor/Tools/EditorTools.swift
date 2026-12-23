// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
public import Observation
import RadiantFoundation
import RadiantGames
public import RadiantGeometry
public import RadiantMap

/// The tools that change a map with the pointer, without any interface.
///
/// A view says where the pointer is. While a drag is under way the session shows what it would do, always worked out
/// from the map as it was when the drag began. Its end is one undo step.
///
/// ```swift
/// tools.beginMove(at: place, grabbed: point, grid: 16)
/// tools.drag(to: otherPlace)
/// tools.release()
/// ```
@MainActor
@Observable
public final class EditorTools {
    /// What a press of the button does.
    public enum Tool: CaseIterable, Sendable {
        /// Selects, moves and resizes.
        case select

        /// Draws a brush.
        case draw

        /// Cuts what is selected.
        case clip

        /// Selects single faces, and moves a wall.
        case faces

        /// Turns what is selected.
        case rotate

        /// Stretches what is selected.
        case scale

        /// Slants what is selected.
        case shear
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

        /// Of a new brush.
        case draw(DrawDrag, like: MapDocument.Face)

        /// Of a ring, with how far it has turned in degrees.
        case turn(TurnDrag, degrees: Double)

        /// Of a side or a corner that stretches.
        case scale(ScaleDrag)

        /// Of a side that slants.
        case shear(ShearDrag)
    }

    /// The map.
    public let session: EditorSession

    /// The tool in use.
    ///
    /// Choosing another ends a drag without a change.
    public var tool = Tool.select { didSet { if tool != oldValue { cancel() } } }

    /// Whether textures stay in place on walls that move.
    public var locksTextures = true

    /// The walls whose texture slid in the last change, with the map's version and the selection right after it.
    private var slid: (walls: [SlidingWall], version: Int, selection: Set<MapDocument.ObjectID>)?

    /// The drag under way.
    var drag: Drag?

    /// The cut that is being laid out.
    var clip: ClipPlan?

    /// Whether the cut goes through anything.
    var isCutting = false

    /// The face whose texture the last new brush got.
    @ObservationIgnored private var lastFace: MapDocument.Face?

    /// Says how large a texture's picture is and what it gives a face, by the name a face has.
    @ObservationIgnored public var textureFacts: (String) -> TextureFacts = { _ in TextureFacts() }

    /// The texture that was chosen last, and the face it came from if it was copied from one.
    var kept: (texture: String, face: MapDocument.Face?)?

    /// The key that the entity clicked next gives its name to, or `nil` when none is waited for.
    var connectingKey: String?

    /// The textures that were chosen last, the latest first.
    public internal(set) var recentTextures: [String] = []

    /// The classes of the entities that were added last, the latest first.
    public internal(set) var recentEntities: [String] = []

    /// Creates the tools of a map.
    ///
    /// - Parameter session: The map.
    public init(session: EditorSession) { self.session = session }

    /// A Boolean value that indicates whether a drag is under way, or a drawn brush is waiting for its height.
    public var isDragging: Bool { drag != nil && session.isPreviewing }

    /// The walls whose texture slid in the last change although textures are locked.
    ///
    /// They are named until the map or the selection changes again.
    public var slidingWalls: [SlidingWall] {
        guard let slid, slid.version == session.version, slid.selection == session.selection else { return [] }
        return slid.walls
    }

    // MARK: Changing at once

    /// Changes what is selected, in one undo step.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - name: Its name in the Edit menu.
    ///   - copies: Whether copies are changed, which are selected then.
    public func apply(_ change: MapTransform, named name: String, copies: Bool = false) {
        cancel()
        guard !session.selection.isEmpty else { return }
        session.beginPreview()
        transform(by: change, copies: copies)
        session.endPreview(name)
    }

    /// Shows a change to all that was selected when the drag began.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - copies: Whether copies are changed.
    private func transform(by change: MapTransform, copies: Bool) {
        var walls: [SlidingWall] = []
        let locks = locksTextures
        session.preview { document, selection throws(MapEditError) in
            try document.transform(&selection, by: change, copies: copies, locksTextures: locks, sliding: &walls)
        }
        slid = walls.isEmpty ? nil : (walls, session.version, session.selection)
    }

    // MARK: Going on

    /// Goes on with a drag.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - modifiers: The keys that are held.
    public func drag(to place: PointerPlace, modifiers: DragModifiers = []) {
        guard isDragging, let current = drag else {
            drag = nil
            return
        }
        switch current {
        case .move(var move):
            let offset = move.offset(to: place, modifiers: modifiers)
            drag = .move(move)
            guard offset != .zero else { return session.resetPreview() }
            transform(by: .move(by: offset), copies: move.copies)
        case .turn(var turn, _):
            let degrees = turn.degrees(at: place, isFree: modifiers.contains(.free))
            drag = .turn(turn, degrees: degrees)
            show(.turn(turn.axis, degrees: degrees, about: turn.center))
        case .scale(let scale):
            guard let change = scale.change(to: place, isEven: modifiers.contains(.straight)) else { return }
            show(change)
        case .shear(let shear):
            guard let change = shear.change(to: place) else { return }
            show(change)
        case .resize(let resize):
            guard let side = resize.side(at: place) else { return }
            guard side != resize.side else { return session.resetPreview() }
            session.preview { [locksTextures] document, selection throws(MapEditError) in
                try document.resize(selection, by: resize, to: side, locksTextures: locksTextures)
            }
        case .face(let face):
            guard let offset = face.offset(at: place) else { return }
            guard offset != .zero else { return session.resetPreview() }
            session.preview { [locksTextures] document, _ throws(MapEditError) in
                try document.move(face.face, by: offset, locksTextures: locksTextures)
            }
        case .draw(var draw, let face):
            draw.move(to: place)
            drag = .draw(draw, like: face)
            guard let box = draw.box else { return }
            session.preview { document, selection throws(MapEditError) in
                guard let world = document.world else { return false }
                try document.openDefaultLayer()
                let brush = MapDocument.Brush.filling(box, like: face, format: document.format)
                selection = Set(try document.add([.brush(brush)], to: world.id))
                return true
            }
        }
    }

    // MARK: Ending

    /// Ends a drag with its change, or goes on to a drawn brush's height.
    public func release() {
        defer { if !session.isPreviewing { drag = nil } }
        guard isDragging, let current = drag else { return }
        switch current {
        case .move(let move): session.endPreview(move.copies ? "Duplicate" : "Move")
        case .resize: session.endPreview("Resize")
        case .face: session.endPreview("Move Face")
        case .turn: session.endPreview("Rotate")
        case .scale: session.endPreview("Scale")
        case .shear: session.endPreview("Shear")
        case .draw(var draw, let face):
            if draw.finishRectangle() {
                drag = .draw(draw, like: face)
            } else {
                if draw.box != nil { lastFace = face }
                session.endPreview("Draw Brush")
            }
        }
    }

    /// Ends a drag, or the wait for a target, and puts everything back.
    public func cancel() {
        drag = nil
        clip = nil
        connectingKey = nil
        session.cancelPreview()
    }

    // MARK: Flipping

    /// Flips what is selected, in one undo step.
    ///
    /// - Parameters:
    ///   - axis: The axis whose direction is turned around.
    ///   - box: The box around the selection.
    public func flip(_ axis: MapAxis, of box: MapBox) {
        guard !box.isEmpty else { return }
        apply(.flip(axis, about: box.center), named: "Flip")
    }

    /// How far the ring that is dragged has turned, in degrees, or `nil` when none is.
    public var turnedDegrees: Double? {
        guard isDragging, case .turn(_, let degrees)? = drag else { return nil }
        return degrees
    }

    /// Whether a drawn brush is waiting for its height, which the next click sets.
    public var isPullingHeight: Bool {
        guard isDragging, case .draw(let draw, _)? = drag else { return false }
        return draw.phase == .height
    }

    /// Shows a change to what is selected, or the map as it was when it changes nothing.
    ///
    /// - Parameter change: The change.
    private func show(_ change: MapTransform) {
        if change == .identity { session.resetPreview() } else { transform(by: change, copies: false) }
    }

    /// Returns the face whose texture a new brush gets: the one that was chosen last, or that of the selected brush, or
    /// of the last new one, or the map's first.
    ///
    /// - Returns: The face. In a map without brushes it has a texture that no game has, at the game's usual scale.
    func faceForNewBrush() -> MapDocument.Face {
        var face = faceToFollow()
        if let kept { put(kept.texture, on: &face, changesContents: true) }
        return face
    }

    /// Returns the face that a new brush follows as long as no texture was chosen.
    ///
    /// - Returns: The face.
    private func faceToFollow() -> MapDocument.Face {
        var first: MapDocument.Face?
        for entity in session.document.entities {
            for case .brush(let brush) in entity.primitives {
                if session.selection.contains(brush.id) || session.selection.contains(entity.id),
                    let face = brush.faces.first
                {
                    return face
                }
                first = first ?? brush.faces.first
            }
        }
        if let face = lastFace ?? first { return face }
        let up = FacePlane(normal: [0, 0, 1], distance: 0)
        return MapDocument.Face(
            points: MapPlanePoints(.zero, .zero, .zero), texture: "none",
            projection: .unturned(
                in: session.document.format, facing: up, scale: SIMD2(repeating: session.profile.textureScale),
                pictureSize: textureFacts("none").size))
    }
}
