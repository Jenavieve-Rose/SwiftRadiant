// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import QuartzCore
import RadiantEditor
import RadiantFileSystem
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer

/// Keeps what is on the GPU in step with an open map.
///
/// ``follow(files:addOn:)`` runs as long as the window is open. It works the map's shapes out away from the main actor,
/// hands the renderer what changed, and then loads the textures that are new.
@MainActor
@Observable
final class MapScene {
    /// How far the textures are.
    struct Progress: Equatable {
        /// The number that are ready.
        var done = 0

        /// The number that are needed.
        var total = 0
    }

    /// The map.
    let session: EditorSession

    /// How far loading is, or `nil` when everything is there.
    private(set) var progress: Progress?

    /// Why the map can't be drawn, or `nil`.
    private(set) var problem: String?

    /// A Boolean value that indicates whether the shapes are there.
    private(set) var hasShapes = false

    /// How the game's entities look, or `nil` until that is known.
    private(set) var looks: EntityLooks?

    /// The box around what is selected, or an empty one.
    private(set) var selectionBox = MapBox.empty

    /// The map's shapes.
    @ObservationIgnored private(set) var shapes = MapShapes()

    /// The layer frames are drawn into.
    @ObservationIgnored let layer = CAMetalLayer()

    /// Called when there is something new to draw.
    @ObservationIgnored var onChange: () -> Void = {}

    /// Where the renderer draws.
    @ObservationIgnored private let surface: LayerSurface

    /// What draws.
    @ObservationIgnored let renderer: ViewportRenderer

    /// What turns shapes into triangles.
    @ObservationIgnored private let builder: SceneBuilder

    /// Each object's place in the renderer's states.
    @ObservationIgnored private var slots: [MapDocument.ObjectID: Int] = [:]

    /// The colours of the entities that have one.
    @ObservationIgnored private var colors: [MapDocument.ObjectID: SIMD3<Float>] = [:]

    /// The objects in hidden layers.
    @ObservationIgnored private(set) var hidden: Set<MapDocument.ObjectID> = []

    /// The objects in locked layers.
    @ObservationIgnored private(set) var locked: Set<MapDocument.ObjectID> = []

    /// The textures that only help to build, by their names in lower case.
    @ObservationIgnored private var helperTextures: Set<String> = []

    /// The objects with nothing but such textures.
    @ObservationIgnored private(set) var helpers: Set<MapDocument.ObjectID> = []

    /// The game's textures, once they are found.
    @ObservationIgnored private(set) var assets: GameAssets?

    /// The number of textures the scene has named.
    @ObservationIgnored private var textureCount = 0

    /// Sets the drawing of a map up.
    ///
    /// - Parameter session: The map.
    /// - Throws: ``RendererError`` when this Mac can't draw it.
    init(session: EditorSession) throws(RendererError) {
        self.session = session
        let device = try ViewportRenderer.makeDevice()
        surface = LayerSurface(layer: layer, device: device)
        renderer = try ViewportRenderer(device: device, surface: surface)
        let profile = session.profile
        builder = SceneBuilder { face in
            face.flags.map { profile.opacity(ofSurfaceFlags: UInt32(bitPattern: $0.surfaceFlags)) } ?? 1
        }
    }

    /// How long the latest frames took.
    var times: FrameTimes { renderer.times }

    /// Starts measuring frames anew.
    func resetTimes() { renderer.resetTimes() }

    /// Follows the map until the task is cancelled.
    ///
    /// Brushes appear first. The entities' models take a little longer, and stand in for plain boxes when they come.
    ///
    /// - Parameters:
    ///   - files: The game's files.
    ///   - addOn: The mission pack or mod.
    func follow(files: GameFiles, addOn: AddOn?) async {
        progress = Progress()
        let profile = session.profile
        async let assets = GameAssets(profile: profile, files: files)
        async let firstLooks = GameAssets.looks(
            profile: profile, addOn: addOn, files: files, document: session.document)
        let documents = Observations { [session] in session.document }
        for await document in documents {
            self.assets = await assets
            await load(await show(document), from: await assets)
            var newer = looks
            if newer == nil { newer = await firstLooks }
            let isFirst = looks == nil && newer != nil
            if await newer?.loadModels(of: document) == true || isFirst {
                looks = newer
                await load(await show(document), from: await assets)
            }
            progress = nil
        }
    }

    /// Follows the selection until the task is cancelled.
    func followSelection() async {
        for await _ in Observations({ [session] in session.selection }) { updateStates() }
    }

    /// Brings the shapes and the renderer to a version of the map.
    ///
    /// - Parameter document: The version.
    /// - Returns: The textures that weren't there before.
    private func show(_ document: MapDocument) async -> [String] {
        var shapes = shapes
        let change = await shapes.update(to: document) { [looks] in looks?.look(of: $0) ?? EntityLooks.plainLook(of: $0)
        }
        let update = await builder.update(shapes, change: change)
        colors = await GameAssets.colors(of: document, looks: looks)
        self.shapes = shapes
        let layers = document.layers
        hidden = layers.filter(\.isHidden).reduce(into: []) { $0.formUnion(document.members(of: $1.id)) }
        locked = layers.filter(\.isLocked).reduce(into: []) { $0.formUnion(document.members(of: $1.id)) }
        renderer.apply(update)
        slots = update.slots
        findHelpers()
        updateStates()
        hasShapes = true
        return update.newTextures
    }

    /// Finds the objects with nothing but textures that only help to build.
    private func findHelpers() {
        helpers = []
        guard !helperTextures.isEmpty else { return }
        for shape in shapes.shapes.values where !shape.faces.isEmpty {
            if shape.faces.allSatisfy({ helperTextures.contains($0.texture.lowercased()) }) { helpers.insert(shape.id) }
        }
    }

    /// Tells the renderer what is selected, hidden and locked.
    private func updateStates() {
        let selection = session.selection
        let box = box(of: selection)
        if selectionBox != box { selectionBox = box }
        var states = renderer.states
        for (id, slot) in slots {
            var flags: ObjectState.Flags = []
            if hidden.contains(id) { flags.insert(.hidden) }
            if locked.contains(id) { flags.insert(.locked) }
            let owner = shapes[id]?.owner ?? id
            if selection.contains(id) || selection.contains(owner) { flags.insert(.selected) }
            states[slot] = ObjectState(flags: flags, color: colors[owner])
        }
        renderer.states = states
        onChange()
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

    /// Loads textures and shows them as they arrive.
    ///
    /// - Parameters:
    ///   - names: The names, in the order the scene named them.
    ///   - assets: The game's textures.
    private func load(_ names: [String], from assets: GameAssets) async {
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
                    guard let texture = found ?? looks?.picture(named: names[start + index]) else { continue }
                    show(texture, at: first + start + index, kinds: &kinds)
                }
                progress?.done += textures.count
                onChange()
            }
        }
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

    /// Draws a frame.
    ///
    /// - Parameters:
    ///   - state: The views.
    ///   - size: The window's size in points.
    ///   - pixelsPerPoint: The screen's pixels in a point.
    ///   - drawable: What to draw into.
    /// - Returns: `false` if the frame should be asked for again.
    func draw(
        _ state: ViewState, size: CGSize, pixelsPerPoint: Double, into drawable: any CAMetalDrawable
    ) -> Bool {
        guard problem == nil else { return true }
        do {
            try renderer.resize(to: SIMD2(drawable.texture.width, drawable.texture.height))
            surface.offer(drawable)
            return try renderer.draw(
                state.descriptions(in: size), theme: .standard, pixelsPerPoint: pixelsPerPoint)
        } catch {
            problem = error.description
            return true
        }
    }
}
