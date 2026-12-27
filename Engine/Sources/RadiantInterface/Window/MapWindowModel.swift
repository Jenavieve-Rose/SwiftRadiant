// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Foundation
import Observation
import RadiantEditor
import RadiantEntities
import RadiantFileSystem
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantRenderer

/// A map window: which map is open in it, and how it is seen.
@MainActor
@Observable
final class MapWindowModel {
    /// An open map.
    struct OpenMap {
        /// The map.
        let session: EditorSession

        /// The map as it is drawn.
        let scene: MapScene

        /// The game's files.
        let files: GameFiles

        /// The game's mission pack or mod, or `nil`.
        let addOn: AddOn?

        /// Its compiles.
        let compile: CompileModel

        /// What keeps a copy while it has unsaved changes, or `nil`.
        let autosave: MapAutosave?

        /// What tells the running game of changed entities.
        let link: LiveLink
    }

    /// What the window shows.
    enum Phase {
        /// Nothing yet.
        case empty

        /// A map is being read.
        case opening

        /// A map.
        case open(OpenMap)

        /// A map can't be opened, with the reason.
        case failed(String)
    }

    /// The games that are set up.
    let library: GameLibrary

    /// How the map is seen.
    let state = ViewState()

    /// Which panels are open.
    let panels: PanelState

    /// The numbers over the views.
    let labels = ViewLabels()

    /// What the window shows.
    private(set) var phase = Phase.empty {
        // A map that is closed isn't compiled further.
        willSet { map?.compile.stop() }
    }

    /// The file that the window should belong to from now on, which the window's view follows.
    var wantedURL: URL?

    /// Whether the panel to choose a map is open.
    var isChoosingFile = false

    /// Why the map wasn't saved, while the alert about it is open.
    var saveProblem: SaveProblem?

    /// Why something wasn't pasted, while the alert about it is open.
    var pasteProblem: String?

    /// Why the map isn't played, while the alert about it is open.
    var playProblem: String?

    /// The version of the map whose changes the user doesn't want to keep, or `nil`.
    ///
    /// Whatever is changed after that answer needs another one.
    @ObservationIgnored private var discardedVersion: Int?

    /// The map's view, once it is in the window.
    @ObservationIgnored weak var viewport: ViewportNSView?

    /// Creates a window's model.
    ///
    /// - Parameter library: The games that are set up.
    init(library: GameLibrary) {
        self.library = library
        panels = PanelState(places: library.panelPlaces)
    }

    /// Whether the window may close without saving the map as it is now, because the user said so.
    var discardsChanges: Bool {
        get { discardedVersion != nil && discardedVersion == map?.session.version }
        set { discardedVersion = newValue ? map?.session.version : nil }
    }

    /// The open map, or `nil`.
    var map: OpenMap? { if case .open(let map) = phase { map } else { nil } }

    /// Opens a map in the window.
    ///
    /// - Parameter url: The map's file, or `nil` for a new map.
    func open(_ url: URL?) async {
        guard let url else {
            if !library.nextRecovered.isEmpty { return await open(library.nextRecovered.removeFirst()) }
            guard let game = library.nextNewMap else { return }
            library.nextNewMap = nil
            await library.whenReady()
            await create(for: game)
            return
        }
        if map?.session.fileURL == url { return }
        phase = .opening
        await library.whenReady()
        guard let game = library.game(of: url), library[game].installation != nil else {
            phase = .failed("The game it is for isn’t set up.")
            return
        }
        await open(url, for: game)
    }

    /// Opens a map for a game.
    ///
    /// - Parameters:
    ///   - url: The map's file.
    ///   - game: The game, which is remembered for the map.
    func open(_ url: URL, for game: GameID) async {
        library.remember(game, for: url)
        phase = .opening
        do {
            try await show(try await EditorSession.open(url, profile: .profile(for: game)))
            library.recents.add(url, game: game)
        } catch {
            phase = .failed(String(describing: error))
        }
    }

    /// Opens the copy of a map whose changes weren't saved.
    ///
    /// - Parameter copy: The copy.
    func open(_ copy: RecoveredMap) async {
        guard let recovery = library.recovery else { return }
        phase = .opening
        await library.whenReady()
        do {
            try await show(try await recovery.open(copy), copy: copy.id)
            wantedURL = copy.file
        } catch {
            recovery.putBack(copy)
            phase = .failed(String(describing: error))
        }
    }

    /// Starts a new map in the window.
    ///
    /// - Parameter game: The game the map is for.
    func create(for game: GameID) async {
        guard library[game].installation != nil else { return }
        do { try await show(EditorSession(profile: .profile(for: game))) } catch {
            phase = .failed(String(describing: error))
        }
    }

    /// Shows a map.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - copy: The copy it was opened from, or `nil`.
    /// - Throws: An error that names what can't be read, or what this Mac can't do.
    private func show(_ session: EditorSession, copy: UUID? = nil) async throws {
        let entry = library[session.profile.id]
        guard let installation = entry.installation else { return }
        let files = try await Self.files(of: installation, addOn: entry.addOn)
        show(try MapScene(session: session), files: files, addOn: entry.addOn, copy: copy)
    }

    /// Puts a map in the window.
    ///
    /// - Parameters:
    ///   - scene: The map as it is drawn.
    ///   - files: The game's files.
    ///   - addOn: The game's mission pack or mod, or `nil`.
    ///   - copy: The copy the map was opened from, or `nil`.
    func show(_ scene: MapScene, files: GameFiles, addOn: AddOn? = nil, copy: UUID? = nil) {
        let document = scene.session.document
        place(in: document)
        if let world = document.world?.id { panels.openRows = [MapTree.RowID(world)] }
        let compile = CompileModel(profile: scene.session.profile)
        if let file = scene.session.fileURL { compile.settings = library.compiles[settingsOf: file] }
        let autosave = library.recovery.map { MapAutosave(of: scene.session, in: $0, id: copy ?? UUID()) }
        phase = .open(
            OpenMap(
                session: scene.session, scene: scene, files: files, addOn: addOn, compile: compile, autosave: autosave,
                link: LiveLink(of: scene.session)))
    }

    /// Puts the viewers where a player starts, or at the first place the map names.
    ///
    /// In a map that names none, such as a new one, the viewer stands above the floor and looks down at its middle. From
    /// the floor itself nobody could draw on it.
    ///
    /// - Parameter document: The map.
    func place(in document: MapDocument) {
        state.camera = PerspectiveCamera(position: [-320, -320, 256], yaw: 45, pitch: -30)
        let start = document.entities.first { $0.className == "info_player_start" && $0.origin != nil }
        guard let entity = start ?? document.entities.first(where: { $0.origin != nil }), let origin = entity.origin
        else { return }
        state.camera.position = origin + [0, 0, 40]
        state.camera.yaw = EntityAngles(of: entity)?.yaw ?? 0
        for axis in FlatAxis.allCases {
            state[axis].center = axis.flatten(origin)
            state[axis].scale = 0.5
        }
    }

    /// Selects what was clicked.
    ///
    /// - Parameters:
    ///   - target: What was clicked, or `nil` for nothing.
    ///   - adds: A Boolean value that indicates whether the rest stays selected, and whether something that was
    ///     selected no longer is.
    func select(_ target: ClickTarget?, adds: Bool) {
        guard let scene = map?.scene else { return }
        scene.tools.select(target?.id, in: scene.shapes, adds: adds)
    }

    /// The box around what is selected, or an empty one.
    var selectionBox: MapBox {
        guard let map else { return .empty }
        let faces = map.session.faces
        return faces.isEmpty
            ? map.scene.box(of: map.session.selection)
            : MapBox(containing: faces.compactMap(map.scene.corners).joined())
    }

    /// Makes every view look at what is selected, or at the whole map when nothing is.
    func zoomToSelection() {
        guard let map, let viewport else { return }
        let box = selectionBox
        state.look(at: box.isEmpty ? map.scene.shapes.box : box, in: viewport.bounds.size)
        viewport.wake()
    }

    /// Takes back the last change, or ends what a tool is doing without a change.
    func undo() { if !endAction() { map?.session.undo() } }

    /// Makes the last change that was taken back again, or ends what a tool is doing without a change.
    func redo() { if !endAction() { map?.session.redo() } }

    /// Ends what a tool is doing without a change.
    ///
    /// - Returns: `false` when no tool was doing anything.
    private func endAction() -> Bool {
        guard let tools = map?.scene.tools, tools.isActing else { return false }
        if let viewport { viewport.endAction() } else { tools.cancel() }
        return true
    }

    /// Pastes the objects on the clipboard.
    ///
    /// - Parameter inPlace: Whether they go where they were copied, and not to the middle of the view.
    func paste(inPlace: Bool) {
        panels.finishEditing()
        viewport?.paste(inPlace: inPlace)
    }

    /// Puts copies of what is selected a step of the grid beside it.
    func duplicate() {
        panels.finishEditing()
        map?.scene.tools.duplicate(by: state.step(.right) + state.step(.down))
        viewport?.wake()
    }

    /// Whether an entity or a model can be added now.
    ///
    /// One made of brushes needs some that are selected.
    ///
    /// - Parameter item: The entity or the model.
    /// - Returns: Whether it can.
    func canAdd(_ item: BrowserItem) -> Bool {
        guard let map, let kind = map.scene.kind(of: item) else { return false }
        return kind.shape == .brush ? map.scene.tools.canMakeEntity : true
    }

    /// Adds an entity or a model in the middle of the view in use, or makes the entity of the selected brushes.
    ///
    /// - Parameter item: The entity or the model.
    func add(_ item: BrowserItem) {
        guard let map, canAdd(item), let kind = map.scene.kind(of: item) else { return }
        panels.finishEditing()
        if kind.shape == .brush {
            map.scene.tools.makeEntity(kind)
        } else {
            let box = map.scene.selectionBox
            let place = state.pastePlace(depth: box.isEmpty ? .zero : box.center)
            Task { await map.scene.add(item, at: place, grid: state.gridStep) }
        }
        focusMap()
    }

    /// Moves what is selected a step of the grid.
    ///
    /// - Parameter direction: The direction, as the view in use shows it.
    func nudge(_ direction: NudgeDirection) { viewport?.nudge(direction) }

    /// Gives the keys to the views, so that they fly.
    func focusMap() {
        guard let viewport else { return }
        unsafe viewport.window?.makeFirstResponder(viewport)
    }

    /// Opens a game's files away from the main actor.
    ///
    /// - Parameters:
    ///   - installation: The game.
    ///   - addOn: Its mission pack or mod.
    /// - Returns: The files.
    /// - Throws: An error that names the archive that is damaged.
    @concurrent
    private nonisolated static func files(
        of installation: GameInstallation, addOn: AddOn?
    ) async throws -> GameFiles {
        try installation.files(addOn: addOn)
    }
}
