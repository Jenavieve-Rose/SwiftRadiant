// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
public import Observation
import RadiantFoundation
import RadiantGames
public import RadiantGeometry
import RadiantMap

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
    /// The map.
    public let session: EditorSession

    /// The tool in use.
    ///
    /// Choosing another ends a drag without a change.
    public var tool = Tool.select {
        didSet {
            guard tool != oldValue else { return }
            cancel()
            chosenCorners = nil
        }
    }

    /// Whether textures stay in place on walls that move.
    public var locksTextures = true

    /// The walls whose texture slid in the last change, with the map's version and the selection right after it.
    private(set) var slid: (walls: [SlidingWall], version: Int, selection: Set<MapDocument.ObjectID>)?

    /// Why the last command did nothing, with the map's version and the selection at that time.
    var refused: (reason: Refusal, version: Int, selection: Set<MapDocument.ObjectID>)?

    /// The shape that the Draw tool makes.
    public var form = BrushForm.box

    /// The number of sides of a round shape, which ``form`` brings into its own range.
    public var formSides = 8

    /// The drag under way.
    var drag: Drag?

    /// The handles that were chosen, with the selection they belong to.
    var chosenCorners: (handles: Set<CornerHandle>, selection: Set<MapDocument.ObjectID>)?

    /// The handles of the selected brushes, with the version they were worked out for.
    @ObservationIgnored var knownCorners: (key: CornerKey, corners: SelectedCorners)?

    /// The axes that the selected curves can be bent around, with the version they were worked out for.
    @ObservationIgnored var knownBend: (key: CornerKey, axes: [MapAxis])?

    /// The chosen faces and curves for the UV editor, with what they were worked out for.
    @ObservationIgnored var knownSurfaces: (key: SurfaceKey, surfaces: TexturedSurfaces?)?

    /// The walls whose texture slid while the map was open.
    @ObservationIgnored var slidMemory = SlidWallMemory()

    /// The groups that are selected as wholes, and what they were worked out from.
    @ObservationIgnored var knownGroups: (key: GroupKey, groups: [MapDocument.Group])?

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

    /// A Boolean value that indicates whether a drag, a cut or the choice of a target is under way.
    ///
    /// ``cancel()`` ends it without a change, and so do Undo and Redo, which leave the changes before it alone. It
    /// stays the same while a drag goes on, so a menu can follow it.
    public var isActing: Bool { session.isPreviewing || isConnecting }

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
        let originals = copies ? units.folded(session.selection) : nil
        session.beginPreview()
        transform(by: change, copying: originals)
        session.endPreview(name)
    }

    /// Shows a change to all that was selected when the drag began.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - originals: What copies are made of, which are changed then, or `nil` to change what is selected.
    private func transform(by change: MapTransform, copying originals: Set<MapDocument.ObjectID>? = nil) {
        var walls: [SlidingWall] = []
        let locks = locksTextures
        session.preview { document, selection throws(MapEditError) in
            if let originals { selection = try document.copy(originals) }
            return try document.transform(selection, by: change, locksTextures: locks, sliding: &walls)
        }
        pointOut(walls)
    }

    /// Notes the walls whose texture slid in the change that is shown.
    ///
    /// - Parameter walls: The walls.
    func pointOut(_ walls: [SlidingWall]) {
        keepSlidWalls()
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
            transform(by: .move(by: offset), copying: move.originals)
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
        case .corners(let corners): follow(corners, to: place, modifiers: modifiers)
        case .bend(let bend): follow(bend, to: place, modifiers: modifiers)
        // It follows the pointer in the UV editor only.
        case .texture: break
        case .draw(var draw, let face):
            draw.move(to: place)
            drag = .draw(draw, like: face)
            guard let box = draw.box else { return }
            session.preview { [self, form, formSides] document, selection throws(MapEditError) in
                guard let world = document.world?.id else { return false }
                let group = try groupForNew(in: &document)
                let brushes = form.brushes(
                    filling: box, along: draw.viewAxis, sides: formSides, thickness: draw.grid, like: face,
                    format: document.format, dialect: document.dialect)
                selection = Set(try document.add(brushes.map { .brush($0) }, to: group ?? world))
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
        case .move(let move): session.endPreview(move.originals != nil ? "Duplicate" : "Move")
        case .resize: session.endPreview("Resize")
        case .face: session.endPreview("Move Face")
        case .corners(let corners): finish(corners)
        case .turn: session.endPreview("Rotate")
        case .scale: session.endPreview("Scale")
        case .shear: session.endPreview("Shear")
        case .bend: session.endPreview("Bend")
        case .texture(let texture): session.endPreview(texture.name)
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

    /// Shows a change to what is selected, or the map as it was when it changes nothing.
    ///
    /// - Parameter change: The change.
    private func show(_ change: MapTransform) {
        if change == .identity { session.resetPreview() } else { transform(by: change) }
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
