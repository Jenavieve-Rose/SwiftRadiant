// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_FlipTexture and Select_RotateTexture, id's q3radiant/SELECT.CPP
import RadiantGeometry
import RadiantMap

/// The UV editor: moving the chosen faces and curves on their picture.
extension EditorTools {
    /// What a selection's surfaces were worked out for.
    struct SurfaceKey: Equatable {
        /// The map's version.
        let version: Int

        /// The chosen faces.
        let faces: Set<MapFaceID>

        /// The selected objects.
        let selection: Set<MapDocument.ObjectID>
    }

    /// Where the chosen faces, or the selected curves, lie on their picture, or `nil` when there are none.
    ///
    /// During a drag it is where they lie by now.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives, once after each change.
    public var textureOutline: TextureOutline? {
        if isDragging, case .texture(let drag)? = drag { return drag.current.outline }
        return texturedSurfaces?.outline
    }

    /// The chosen faces, or the selected curves, that have the first one's texture.
    private var texturedSurfaces: TexturedSurfaces? {
        let key = SurfaceKey(version: session.version, faces: session.faces, selection: session.selection)
        // A picture's size is known only once the game's files were read.
        if let known = knownSurfaces, known.key == key,
            known.surfaces.map({ $0.pictureSize == textureFacts($0.texture).size }) ?? true
        {
            return known.surfaces
        }
        let surfaces = TexturedSurfaces(faces: key.faces, selection: key.selection, in: session.document) {
            textureFacts($0).size
        }
        knownSurfaces = (key, surfaces)
        return surfaces
    }

    /// Begins a drag in the UV editor.
    ///
    /// ```swift
    /// tools.beginTextureDrag(.inside, at: [0.5, 0.5], grid: 0.125)
    /// tools.dragTexture(to: [0.75, 0.5])
    /// tools.release()
    /// ```
    ///
    /// - Parameters:
    ///   - handle: What is taken hold of.
    ///   - place: The pointer, in pictures from the picture's upper left corner.
    ///   - grid: The distance between two lines of the picture's grid, in pictures.
    public func beginTextureDrag(_ handle: TextureHandle, at place: SIMD2<Double>, grid: Double) {
        cancel()
        guard let surfaces = texturedSurfaces else { return }
        begin(.texture(UVDrag(handle, of: surfaces, at: place, grid: grid)))
    }

    /// Goes on with a drag in the UV editor.
    ///
    /// - Parameters:
    ///   - place: The pointer, in pictures.
    ///   - modifiers: The keys that are held. ``DragModifiers/free`` goes by whole pixels or any angle, and
    ///     ``DragModifiers/straight`` keeps to one axis or to the proportions.
    public func dragTexture(to place: SIMD2<Double>, modifiers: DragModifiers = []) {
        guard isDragging, case .texture(var texture)? = drag else { return }
        let isChanged = texture.move(to: place, modifiers: modifiers)
        drag = .texture(texture)
        guard isChanged else { return session.resetPreview() }
        let walls = Dictionary(grouping: texture.current.walls, by: \.id.brush)
        let curves = Dictionary(uniqueKeysWithValues: texture.current.curves.map { ($0.id, $0) })
        session.preview { document, _ throws(MapEditError) in
            try document.updatePrimitives(Set(walls.keys).union(curves.keys)) { primitive in
                if let curve = curves[primitive.id] { primitive = .patch(curve) }
                guard case .brush(var brush) = primitive, let walls = walls[brush.id] else { return }
                for wall in walls { brush.faces[wall.id.index].projection = wall.projection }
                primitive = .brush(brush)
            }
            return true
        }
    }

    // MARK: Commands

    /// Turns the texture of each selected face and curve a quarter clockwise around its middle.
    public func turnTexture() { change("Rotate Texture") { .turn(90, about: $0) } }

    /// Mirrors the texture of each selected face and curve around its middle.
    ///
    /// - Parameter isVertical: Whether up and down change places, and not left and right.
    public func flipTexture(isVertical: Bool) {
        change("Flip Texture") { .scale(isVertical ? [1, -1] : [-1, 1], about: $0) }
    }

    /// Changes how the texture lies on each selected face and curve.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - change: Returns the change for the middle of what a face or curve shows of the picture.
    private func change(_ name: String, _ change: (SIMD2<Double>) -> TextureChange) {
        let dialect = session.document.dialect
        changeFaces(name, needsShapes: true) { face, wall, _ in
            guard let wall else { return }
            let size = textureFacts(face.texture).size
            let placement = TexturePlacement(face.projection, on: wall.plane, dialect: dialect)
            let middle = Self.middle(wall.corners.map { placement.coordinate(at: $0, pictureSize: size) })
            face.projection = face.projection.changed(
                by: change(middle), on: wall, pictureSize: size, dialect: dialect)
        } patches: { patch in
            let middle = Self.middle(patch.columns.joined().map(\.textureCoordinate))
            patch = patch.changed(by: change(middle), pictureSize: textureFacts(patch.texture).size)
        }
    }

    /// Returns the middle of the box around some places.
    ///
    /// - Parameter places: The places.
    /// - Returns: The middle.
    private static func middle(_ places: [SIMD2<Double>]) -> SIMD2<Double> {
        let first = places.first ?? .zero
        return (places.reduce(first, pointwiseMin) + places.reduce(first, pointwiseMax)) / 2
    }
}
