// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFileSystem
public import RadiantFoundation
public import RadiantImages

/// A texture as a map's face names it, ready to show.
///
/// ```swift
/// if let texture = try library.texture(named: "e1u1/floor1_3") { show(texture.image) }
/// ```
public struct GameTexture: Equatable, Sendable {
    /// The name a face uses, in lower case.
    public let name: String

    /// The picture, whose size is also the one texture coordinates count in.
    public let image: RGBAImage

    /// The game file the picture came from.
    public let source: String

    /// The surface flags the texture or its shader gives a face.
    public var surfaceFlags: UInt32 = 0

    /// The content flags the texture or its shader gives a brush.
    public var contentFlags: UInt32 = 0

    /// How an editor lets see through it.
    public var transparency = TextureTransparency.none

    /// Whether it only helps to build, as on triggers and clip brushes: the game never draws it.
    public var isHelper = false

    /// Whether it asks an editor never to cut brushes with it, as fog and water do.
    public var forbidsCarving = false

    /// The amount of light the texture says a face gives off, in games that keep it there.
    public var value: Int32 = 0

    /// The picture's width in pixels.
    public var width: Int { image.width }

    /// The picture's height in pixels.
    public var height: Int { image.height }
}

/// Every texture of an open game, by the names that maps use.
///
/// Where a name leads differs from game to game: into a WAD or a map, to a `.wal` file, or through a shader script
/// to an image. The profile says which, and nothing outside this type has to know. Opening the library only finds the
/// textures; a picture is decoded each time it is asked for, so callers keep the ones they show. Any number of tasks
/// may ask at once.
///
/// ```swift
/// let library = try TextureLibrary(profile: profile, files: files)
/// for name in library.names { try library.texture(named: name) }
/// ```
public struct TextureLibrary: Sendable {
    /// The names that maps can use, in lower case and in the order of their bytes.
    public let names: [String]

    /// What was wrong with each file that had to be left out.
    public let problems: [MalformedDataError]

    /// Where this game's textures are.
    private let store: any TextureStore

    /// Finds a game's textures.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - files: The game's files.
    /// - Throws: ``MalformedDataError`` when the game's palette is missing or damaged. Any other damaged file is
    ///   left out and named in ``problems``.
    public init(profile: GameProfile, files: GameFiles) throws(MalformedDataError) {
        switch profile.textures {
        case .wad: store = try QuakeTextureStore(files: files)
        case .wal: store = try WALTextureStore(files: files)
        case .shaders(let rule): store = ShaderTextureStore(files: files, profile: profile, rule: rule)
        }
        names = store.names.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        problems = store.problems
    }

    /// Returns `true` if the game knows a texture of a name; otherwise, `false`.
    ///
    /// It can have no picture, as a shader for the sky or for a place that nothing is drawn in has none.
    ///
    /// - Parameter name: The name as a face gives it, in any case and with either kind of slash.
    /// - Returns: `true` if a map can use it.
    /// - Complexity: O(log *n*) for the game's *n* textures, unless none of them has the name.
    public func hasTexture(named name: String) -> Bool {
        let small = GamePath.withSlashes(name).lowercasedASCII
        var (low, high) = (0, names.count)
        while low < high {
            let middle = (low + high) / 2
            if names[middle].utf8.lexicographicallyPrecedes(small.utf8) { low = middle + 1 } else { high = middle }
        }
        if low < names.count, names[low] == small { return true }
        return (try? texture(named: small)) != nil
    }

    /// Returns a texture.
    ///
    /// The pictures of entities' models are found too, by the names that ``ModelMesh/Surface/texture`` gives, unless the
    /// model brings its own (``EntityLooks/picture(named:)``).
    ///
    /// - Parameter name: The name as a face gives it, in any case and with either kind of slash.
    /// - Returns: The texture, or `nil` when the game has none of that name, or only a shader without a picture.
    /// - Throws: ``MalformedDataError`` when the file that holds it is damaged.
    public func texture(named name: String) throws(MalformedDataError) -> GameTexture? {
        let name = GamePath.withSlashes(name).lowercasedASCII
        guard name.hasPrefix(EntityModelLoader.picturePrefix) else { return try store.texture(named: name) }
        return try store.modelTexture(at: String(name.dropFirst(EntityModelLoader.picturePrefix.count)), named: name)
    }

    /// Returns what is wrong in the shader of a texture.
    ///
    /// - Parameter name: The name as a face gives it, in any case and with either kind of slash.
    /// - Returns: A line for each problem, with the file and the number of the line; none for a texture without a
    ///   shader.
    public func shaderProblems(of name: String) -> [String] {
        store.shaderProblems(of: GamePath.withSlashes(name).lowercasedASCII)
    }
}

/// A type that knows where one kind of game keeps its textures.
protocol TextureStore: Sendable {
    /// The names that maps can use, in lower case and any order.
    var names: [String] { get }

    /// What was wrong with each file that had to be left out.
    var problems: [MalformedDataError] { get }

    /// Returns a texture.
    ///
    /// - Parameter name: The name in lower case with forward slashes.
    /// - Returns: The texture, or `nil` when there is none.
    /// - Throws: `MalformedDataError` when the file that holds it is damaged.
    func texture(named name: String) throws(MalformedDataError) -> GameTexture?

    /// Returns the picture of a model.
    ///
    /// - Parameters:
    ///   - path: The path of the picture or its shader, in lower case with forward slashes.
    ///   - name: The name to give the texture.
    /// - Returns: The texture, or `nil` when there is none.
    /// - Throws: `MalformedDataError` when the file that holds it is damaged.
    func modelTexture(at path: String, named name: String) throws(MalformedDataError) -> GameTexture?

    /// Returns what is wrong in the shader of a texture.
    ///
    /// - Parameter name: The name in lower case with forward slashes.
    /// - Returns: A line for each problem.
    func shaderProblems(of name: String) -> [String]
}

extension TextureStore {
    /// Returns `nil`, for a game whose models hold their pictures.
    func modelTexture(at path: String, named name: String) throws(MalformedDataError) -> GameTexture? { nil }

    /// Returns nothing, for a game without shaders.
    func shaderProblems(of name: String) -> [String] { [] }
}
