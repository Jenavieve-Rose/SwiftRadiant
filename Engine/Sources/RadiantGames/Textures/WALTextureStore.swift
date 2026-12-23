// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFileSystem
import RadiantFoundation
import RadiantImages

/// Quake II's textures: one `.wal` file each, all in one palette.
struct WALTextureStore: TextureStore {
    /// The folder the names of textures leave out.
    private static let folder = "textures/"

    /// The game's files.
    private let files: GameFiles

    /// The game's palette.
    private let palette: Palette

    let names: [String]

    let problems: [MalformedDataError] = []

    /// Finds the textures.
    ///
    /// - Parameter files: The game's files.
    /// - Throws: `MalformedDataError` when the palette is missing or damaged.
    init(files: GameFiles) throws(MalformedDataError) {
        let path = "pics/colormap.pcx"
        guard let bytes = try files.contents(of: path) else {
            throw MalformedDataError(file: path, offset: 0, reason: "the game's palette is missing")
        }
        palette = try PCXImage(contents: bytes, file: path).palette
        self.files = files
        names = files.records(under: Self.folder, endingIn: [".wal"]).map {
            String($0.path.dropFirst(Self.folder.count).dropLast(4))
        }
    }

    func texture(named name: String) throws(MalformedDataError) -> GameTexture? {
        let path = "\(Self.folder)\(name).wal"
        guard let bytes = try files.contents(of: path) else { return nil }
        let texture = try WALTexture(contents: bytes, file: path)
        let isHelper = TextureTransparency.isHelper(name)
        return GameTexture(
            name: name, image: texture.levels[0].colored(with: palette), source: path,
            surfaceFlags: texture.surfaceFlags, contentFlags: texture.contentFlags,
            transparency: isHelper ? TextureTransparency.faint : .none, isHelper: isHelper, value: texture.value)
    }

    func modelTexture(at path: String, named name: String) throws(MalformedDataError) -> GameTexture? {
        guard path.hasSuffix(".pcx"), let bytes = try files.contents(of: path) else { return nil }
        let picture = try PCXImage(contents: bytes, file: path)
        // The game draws every skin in its own palette, whatever the file says.
        return GameTexture(name: name, image: picture.image.colored(with: palette), source: path)
    }
}
