// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFileSystem
import RadiantFoundation
import RadiantGeometry
import RadiantImages
import RadiantMap
import RadiantModels

/// A model file and the skin it is shown with.
struct EntityModelKey: Hashable, Sendable {
    /// The file's path in the game, in lower case.
    let path: String

    /// The skin's number.
    let skin: Int
}

/// Reads the model files of a game, whatever their format.
struct EntityModelLoader: Sendable {
    /// What the names of models' pictures begin with, so that none is taken for a wall's texture.
    static let picturePrefix = "#model/"

    /// The game's files.
    private let files: GameFiles

    /// The formats the game's entities use.
    private let formats: Set<ModelFormat>

    /// The palette of a game whose models hold their skins, or `nil`.
    private let palette: Palette?

    /// Creates a loader.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - files: The game's files.
    init(profile: GameProfile, files: GameFiles) {
        self.files = files
        formats = profile.models
        let path = "gfx/palette.lmp"
        let bytes = profile.models.contains(.mdl) ? (try? files.contents(of: path)) ?? nil : nil
        palette = bytes.flatMap { try? Palette(contents: $0, file: path) }
    }

    /// Returns the path of a model that a map or a description names, or `nil` when the game can't show it.
    ///
    /// A name that begins with `*` is a brush model, and a sprite has no triangles.
    ///
    /// - Parameter name: The name.
    /// - Returns: The path in lower case.
    func path(of name: String) -> String? {
        let path = GamePath.withSlashes(name).lowercasedASCII
        guard let format = Self.format(of: path), formats.contains(format) else { return nil }
        // F.A.K.K.²'s names leave the folder out.
        return format == .tiki && !path.hasPrefix("models/") ? "models/" + path : path
    }

    /// Returns how much an entity enlarges its model.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The factor, which is 1 in games where entities can't.
    func scale(of entity: MapDocument.Entity) -> Double {
        guard formats.contains(.tiki), let scale = entity.value(forKey: "scale").flatMap({ Double($0) }) else {
            return 1
        }
        return scale.isFinite && scale > 0 ? scale : 1
    }

    /// Reads a model.
    ///
    /// - Parameter key: The file and the skin.
    /// - Returns: The triangles, and the pictures they need that aren't textures of the game, or `nil` when the file
    ///   isn't there.
    /// - Throws: ``MalformedDataError`` when the file is damaged.
    func model(
        _ key: EntityModelKey
    ) throws(MalformedDataError) -> (mesh: ModelMesh, pictures: [String: RGBAImage])? {
        guard let still = try still(key) else { return nil }
        var pictures: [String: RGBAImage] = [:]
        var surfaces: [ModelMesh.Surface] = []
        for (index, surface) in still.surfaces.enumerated() where !surface.indices.isEmpty {
            var texture: String?
            switch surface.skin {
            case .none: break
            case .file(let name):
                texture = Self.picturePrefix + GamePath.withSlashes(name).lowercasedASCII
            case .indexed(let width, let height, let pixels):
                guard let palette else { break }
                let name = "\(Self.picturePrefix)\(key.path)#\(key.skin).\(index)"
                pictures[name] = IndexedImage(width: width, height: height, pixels: pixels).colored(with: palette)
                texture = name
            }
            let vertices = surface.vertices.map { vertex in
                ModelMesh.Vertex(
                    position: SIMD3<Double>(vertex.position), normal: SIMD3<Double>(vertex.normal),
                    place: SIMD2<Double>(vertex.textureCoordinate))
            }
            surfaces.append(ModelMesh.Surface(texture: texture, vertices: vertices, indices: surface.indices))
        }
        return (ModelMesh(surfaces: surfaces), pictures)
    }

    /// Reads a model in its first pose.
    ///
    /// - Parameter key: The file and the skin.
    /// - Returns: The model, or `nil` when the file isn't there.
    /// - Throws: ``MalformedDataError`` when the file is damaged.
    private func still(_ key: EntityModelKey) throws(MalformedDataError) -> StillModel? {
        guard let bytes = try files.contents(of: key.path) else { return nil }
        switch Self.format(of: key.path) {
        case .mdl: return try StillModel(mdl: bytes, file: key.path, skin: key.skin)
        case .bsp: return try StillModel(brushModel: bytes, file: key.path)
        case .md2: return try StillModel(md2: bytes, file: key.path, skin: key.skin)
        case .md3: return try StillModel(md3: bytes, file: key.path)
        case .tiki:
            var messages: [String] = []
            let reader = { (path: String) in (try? files.contents(of: path)) ?? nil }
            guard let model = TikiModel(named: key.path, reader: reader, log: { messages.append($0) }) else {
                throw MalformedDataError(file: key.path, offset: 0, reason: messages.joined(separator: "; "))
            }
            return try StillModel(tiki: model)
        case nil: return nil
        }
    }

    /// Returns the format of a model file.
    ///
    /// - Parameter path: The path in lower case.
    /// - Returns: The format, or `nil` for a file that isn't a model.
    private static func format(of path: String) -> ModelFormat? {
        guard !path.hasPrefix("*"), let ending = path.split(separator: ".").last else { return nil }
        switch ending {
        case "mdl": return .mdl
        case "bsp": return .bsp
        case "md2": return .md2
        case "md3": return .md3
        case "tik": return .tiki
        default: return nil
        }
    }
}
