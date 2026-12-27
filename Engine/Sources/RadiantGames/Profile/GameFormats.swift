// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFileSystem
public import RadiantShaders

/// Where a game's files are, and how its engine searches them.
///
/// ```swift
/// let base = installation.appending(path: profile.files.baseFolder)
/// ```
public struct GameFileLayout: Equatable, Sendable {
    /// The name of the folder that holds the game itself, such as `baseq3`.
    public let baseFolder: String

    /// Which archives the engine opens, and in what order.
    public let archives: ArchiveRule

    /// Files that only this game's base folder has, all of which must be found.
    ///
    /// They tell a right folder from one of another game, or from a folder whose archives are missing.
    public let signatureFiles: [String]

    /// The extensions of files that a map can have beside it under its own name, and that the game wants with it.
    public internal(set) var mapCompanions: [String] = []
}

/// The kind of compiled map a game loads.
///
/// ```swift
/// if format == BSPFormat(signature: "IBSP", version: 46) { readQuake3Map() }
/// ```
public struct BSPFormat: Hashable, Sendable {
    /// The four letters that begin the file, or an empty string when the version comes first.
    public let signature: String

    /// The version number.
    public let version: Int32
}

/// Where the names on a map's faces lead.
///
/// ```swift
/// if case .shaders = profile.textures { showShaderSearch() }
/// ```
public enum TextureSource: Equatable, Sendable {
    /// Quake's texture archives, which the compiler copies into the map.
    case wad

    /// Quake II's `.wal` files, one for each texture, with flags of their own.
    case wal

    /// Shader scripts, and image files for names without one.
    ///
    /// The rule says which definition the game draws when a script has several of the same shader.
    case shaders(ShaderLibrary.Rule)
}

/// A kind of image file a shader's texture can be.
///
/// The raw value is the file's extension.
///
/// ```swift
/// let paths = profile.imageFormats.map { "\(stem).\($0.rawValue)" }
/// ```
public enum ImageFormat: String, Hashable, Sendable {
    /// Ritual's own format.
    case ftx

    /// Targa.
    case tga

    /// JPEG.
    case jpg
}

/// A kind of model file a map can place.
///
/// ```swift
/// let showsAnimation = profile.models.contains(.tiki)
/// ```
public enum ModelFormat: Hashable, Sendable {
    /// Quake's alias models.
    case mdl

    /// Small compiled maps, which Quake uses for its ammunition boxes.
    case bsp

    /// Quake II's alias models.
    case md2

    /// Quake III's models.
    case md3

    /// Ritual's TIKI files, which name a mesh, its skins and its animations.
    case tiki
}

/// Something a game lets a mapper do beyond plain brushes and entities.
///
/// The editor shows a tool or a control only when the open game's ``GameProfile/features`` has it.
///
/// ```swift
/// patchMenu.isHidden = !profile.features.contains(.patches)
/// ```
public enum EditingFeature: CaseIterable, Hashable, Sendable {
    /// Curved surfaces.
    case patches

    /// Height-field terrain.
    case terrain

    /// Brushes left out of the visibility calculation.
    case detailBrushes

    /// Doors that hide what is behind them while shut.
    case areaPortals

    /// Surface and content flags set on each face, instead of by a shader.
    case faceFlags

    /// Surface flags turned on or off on a face, against what its shader says.
    case faceParameters

    /// The amount of light a face gives off, set on the face.
    case faceLightValue

    /// The light a face gives off and how finely it is lit, set on the face.
    case faceLighting

    /// How finely a lit face or patch is divided, set on the face.
    case faceSubdivision

    /// Scripts that run while a map is played, which its entities can start.
    ///
    /// The list of their commands has the game's ``GameID`` for a name.
    case scripts
}
