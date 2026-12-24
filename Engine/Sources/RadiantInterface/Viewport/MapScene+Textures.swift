// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer

extension MapScene {
    /// Puts a texture on what is selected, and chooses it for new brushes.
    ///
    /// One that has to be read first is dropped when another was chosen, or something else was selected, meanwhile.
    ///
    /// - Parameter name: The texture's name.
    func apply(texture name: String) async {
        lastTextureChoice += 1
        let choice = lastTextureChoice
        // The size and the flags of a texture that the map doesn't have yet aren't known.
        if textureFacts[name] == nil {
            let (faces, objects) = (session.faces, session.selection)
            if let texture = await assets?.textures([name]).first.flatMap(\.self) { learn(texture) }
            guard choice == lastTextureChoice, session.faces == faces, session.selection == objects else { return }
        }
        tools.applyTexture(name)
    }

    /// Notes what a texture brings to a face.
    ///
    /// - Parameter texture: The texture.
    private func learn(_ texture: GameTexture) {
        textureFacts[texture.name] = TextureFacts(
            size: [Double(texture.width), Double(texture.height)], surfaceFlags: texture.surfaceFlags,
            contentFlags: texture.contentFlags, value: texture.value,
            forbidsCarving: texture.forbidsCarving)
    }

    /// Finds the objects that only have textures such as clip and trigger.
    ///
    /// - Parameter changed: The objects to look at, or `nil` for all.
    func findHelpers(among changed: [MapDocument.ObjectID]? = nil) {
        if let changed { helpers.subtract(changed) } else { helpers = [] }
        guard !helperTextures.isEmpty else { return }
        // Most faces share a few names, and a name in small letters takes longer to make than to look up.
        var known: [String: Bool] = [:]
        let isHelper = { [helperTextures] (name: String) -> Bool in
            if let answer = known[name] { return answer }
            let answer = helperTextures.contains(name.lowercased())
            known[name] = answer
            return answer
        }
        for shape in changed.map({ $0.compactMap { shapes[$0] } }) ?? Array(shapes.shapes.values) {
            let faces = shape.faces
            if !faces.isEmpty, faces.allSatisfy({ isHelper($0.texture) }) { helpers.insert(shape.id) }
        }
    }

    /// Loads textures and shows them as they arrive.
    ///
    /// - Parameters:
    ///   - names: The names, in the order the scene named them.
    ///   - assets: The game's textures.
    func load(_ names: [String], from assets: GameAssets) async {
        guard !names.isEmpty else { return }
        let first = textureCount
        textureCount += names.count
        progress = Progress(total: names.count)
        var kinds: [String: MaterialKind] = [:]
        await withTaskGroup { group in
            for start in stride(from: 0, to: names.count, by: 16) {
                let part = Array(names[start..<min(names.count, start + 16)])
                group.addTask { (start, await assets.textures(part)) }
            }
            for await (start, textures) in group {
                for (index, found) in textures.enumerated() {
                    let name = names[start + index]
                    guard let texture = found ?? looks?.picture(named: name) else {
                        if assets.library?.hasTexture(named: name) == false {
                            missingTextures.insert(name.lowercased())
                        }
                        continue
                    }
                    show(texture, at: first + start + index, kinds: &kinds)
                }
                progress?.done += textures.count
                onChange()
            }
        }
        let problems = await assets.shaderProblems(of: names)
        if !problems.isEmpty { shaderProblems.merge(problems) { _, new in new } }
        renderer.apply(await builder.setKinds(kinds))
        helperTextures.formUnion(kinds.filter { $0.value == .helper }.keys)
        findHelpers()
        onChange()
    }

    /// Hands a texture to the renderer.
    ///
    /// - Parameters:
    ///   - texture: The texture.
    ///   - position: Its position among the scene's textures.
    ///   - kinds: Gets how it lets see through it.
    private func show(_ texture: GameTexture, at position: Int, kinds: inout [String: MaterialKind]) {
        learn(texture)
        var opacity: Float = 1
        switch texture.transparency {
        case .none: break
        case .holes: kinds[texture.name] = .cutOut
        case .blended(let amount):
            kinds[texture.name] = texture.isHelper ? .helper : .blended
            opacity = amount
        }
        do {
            try renderer.setTexture(texture.image, at: position, name: texture.name, opacity: opacity)
        } catch {
            problem = error.description
        }
    }
}
