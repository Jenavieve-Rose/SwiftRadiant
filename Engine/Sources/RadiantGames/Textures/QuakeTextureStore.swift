// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFileSystem
import RadiantFoundation
import RadiantImages

/// Quake's textures: those in the WADs, then those that only compiled maps still hold.
///
/// The 1996 game shipped no WADs for `id1`, but each map carries a full copy of every texture it uses. Of several
/// WADs or maps with one name, the first in the order of their paths wins.
struct QuakeTextureStore: TextureStore {
    /// The status bar's font, which `gfx.wad` marks as a texture though it is bare pixels.
    private static let font = "conchars"

    /// Where a texture is.
    private enum Location {
        /// In a WAD, by the WAD's position in ``QuakeTextureStore/archives``.
        case wad(Int, WADArchive.Lump)

        /// In a map, read already.
        case map(QuakeTexture, path: String)
    }

    /// The WADs, with their paths in the game.
    private var archives: [(path: String, archive: WADArchive)] = []

    /// Where each texture is, by its name in lower case.
    private var locations: [String: Location] = [:]

    /// The game's palette.
    private let palette: Palette

    private(set) var problems: [MalformedDataError] = []

    var names: [String] { Array(locations.keys) }

    /// Finds the textures.
    ///
    /// - Parameter files: The game's files.
    /// - Throws: `MalformedDataError` when the palette is missing or damaged.
    init(files: GameFiles) throws(MalformedDataError) {
        let path = "gfx/palette.lmp"
        guard let bytes = try files.contents(of: path) else {
            throw MalformedDataError(file: path, offset: 0, reason: "the game's palette is missing")
        }
        palette = try Palette(contents: bytes, file: path)
        addArchives(of: files)
        addMaps(of: files)
    }

    /// Adds the textures of every WAD.
    ///
    /// - Parameter files: The game's files.
    private mutating func addArchives(of files: GameFiles) {
        let paths = files.records(endingIn: [".wad"]).map(\.path)
        let opened = ParallelStage.mapNow(paths, isParallel: true) { path in
            Result { () throws(MalformedDataError) in
                try WADArchive(contents: try files.contents(of: path) ?? [], file: path)
            }
        }
        for (path, result) in zip(paths, opened) {
            switch result {
            case .failure(let error): problems.append(error)
            case .success(let archive):
                for lump in archive.lumps where lump.kind == .texture {
                    let name = lump.name.lowercasedASCII
                    if name == Self.font || locations[name] != nil { continue }
                    locations[name] = .wad(archives.count, lump)
                }
                archives.append((path, archive))
            }
        }
    }

    /// Adds the textures that only maps have.
    ///
    /// - Parameter files: The game's files.
    private mutating func addMaps(of files: GameFiles) {
        let paths = files.records(under: "maps/", endingIn: [".bsp"]).map(\.path)
        let read = ParallelStage.mapNow(paths, isParallel: true) { path in
            Result { () throws(MalformedDataError) in
                try QuakeTexture.textures(inMap: try files.contents(of: path) ?? [], file: path)
            }
        }
        for (path, result) in zip(paths, read) {
            switch result {
            case .failure(let error): problems.append(error)
            case .success(let textures):
                for texture in textures where locations[texture.name.lowercasedASCII] == nil {
                    locations[texture.name.lowercasedASCII] = .map(texture, path: path)
                }
            }
        }
    }

    func texture(named name: String) throws(MalformedDataError) -> GameTexture? {
        let (texture, source): (QuakeTexture, String)
        switch locations[name] {
        case nil: return nil
        case .map(let found, let path): (texture, source) = (found, path)
        case .wad(let index, let lump):
            let (path, archive) = archives[index]
            texture = try QuakeTexture(contents: archive.contents(of: lump), file: "\(path), \(lump.name)")
            source = path
        }
        let transparentIndex = texture.isCutOut ? QuakeTexture.transparentIndex : nil
        let image = texture.levels[0].colored(with: palette, transparentIndex: transparentIndex)
        return GameTexture(
            name: name, image: image, source: source,
            transparency: TextureTransparency(ofName: name, hasAlpha: transparentIndex != nil),
            isHelper: TextureTransparency.isHelper(name))
    }
}
