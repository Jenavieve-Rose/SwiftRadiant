// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantEditor
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

extension MapScene {
    /// Returns the picture of a texture for a list.
    ///
    /// - Parameter name: The texture's name, as a face has it.
    /// - Returns: The picture, or `nil` when the game has no such texture.
    func picture(ofTexture name: String) async -> CGImage? {
        guard let texture = await assets?.textures([name]).first.flatMap(\.self) else { return nil }
        return CGImage.make(from: texture.image)
    }

    /// Returns a small picture of a texture, or why there is none.
    ///
    /// - Parameter name: The texture's name.
    /// - Returns: The picture, or `nil` before the game's textures are found.
    func thumbnail(ofTexture name: String) async -> TextureThumbnail? {
        if let known = thumbnails[name] { return known }
        guard let made = await assets?.thumbnail(of: name) else { return nil }
        thumbnails[name] = made
        return made
    }

    /// Draws a picture of the map for the welcome window.
    ///
    /// - Parameter camera: The viewer.
    /// - Returns: The picture, or `nil` when it can't be drawn.
    func picture(from camera: PerspectiveCamera) -> CGImage? {
        guard hasShapes, problem == nil else { return nil }
        let picture = try? renderer.picture(of: .solid(camera, .textured), size: SIMD2(640, 400), theme: .standard)
        return picture.flatMap { CGImage.make(from: $0) }
    }

    /// Returns what is under a line through the map, the nearest first.
    ///
    /// - Parameters:
    ///   - ray: The line.
    ///   - showsHelpers: Whether triggers and the like are shown, so that they can be found.
    /// - Returns: What can be selected along it.
    func picks(along ray: PickRay, helpers showsHelpers: Bool) -> [Pick] {
        let hidden = hidden
        return shapes.picks(along: ray) { shape in
            !hidden.contains(shape.id) && !locked.contains(shape.id) && (showsHelpers || !helpers.contains(shape.id))
        }
    }

    /// Returns what is under a place in a flat view, the nearest first.
    ///
    /// - Parameters:
    ///   - point: The place in the map: to the right, and up.
    ///   - axis: The view.
    ///   - reach: How far from a line counts as on it, in the map's units.
    /// - Returns: What can be selected there.
    func picks(at point: SIMD2<Double>, in axis: FlatAxis, reach: Double) -> [Pick] {
        let hidden = hidden
        return shapes.picks(at: point, in: axis, reach: reach) { !hidden.contains($0.id) && !locked.contains($0.id) }
    }

    /// Whether the views show the newest version of the map, so that a drag can go on.
    ///
    /// A step of a large drag can take longer than a refresh. Steps that come sooner wait for each other, and each is
    /// shown later than if it had come alone. While textures load the map changes without being shown.
    var isReadyForStep: Bool { !hasShapes || progress != nil || shownVersion == session.version }

    /// How long the latest frames took.
    var times: FrameTimes { renderer.times }

    /// Starts measuring frames anew.
    func resetTimes() { renderer.resetTimes() }

    /// A Boolean value that indicates whether there is nothing in the map to see.
    var isEmpty: Bool { hasShapes && progress == nil && shapes.shapes.isEmpty }

    /// Returns the step of the grid on the 3D view's floor.
    ///
    /// The floor is where a brush is drawn when no wall is under the pointer, so it shows with the Draw tool. In an empty
    /// map there would be nothing to see without it.
    ///
    /// - Parameter state: The views.
    /// - Returns: The step, or `nil` when the floor isn't shown.
    func floorGridStep(_ state: ViewState) -> Double? {
        state.showsGrid && (tools.tool == .draw || isEmpty) ? Double(state.gridStep) : nil
    }

    /// Returns the corners of a face.
    ///
    /// - Parameter face: The face.
    /// - Returns: The corners, or `nil` when it isn't a wall of its brush.
    func corners(of face: MapFaceID) -> [MapPoint]? {
        guard case .brush(let brush)? = shapes[face.brush]?.outline else { return nil }
        return brush.faces.first { $0.index == face.index }?.corners
    }

    /// Returns the box around some objects.
    ///
    /// - Parameter ids: The objects. An entity stands for its brushes.
    /// - Returns: The box, or an empty one when none has a shape.
    func box(of ids: Set<MapDocument.ObjectID>) -> MapBox {
        guard !ids.isEmpty else { return .empty }
        return shapes.shapes.values.reduce(into: .empty) { box, shape in
            if ids.contains(shape.id) || ids.contains(shape.owner), !shape.box.isEmpty { box.insert(shape.box) }
        }
    }

    /// Returns the box around what is selected in the newest map.
    ///
    /// ``selectionBox`` follows a moment later, and not at all while textures load. A change that begins with a box must
    /// not begin with an old one.
    ///
    /// - Returns: The box, or an empty one.
    func newestBox() -> MapBox {
        MapShapes.box(of: session.selection, in: session.document) { [looks] entity in
            looks?.look(of: entity) ?? EntityLooks.plainLook(of: entity)
        }
    }

    /// Hands the renderer the lines from what is selected to what it acts on, and to it from what acts on it.
    func markLinks() {
        renderer.links = session.document.links(of: session.selection).compactMap { link in
            let boxes = [link.from, link.to].map { box(of: [$0]) }
            guard boxes.allSatisfy({ !$0.isEmpty }) else { return nil }
            return SceneLink(from: boxes[0].center, to: boxes[1].center)
        }
    }

    /// Tells the renderer which faces are selected by themselves.
    func markFaces() {
        renderer.markedFaces = session.faces.compactMap(corners)
    }
}
