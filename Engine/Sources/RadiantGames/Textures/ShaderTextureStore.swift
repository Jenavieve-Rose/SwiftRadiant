// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadShaderImage`, id's q3map/shaders.c, for the order in which a shader's pictures are tried
import RadiantFileSystem
import RadiantFoundation
import RadiantImages
import RadiantShaders

/// The textures of a game with shader scripts: each shader, and each image file that has none.
struct ShaderTextureStore: TextureStore {
    /// The folder the names of textures leave out.
    private static let folder = "textures/"

    /// The game's files.
    private let files: GameFiles

    /// The shaders of every script that could be read.
    private let shaders: ShaderLibrary

    /// The kinds of image file, the first one found winning.
    private let formats: [ImageFormat]

    /// The surface flag of each `surfaceparm` keyword.
    private let surfaceFlags: [String: UInt32]

    /// The content flag of each `surfaceparm` keyword.
    private let contentFlags: [String: UInt32]

    /// Whether every word of the game's shaders is known.
    private let knowsWords: Bool

    let names: [String]

    let problems: [MalformedDataError]

    /// Reads the shader scripts and finds the image files.
    ///
    /// - Parameters:
    ///   - files: The game's files.
    ///   - profile: The game's profile.
    ///   - rule: Which definition the game draws when a script has several of the same shader.
    init(files: GameFiles, profile: GameProfile, rule: ShaderLibrary.Rule) {
        let paths = files.records(under: "scripts/", endingIn: [".shader"]).map(\.path)
        let scripts = ParallelStage.mapNow(paths, isParallel: true) { path in
            Result { () throws(MalformedDataError) in
                try ShaderFile(contents: try files.contents(of: path) ?? [], file: path)
            }
        }
        shaders = ShaderLibrary(files: scripts.compactMap { try? $0.get() }, rule: rule)
        problems = scripts.compactMap { if case .failure(let error) = $0 { error } else { nil } }
        self.files = files
        formats = profile.imageFormats
        knowsWords = profile.knowsShaderWords
        surfaceFlags = Dictionary(uniqueKeysWithValues: profile.surfaceFlags.map { ($0.name, $0.bits) })
        contentFlags = Dictionary(uniqueKeysWithValues: profile.contentFlags.map { ($0.name, $0.bits) })
        let images = files.records(under: Self.folder, endingIn: formats.map { ".\($0.rawValue)" })
        let known = images.map { Self.stem(of: $0.path) } + shaders.byName.keys.filter { $0.hasPrefix(Self.folder) }
        names = Set(known).map { String($0.dropFirst(Self.folder.count)) }
    }

    func texture(named name: String) throws(MalformedDataError) -> GameTexture? {
        try modelTexture(at: Self.folder + name, named: name)
    }

    func modelTexture(at path: String, named name: String) throws(MalformedDataError) -> GameTexture? {
        // Models name their shaders with the extension of an image file, which the game drops.
        let shader = shaders.find(Self.stem(of: path))
        let pictures = (shader.map { [$0.editorImage] } ?? []) + [path] + (shader?.stages.flatMap(\.textures) ?? [])
        for picture in pictures {
            guard let (image, source) = try image(at: picture) else { continue }
            let flags = shader?.surfaceParameters.map(\.lowercasedASCII) ?? []
            let transparency = TextureTransparency(of: shader, hasAlpha: image.hasAlpha)
            return GameTexture(
                name: name, image: image, source: source,
                surfaceFlags: flags.reduce(0) { $0 | surfaceFlags[$1, default: 0] },
                contentFlags: flags.reduce(0) { $0 | contentFlags[$1, default: 0] },
                transparency: transparency,
                // A solid texture that isn't drawn is a wall's hidden side, which holds the map together.
                isHelper: transparency != .none && flags.contains("nodraw"),
                forbidsCarving: shader?.forbidsCarving ?? false)
        }
        return nil
    }

    func shaderProblems(of name: String) -> [String] {
        guard let shader = shaders.find(Self.folder + name) else { return [] }
        var problems: [(line: Int, text: String)] = []
        if knowsWords {
            let start = "\(shader.name): "
            for problem in shaders.unknown
            where problem.file == shader.file && problem.line >= shader.line && problem.message.hasPrefix(start) {
                // The reader's words, such as: unknown stage keyword 'blendfun'
                let parts = problem.message.dropFirst(start.count).split(separator: "'", maxSplits: 2)
                let word = parts.count > 1 ? "“\(parts[1])”" : ""
                problems.append((problem.line, parts[0].prefix(1).uppercased() + parts[0].dropFirst() + word))
            }
        }
        for stage in shader.stages {
            for picture in stage.textures where !hasImage(at: picture) {
                let line = stage.lines.first { $0.arguments.contains(picture) }?.line ?? stage.line
                problems.append((line, "The game has no picture “\(picture)”"))
            }
        }
        let file = shader.file.split(separator: "/").last.map(String.init) ?? shader.file
        return problems.sorted { $0.line < $1.line }.map { "\(file), line \($0.line): \($0.text)" }
    }

    /// Returns whether there is a file for a picture that a shader names, or the game makes the picture itself.
    ///
    /// - Parameter reference: The path, with or without an extension.
    /// - Returns: `true` if there is a picture; otherwise, `false`.
    private func hasImage(at reference: String) -> Bool {
        guard let first = reference.first, first != "$", first != "*" else { return true }
        let stem = Self.stem(of: GamePath.withSlashes(reference).lowercasedASCII)
        return formats.contains { files.fileExists(at: "\(stem).\($0.rawValue)") }
    }

    /// Reads the picture a shader names.
    ///
    /// Whatever extension the shader gives, each kind of file is tried in turn, as the game does.
    ///
    /// - Parameter reference: The path, with or without an extension. One that begins with `$` or `*` names a
    ///   picture the game makes.
    /// - Returns: The picture and its file's path, or `nil` when there is none.
    /// - Throws: `MalformedDataError` when the file is damaged.
    private func image(at reference: String) throws(MalformedDataError) -> (RGBAImage, String)? {
        guard let first = reference.first, first != "$", first != "*" else { return nil }
        let stem = Self.stem(of: GamePath.withSlashes(reference).lowercasedASCII)
        for format in formats {
            let path = "\(stem).\(format.rawValue)"
            guard let bytes = try files.contents(of: path) else { continue }
            switch format {
            case .ftx: return (try FTXImage(contents: bytes, file: path).image, path)
            case .tga: return (try TargaImage(contents: bytes, file: path).image, path)
            case .jpg: return (try JPEGImage(contents: bytes, file: path).image, path)
            }
        }
        return nil
    }

    /// Returns a path without the extension of an image file.
    ///
    /// Anything else after a dot is part of the name: F.A.K.K.² has a texture called `lt_edenlt.glow`.
    ///
    /// - Parameter path: The path in lower case.
    /// - Returns: The path up to the extension.
    private static func stem(of path: String) -> String {
        let hasExtension = ["ftx", "tga", "jpg", "bmp", "pcx"].contains { path.hasSuffix(".\($0)") }
        return hasExtension ? String(path.dropLast(4)) : path
    }
}
