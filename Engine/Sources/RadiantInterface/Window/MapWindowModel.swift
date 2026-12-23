// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Observation
import RadiantEditor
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
    }

    /// What the window shows.
    enum Phase {
        /// The start panel.
        case start

        /// A map is being read.
        case opening

        /// Nobody knows which game a map is for.
        case asking(URL)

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
    let panels = PanelState()

    /// The numbers over the views.
    let labels = ViewLabels()

    /// What the window shows.
    private(set) var phase = Phase.start

    /// The file that the window should belong to from now on, which the window's view follows.
    var wantedURL: URL?

    /// Whether the panel to choose a map is open.
    var isChoosingFile = false

    /// Why the map wasn't saved, while the alert about it is open.
    var saveProblem: SaveProblem?

    /// Whether every map stays where it is when the window closes without saving, because the user said so.
    @ObservationIgnored var discardsChanges = false

    /// The map's view, once it is in the window.
    @ObservationIgnored weak var viewport: ViewportNSView?

    /// Creates a window's model.
    ///
    /// - Parameter library: The games that are set up.
    init(library: GameLibrary) { self.library = library }

    /// The open map, or `nil`.
    var map: OpenMap? { if case .open(let map) = phase { map } else { nil } }

    /// Opens a map in the window.
    ///
    /// - Parameter url: The map's file, or `nil` for the start panel, or for a new map when one was asked for.
    func open(_ url: URL?) async {
        guard let url else {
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
            phase = .asking(url)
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
    /// - Parameter session: The map.
    /// - Throws: An error that names what can't be read, or what this Mac can't do.
    private func show(_ session: EditorSession) async throws {
        let entry = library[session.profile.id]
        guard let installation = entry.installation else { return }
        let files = try await Self.files(of: installation, addOn: entry.addOn)
        let scene = try MapScene(session: session)
        place(in: session.document)
        if let world = session.document.world?.id { panels.openRows = [MapTree.RowID(world)] }
        phase = .open(OpenMap(session: session, scene: scene, files: files, addOn: entry.addOn))
    }

    /// Puts the viewers where a player starts, or at the first place the map names.
    ///
    /// - Parameter document: The map.
    private func place(in document: MapDocument) {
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
    /// A brush of an entity such as a door stands for the whole entity.
    ///
    /// - Parameters:
    ///   - target: What was clicked, or `nil` for nothing.
    ///   - adds: A Boolean value that indicates whether the rest stays selected, and whether something that was
    ///     selected no longer is.
    func select(_ target: ClickTarget?, adds: Bool) {
        guard let map else { return }
        guard let target, let shape = map.scene.shapes[target.id] else {
            if !adds { map.session.selection = [] }
            return
        }
        let id = shape.owner == map.session.document.world?.id ? target.id : shape.owner
        map.session.selection = adds ? map.session.selection.symmetricDifference([id]) : [id]
    }

    /// The box around what is selected, or an empty one.
    var selectionBox: MapBox { map.map { $0.scene.box(of: $0.session.selection) } ?? .empty }

    /// Makes every view look at what is selected, or at the whole map when nothing is.
    func zoomToSelection() {
        guard let map, let viewport else { return }
        let box = selectionBox
        state.look(at: box.isEmpty ? map.scene.shapes.box : box, in: viewport.bounds.size)
        viewport.wake()
    }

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
