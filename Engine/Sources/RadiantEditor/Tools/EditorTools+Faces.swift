// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_SetTexture and FindReplaceTextures, id's q3radiant/SELECT.CPP; SetFaceTexdef, id's
// q3radiant/Brush.cpp
import RadiantGames
public import RadiantGeometry
import RadiantMap

/// Commands for the textures of what is selected: single faces, or every face of the selected brushes.
extension EditorTools {
    /// The most names that ``recentTextures`` and ``recentEntities`` have.
    static let recentLimit = 40

    /// The texture that was chosen last, which new brushes get, or `nil`.
    public var currentTexture: String? { kept?.texture }

    /// Puts a texture on what is selected, and chooses it for new brushes.
    ///
    /// The faces keep their placement, and the flags that were set by hand.
    ///
    /// - Parameter name: The texture's name.
    public func applyTexture(_ name: String) {
        kept = (name, nil)
        note(name)
        changeFaces("Change Texture") { face, _, isWhole in
            put(name, on: &face, changesContents: isWhole)
        } patches: { patch in
            patch.texture = name
        }
    }

    /// Chooses the texture of the first selected face for later, with its placement and its flags.
    public func keepTexture() {
        guard let source = firstTexture() else { return }
        kept = source
        note(source.texture)
    }

    /// Puts the chosen texture on what is selected, with the placement and the flags it was chosen with.
    public func applyKeptTexture() {
        guard let kept else { return }
        guard let source = kept.face else { return applyTexture(kept.texture) }
        changeFaces("Apply Texture") { face, _, _ in
            copy(source, to: &face)
        } patches: { patch in
            patch.texture = source.texture
        }
    }

    /// Copies the first selected face's texture, with its placement and flags, to another face.
    ///
    /// - Parameter target: The other face. What is selected stays so.
    public func copyTexture(to target: MapFaceID) {
        guard let source = firstTexture()?.face ?? kept?.face else {
            if let kept { changeFaces("Copy Texture", of: [target]) { face, _, _ in put(kept.texture, on: &face) } }
            return
        }
        changeFaces("Copy Texture", of: [target]) { face, _, _ in copy(source, to: &face) }
    }

    /// Puts one texture in the place of another.
    ///
    /// - Parameters:
    ///   - old: The texture's name. Case and the kind of slash make no difference.
    ///   - new: The name of the one that takes its place.
    ///   - inSelection: Whether only what is selected changes, and not the whole map.
    /// - Returns: The number of faces and patches that had the texture, or `nil` when a map can't hold the new name.
    ///   Nothing changes then.
    @discardableResult
    public func replaceTexture(_ old: String, with new: String, inSelection: Bool) -> Int? {
        let wanted = Self.plainName(old)
        var (count, isOther) = (0, false)
        let version = session.version
        let everything = inSelection ? nil : Set(session.document.entities.lazy.flatMap(\.primitives).map(\.id))
        changeFaces("Replace Texture", in: everything) { face, _, _ in
            guard Self.plainName(face.texture) == wanted else { return }
            isOther = isOther || face.texture != new
            put(new, on: &face)
            count += 1
        } patches: { patch in
            guard Self.plainName(patch.texture) == wanted else { return }
            isOther = isOther || patch.texture != new
            patch.texture = new
            count += 1
        }
        return isOther && session.version == version ? nil : count
    }

    // MARK: Placing

    /// Sets one number of the selected faces' placement.
    ///
    /// - Parameters:
    ///   - number: The number.
    ///   - value: Its new value. A scale of 0 changes nothing.
    public func setTexture(_ number: TextureNumber, to value: Double) {
        let dialect = session.document.dialect
        let name = number == .angle ? "Rotate Texture" : [.shiftX, .shiftY].contains(number) ? "Shift" : "Scale"
        changeFaces(name.hasSuffix("Texture") ? name : "\(name) Texture") { face, _, _ in
            let size = textureFacts(face.texture).size
            face.projection =
                face.projection.setting(number, to: value, pictureSize: size, dialect: dialect) ?? face.projection
        }
    }

    /// Makes the texture of each selected face and patch as large as the face.
    ///
    /// - Parameter times: How many times the picture shows across and down.
    public func fitTexture(times: SIMD2<Double> = .one) {
        place("Fit Texture") { projection, face, size, dialect in
            projection.fitted(to: face, times: times, pictureSize: size, dialect: dialect)
        } patches: { patch in
            patch = patch.fitted(times: times)
        }
    }

    /// Moves the texture of each selected face to one of its edges, or to its middle.
    ///
    /// - Parameter edge: The edge.
    public func alignTexture(_ edge: TextureEdge) {
        place("Align Texture") { projection, face, size, dialect in
            projection.aligned(edge, on: face, pictureSize: size, dialect: dialect)
        }
    }

    /// Takes the shift and the angle from the selected faces' textures, and gives them the game's usual scale.
    public func resetTexture() {
        let scale = SIMD2(repeating: session.profile.textureScale)
        place("Reset Texture") { projection, face, size, _ in
            .unturned(in: projection.format, facing: face.plane, scale: scale, pictureSize: size)
        } patches: { patch in
            patch = laidNaturally(patch)
        }
    }

    /// Changes the placement on each selected face that is a wall of its brush.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - change: Returns the new placement from the old one, the wall, the picture's size and the dialect.
    ///   - patches: Changes a patch.
    private func place(
        _ name: String,
        _ change: (MapFaceProjection, BrushShape.Face, SIMD2<Double>, MapDialect) -> MapFaceProjection,
        patches: (inout MapPatch) -> Void = { _ in }
    ) {
        let dialect = session.document.dialect
        changeFaces(name, needsShapes: true) { face, shape, _ in
            guard let shape else { return }
            face.projection = change(face.projection, shape, textureFacts(face.texture).size, dialect)
        } patches: {
            patches(&$0)
        }
    }

    // MARK: Helpers

    /// Returns a texture's name as names are compared.
    ///
    /// - Parameter name: The name.
    /// - Returns: The name in small letters, with forward slashes.
    nonisolated static func plainName(_ name: String) -> String { name.lowercased().replacing("\\", with: "/") }

    /// Notes that a texture was chosen.
    ///
    /// - Parameter name: The texture's name.
    private func note(_ name: String) {
        recentTextures.removeAll { $0 == name }
        recentTextures.insert(name, at: 0)
        if recentTextures.count > Self.recentLimit { recentTextures.removeLast() }
    }

    /// Returns the texture of the first selected face or patch.
    ///
    /// - Returns: The texture's name and the face, which a patch doesn't have, or `nil` when nothing has one.
    private func firstTexture() -> (texture: String, face: MapDocument.Face?)? {
        if let first = session.faces.min(by: { $0.index < $1.index }) {
            guard let brush = session.document.brush(first.brush) else { return nil }
            return (brush.faces[first.index].texture, brush.faces[first.index])
        }
        let chosen = session.document.bodies(of: session.selection).primitives
        guard !chosen.isEmpty else { return nil }
        for entity in session.document.entities {
            for primitive in entity.primitives where chosen.contains(primitive.id) {
                switch primitive {
                case .brush(let brush): if let face = brush.faces.first { return (face.texture, face) }
                case .patch(let patch): return (patch.shape.texture, nil)
                case .unknown: break
                }
            }
        }
        return nil
    }

    /// Puts a texture on a face, whose placement stays.
    ///
    /// In a game whose faces have flags of their own, the texture brings its flags. Those that were set by hand stay.
    ///
    /// - Parameters:
    ///   - name: The texture's name.
    ///   - face: The face.
    ///   - changesContents: Whether the flags for what the brush is made of change too, which all its faces share.
    func put(_ name: String, on face: inout MapDocument.Face, changesContents: Bool = false) {
        let (old, new) = (textureFacts(face.texture), textureFacts(name))
        face.texture = name
        face.projection = face.projection.changingPicture(from: old.size, to: new.size)
        guard session.profile.features.contains(.faceFlags), var flags = face.flags else { return }
        let change = { (bits: Int32, old: UInt32, new: UInt32) in
            Int32(bitPattern: UInt32(bitPattern: bits) & ~old | new)
        }
        flags.surfaceFlags = change(flags.surfaceFlags, old.surfaceFlags, new.surfaceFlags)
        if changesContents { flags.contents = change(flags.contents, old.contentFlags, new.contentFlags) }
        if flags.value == old.value || flags.value == 0 { flags.value = new.value }
        face.flags = flags
    }

    /// Gives a face another's texture, placement, surface flags and settings.
    ///
    /// - Parameters:
    ///   - source: The other face.
    ///   - face: The face.
    private func copy(_ source: MapDocument.Face, to face: inout MapDocument.Face) {
        let dialect = session.document.dialect
        face.texture = source.texture
        if let plane = FacePlane(face.points, snaps: dialect.snapsPlanes) {
            face.projection = source.projection.copied(to: plane, pictureSize: textureFacts(source.texture).size)
        }
        face.settings = source.settings
        guard var flags = source.flags else {
            // The game takes them from the texture then, or from the shader if it has shaders.
            guard var flags = face.flags else { return }
            let facts = session.profile.features.contains(.faceFlags) ? textureFacts(source.texture) : TextureFacts()
            (flags.surfaceFlags, flags.value) = (Int32(bitPattern: facts.surfaceFlags), facts.value)
            face.flags = flags
            return
        }
        // What the brush is made of stays.
        flags.contents = face.flags?.contents ?? 0
        face.flags = flags
    }

    /// Changes faces and patches in one undo step, or in none when nothing changes.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - faces: The faces, or `nil` for what is selected.
    ///   - objects: The brushes and patches, or `nil` for what is selected.
    ///   - needsShapes: Whether `change` needs the walls.
    ///   - change: Changes a face. It gets the wall when `needsShapes` is `true`, and whether every face of the brush
    ///     is changed.
    ///   - patches: Changes a patch.
    func changeFaces(
        _ name: String, of faces: Set<MapFaceID>? = nil, in objects: Set<MapDocument.ObjectID>? = nil,
        needsShapes: Bool = false,
        _ change: (inout MapDocument.Face, BrushShape.Face?, _ isWhole: Bool) -> Void,
        patches: (inout MapPatch) -> Void = { _ in }
    ) {
        cancel()
        let targets = session.document.surfaces(
            objects: objects ?? (faces == nil ? session.selection : []),
            faces: faces ?? (objects == nil ? session.faces : []))
        guard !targets.isEmpty else { return }
        let dialect = session.document.dialect
        var isChanged = false
        session.beginPreview()
        session.preview { document, _ throws(MapEditError) in
            try document.updatePrimitives(Set(targets.keys)) { primitive in
                switch primitive {
                case .brush(var brush):
                    let chosen = targets[brush.id].flatMap(\.self) ?? Set(brush.faces.indices)
                    let shape = needsShapes ? BrushShape(brush, dialect: dialect) : nil
                    for index in chosen {
                        var face = brush.faces[index]
                        change(&face, shape?.faces.first { $0.index == index }, chosen.count == brush.faces.count)
                        guard face != brush.faces[index] else { continue }
                        brush.faces[index] = face
                        isChanged = true
                    }
                    primitive = .brush(brush)
                case .patch(var patch):
                    var shape = patch.shape
                    patches(&shape)
                    guard shape != patch.shape else { return }
                    patch.shape = shape
                    primitive = .patch(patch)
                    isChanged = true
                case .unknown: break
                }
            }
            return isChanged
        }
        session.endPreview(name)
    }
}
