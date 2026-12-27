// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import QuartzCore
import RadiantEditor
import RadiantEntities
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

    /// The tools that change the map.
    let tools: EditorTools

    /// How far loading is, or `nil` when everything is there.
    var progress: Progress?

    /// Why the map can't be drawn, or `nil`.
    var problem: String?

    /// A Boolean value that indicates whether the shapes are there.
    private(set) var hasShapes = false

    /// How the game's entities look, or `nil` until that is known.
    private(set) var looks: EntityLooks? { didSet { looksNumber += 1 } }

    /// How often ``looks`` changed.
    private(set) var looksNumber = 0

    /// What is wrong in the map.
    let issues = IssueList()

    /// The textures of the map that the game doesn't have, in small letters.
    var missingTextures: Set<String> = []

    /// What is wrong in the shaders of the map's textures, by the texture's name in small letters.
    var shaderProblems: [String: [String]] = [:]

    /// A number that is another one when the game's scripts may have changed.
    var scriptRevision = 0

    /// The leak that the last compile found, or `nil`.
    var leak: LeakTrail?

    /// The position of the leak's point that the viewer was put at last, or `nil`.
    var leakPoint: Int?

    /// The outlines of the portals of the last compile.
    var portals: [[MapPoint]] = []

    /// Whether the views show the portals.
    var showsPortals = false

    /// The box around what is selected, or an empty one.
    private(set) var selectionBox = MapBox.empty

    /// Whether something with sides to pull is selected, and not only entities of a fixed size.
    private(set) var canResize = false

    /// Called with a version of the map once it is ready to be drawn.
    @ObservationIgnored var onShown: (Int) -> Void = { _ in }

    /// The version of the map that ``shapes`` are of.
    @ObservationIgnored private(set) var shownVersion = 0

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
    @ObservationIgnored let builder: SceneBuilder

    /// Each object's place in the renderer's states.
    @ObservationIgnored private var slots: [MapDocument.ObjectID: Int] = [:]

    /// The selection that the objects' states were worked out for.
    @ObservationIgnored private var statesSelection: Set<MapDocument.ObjectID>?

    /// How the map's entities look.
    @ObservationIgnored private var memory = EntityMemory()

    /// The entities whose keys changed in the version that was shown last.
    @ObservationIgnored private var changedEntities: [MapDocument.Entity] = []

    /// The objects in hidden layers.
    var hidden: Set<MapDocument.ObjectID> {
        session.hiddenObjects.isEmpty ? hiddenByLayer : hiddenByLayer.union(session.hiddenObjects)
    }

    /// The objects in hidden layers.
    @ObservationIgnored private var hiddenByLayer: Set<MapDocument.ObjectID> = []

    /// The objects in locked layers.
    @ObservationIgnored private(set) var locked: Set<MapDocument.ObjectID> = []

    /// What each texture that was read brings to a face, by its name in small letters.
    var textureFacts: [String: TextureFacts] = [:]

    /// The textures that only help to build, by their names in lower case.
    @ObservationIgnored var helperTextures: Set<String> = []

    /// The objects with nothing but such textures.
    @ObservationIgnored var helpers: Set<MapDocument.ObjectID> = []

    /// The game's textures, once they are found.
    private(set) var assets: GameAssets?

    /// What the browser lists, once it is found.
    private(set) var catalogs: [BrowserTab: BrowserCatalog] = [:]

    /// The kinds of entities that are made of brushes.
    private(set) var brushClasses: [EntityClass] = []

    /// The small pictures of textures for the browser.
    @ObservationIgnored let thumbnails = ThumbnailMemory<TextureThumbnail>()

    /// The small pictures of entities and models.
    @ObservationIgnored let itemThumbnails = ThumbnailMemory<ItemThumbnail>()

    /// The number of textures the scene has named.
    @ObservationIgnored var textureCount = 0

    /// The number of the last texture that was chosen in the browser.
    @ObservationIgnored var lastTextureChoice = 0

    /// Sets the drawing of a map up.
    ///
    /// - Parameter session: The map.
    /// - Throws: ``RendererError`` when this Mac can't draw it.
    init(session: EditorSession) throws(RendererError) {
        self.session = session
        tools = EditorTools(session: session)
        let device = try ViewportRenderer.makeDevice()
        surface = LayerSurface(layer: layer, device: device)
        renderer = try ViewportRenderer(device: device, surface: surface)
        let profile = session.profile
        builder = SceneBuilder { face in
            face.flags.map { profile.opacity(ofSurfaceFlags: UInt32(bitPattern: $0.surfaceFlags)) } ?? 1
        }
        tools.textureFacts = { [weak self] name in
            self?.textureFacts[name.lowercased().replacing("\\", with: "/")] ?? TextureFacts()
        }
    }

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
        async let sounds = Self.sounds(of: profile, in: files)
        async let firstLooks = GameAssets.looks(
            profile: profile, addOn: addOn, files: files, document: session.document)
        let versions = Observations { [session] in (number: session.version, document: session.document) }
        for await (number, document) in versions {
            defer {
                shownVersion = number
                onShown(number)
            }
            if self.assets == nil {
                let assets = await assets
                self.assets = assets
                catalogs[.textures] = BrowserCatalog(files: assets.library?.names ?? [])
                catalogs[.sounds] = await sounds
            }
            await load(await show(document), from: await assets)
            var newer = looks
            if newer == nil { newer = await firstLooks }
            let isFirst = looks == nil && newer != nil
            let hasNewModels = changedEntities.isEmpty ? false : await newer?.loadModels(of: changedEntities) == true
            if hasNewModels || isFirst {
                looks = newer
                if isFirst, let newer { await list(newer) }
                memory = EntityMemory()
                await load(await show(document), from: await assets)
            }
            progress = nil
        }
    }

    /// Lists the game's entities and models for the browser.
    ///
    /// - Parameter looks: How the game's entities look.
    private func list(_ looks: EntityLooks) async {
        let classes = looks.catalog.classes.filter { $0.name.lowercased() != "worldspawn" }
        brushClasses = classes.filter { $0.shape == .brush }
        catalogs[.entities] = BrowserCatalog(
            entities: classes.map(\.name),
            help: Dictionary(classes.map { ($0.name, $0.help) }, uniquingKeysWith: { first, _ in first }))
        let models = await looks.modelNames()
        if !models.isEmpty { catalogs[.models] = BrowserCatalog(entities: models) }
    }

    /// Follows the selection until the task is cancelled.
    func followSelection() async {
        let choices = Observations { [session] in
            (session.settledSelection, session.settledFaces, session.hiddenObjects)
        }
        for await _ in choices {
            updateStates()
            markFaces()
            markLinks()
        }
    }

    /// Looks up the entities whose keys changed, away from the main actor.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - looks: How the game's entities look, or `nil` before that is known.
    ///   - memory: What is known already.
    /// - Returns: All that is known now, and the entities that changed.
    @concurrent
    private nonisolated static func learn(
        _ document: MapDocument, looks: EntityLooks?, memory: EntityMemory
    ) async -> (EntityMemory, [MapDocument.Entity]) {
        var memory = memory
        let changed = memory.unknown(in: document)
        memory.learn(changed, from: looks)
        return (memory, changed)
    }

    /// Brings the shapes and the renderer to a version of the map.
    ///
    /// - Parameter document: The version.
    /// - Returns: The textures that weren't there before.
    private func show(_ document: MapDocument) async -> [String] {
        var shapes = shapes
        (memory, changedEntities) = await Self.learn(document, looks: looks, memory: memory)
        let change = await shapes.update(to: document) { [memory] in memory.look(of: $0) }
        let update = await builder.update(shapes, change: change)
        self.shapes = shapes
        let isSameMap = hasShapes && changedEntities.isEmpty && !change.hasOtherObjects
        if !isSameMap {
            let layers = document.layers
            hiddenByLayer = layers.filter(\.isHidden).reduce(into: []) { $0.formUnion(document.members(of: $1.id)) }
            locked = layers.filter(\.isLocked).reduce(into: []) { $0.formUnion(document.members(of: $1.id)) }
        }
        renderer.apply(update)
        slots = update.slots
        findHelpers(among: isSameMap ? change.changed : nil)
        // In a drag only places change. Then every object still has its state, unless the selection changed.
        if isSameMap, statesSelection == session.selection {
            refreshSelection()
            onChange()
        } else {
            updateStates()
        }
        markFaces()
        markLinks()
        hasShapes = true
        return update.newTextures
    }

    /// Tells the renderer what is selected, hidden and locked.
    private func updateStates() {
        let (selection, hidden) = (session.selection, hidden)
        refreshSelection()
        var states = renderer.states
        for (id, slot) in slots {
            var flags: ObjectState.Flags = []
            if hidden.contains(id) { flags.insert(.hidden) }
            if locked.contains(id) { flags.insert(.locked) }
            let owner = shapes[id]?.owner ?? id
            if selection.contains(id) || selection.contains(owner) { flags.insert(.selected) }
            states[slot] = ObjectState(flags: flags, color: memory.color(of: owner))
        }
        renderer.states = states
        statesSelection = selection
        onChange()
    }

    /// Works out the selection's box and whether it has sides to pull.
    func refreshSelection() {
        let selection = session.selection
        let box = box(of: selection)
        if selectionBox != box { selectionBox = box }
        let canResize = shapes.shapes.values.contains { shape in
            guard selection.contains(shape.id) || selection.contains(shape.owner) else { return false }
            if case .entity = shape.outline { return false }
            return true
        }
        if self.canResize != canResize { self.canResize = canResize }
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
            var views = state.descriptions(in: size)
            let step = floorGridStep(state)
            for index in views.indices { views[index].floorGridStep = step }
            return try renderer.draw(views, theme: .standard, pixelsPerPoint: pixelsPerPoint)
        } catch {
            problem = error.description
            return true
        }
    }
}
