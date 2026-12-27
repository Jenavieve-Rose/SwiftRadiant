// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
public import SwiftUI
import UniformTypeIdentifiers

/// The small window at the start: the games, the maps that were opened last, and buttons to open a map or start one.
///
/// Every map opens in a window of its own, which closes this one.
///
/// ```swift
/// Window("Welcome to SwiftRadiant", id: WelcomeWindow.id) { WelcomeWindow(library: library) }
///     .windowResizability(.contentSize)
/// ```
public struct WelcomeWindow: View {
    /// The window's identifier.
    public static let id = "welcome"

    /// The games that are set up.
    @Bindable private var library: GameLibrary

    /// The map to open at once, or `nil`.
    @State private var firstMap: URL?

    /// The game that a new map is for.
    @State private var game: GameID?

    /// Opens the window with the games, and those of the maps.
    @Environment(\.openWindow) private var openWindow

    /// Whether the window looks active.
    @Environment(\.appearsActive) private var appearsActive

    /// Creates the window's contents.
    ///
    /// - Parameters:
    ///   - library: The games that are set up.
    ///   - firstMap: A map to open at once, such as one named when the app was started from a shell.
    public init(library: GameLibrary, firstMap: URL? = nil) {
        self.library = library
        _firstMap = State(initialValue: firstMap)
    }

    /// The game that a new map is for: the chosen one, that of the last map, or the first that is ready.
    private var newMapGame: GameID? {
        let ready = library.readyGames.map(\.id)
        let last = library.recents.entries.first.flatMap { GameID(rawValue: $0.game) }
        return [game, last, ready.first].lazy.compactMap(\.self).first { ready.contains($0) }
    }

    /// The games at the left, and the maps at the right.
    public var body: some View {
        HStack(alignment: .top, spacing: 20) {
            games.frame(width: 236)
            maps
        }
        .padding([.horizontal, .bottom], 20)
        .frame(width: 820)
        .frame(minHeight: 340, alignment: .top)
        .windowMinimizeBehavior(.disabled)
        .windowFullScreenBehavior(.disabled)
        .task {
            await library.whenReady()
            guard let map = firstMap else { return }
            firstMap = nil
            openMap(map)
        }
        .fileImporter(isPresented: $library.isChoosingMap, allowedContentTypes: [.mapFile]) { result in
            if case .success(let file) = result { openMap(file) }
        }
        .onOpenURL { openMap($0) }
        .sheet(isPresented: isAsking) {
            if let map = library.unknownMap { GameQuestion(map: map, library: library) }
        }
    }

    /// Whether the question about a map's game is open.
    private var isAsking: Binding<Bool> {
        Binding {
            library.unknownMap != nil
        } set: {
            if !$0 { library.unknownMap = nil }
        }
    }

    /// The games.
    private var games: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("SwiftRadiant").font(.title.bold()).frame(height: 36).padding(.leading, 10)
            ForEach(library.profiles) { profile in
                GameButton(profile: profile, entry: library[profile.id], isChosen: profile.id == newMapGame) {
                    if library[profile.id].installation == nil {
                        openWindow(id: "games")
                    } else {
                        game = profile.id
                    }
                }
            }
            Button("Set Up a Game…", systemImage: "plus") { openWindow(id: "games") }
                .buttonStyle(StartRowStyle())
        }
    }

    /// The buttons, and the maps that were opened last.
    private var maps: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Maps").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Open…") { library.isChoosingMap = true }.buttonStyle(.bordered)
                Button("New Map") {
                    library.nextNewMap = newMapGame
                    openWindow(id: MapWindow.id)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                // Black is for the orange, which macOS takes away in an inactive window.
                .foregroundStyle(appearsActive && newMapGame != nil ? AnyShapeStyle(.black) : AnyShapeStyle(.primary))
                .disabled(newMapGame == nil)
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .frame(height: 36)
            if let recovery = library.recovery, !recovery.maps.isEmpty {
                RecoveredMaps(recovery: recovery, library: library)
            }
            recentMaps
        }
    }

    /// Opens a map in a window of its own.
    ///
    /// - Parameter map: The map's file.
    private func openMap(_ map: URL) { Task { await openWindow(map: map, library: library) } }

    /// The maps that were opened last, with their pictures.
    @ViewBuilder private var recentMaps: some View {
        if library.recents.entries.isEmpty {
            Text("Maps you open appear here.").frame(maxWidth: .infinity, minHeight: 160)
        } else {
            // Not a lazy grid, which only guesses its height, so that the window would cut off the last row.
            let entries = Array(library.recents.entries.prefix(6))
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                ForEach(Array(stride(from: 0, to: entries.count, by: 3)), id: \.self) { start in
                    GridRow {
                        ForEach(entries[start..<min(start + 3, entries.count)]) { entry in
                            RecentMapButton(entry: entry, recents: library.recents) { openMap(entry.url) }
                        }
                        ForEach(entries.count..<max(start + 3, entries.count), id: \.self) { _ in
                            Color.clear.gridCellUnsizedAxes(.vertical)
                        }
                    }
                }
            }
        }
    }
}

/// The question which game a map is for.
private struct GameQuestion: View {
    /// The map's file.
    let map: URL

    /// The games that are set up.
    let library: GameLibrary

    /// Opens the map's window, or the one with the games.
    @Environment(\.openWindow) private var openWindow

    /// Closes the question.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which game is “\(map.lastPathComponent)” for?").font(.title2.bold())
            ForEach(library.readyGames) { profile in
                Button(profile.name) {
                    library.remember(profile.id, for: map)
                    dismiss()
                    openWindow(value: map)
                }
                .buttonStyle(StartRowStyle())
            }
            if library.readyGames.isEmpty {
                Text("Set a game up first.")
                Button("Set Up a Game…", systemImage: "plus") { openWindow(id: "games") }.buttonStyle(StartRowStyle())
            }
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .frame(width: 420)
    }
}

extension OpenWindowAction {
    /// Opens a map in a window of its own, or asks in the welcome window which game it is for when nobody knows.
    ///
    /// - Parameters:
    ///   - map: The map's file.
    ///   - library: The games that are set up.
    func callAsFunction(map: URL, library: GameLibrary) async {
        if await library.canOpen(map) { self(value: map) } else { self(id: WelcomeWindow.id) }
    }
}

/// A row of the welcome window that can be clicked.
private struct StartRowStyle: ButtonStyle {
    /// Whether the row is the chosen one.
    var isChosen = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.28 : isChosen ? 0.22 : 0),
                in: .rect(cornerRadius: GlassMetrics.rowCorner)
            )
            .contentShape(.rect)
    }
}

/// A game in the welcome window.
///
/// Choosing one that isn't set up opens the window for that.
private struct GameButton: View {
    /// The game.
    let profile: GameProfile

    /// What is known about it.
    let entry: GameLibrary.Entry

    /// Whether a new map is for it.
    let isChosen: Bool

    /// Chooses the game.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name).fontWeight(.semibold)
                Text(state).font(.callout)
            }
        }
        .buttonStyle(StartRowStyle(isChosen: isChosen))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The state in a few words.
    private var state: String {
        if entry.isChecking { return "Checking…" }
        guard let installation = entry.installation else {
            return entry.problem == nil ? "Not set up" : "Folder can’t be used"
        }
        switch installation.addOns.count {
        case 0: return "Ready"
        case 1: return "Ready, with 1 add-on"
        case let count: return "Ready, with \(count) add-ons"
        }
    }
}

/// A map in the welcome window: its picture, its name and when it was open.
private struct RecentMapButton: View {
    /// The map.
    let entry: RecentMaps.Entry

    /// Where the picture is.
    let recents: RecentMaps

    /// Opens the map.
    let action: () -> Void

    /// The picture, once it is there.
    @State private var picture: CGImage?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Color.black.opacity(0.35)
                    .aspectRatio(1.5, contentMode: .fit)
                    .overlay {
                        if let picture {
                            Image(decorative: picture, scale: 1).resizable().scaledToFill()
                        } else {
                            Image(systemName: "map").font(.title)
                        }
                    }
                    .clipShape(.rect(cornerRadius: GlassMetrics.rowCorner))
                Text(recents.title(of: entry)).fontWeight(.semibold).lineLimit(1).padding(.leading, 2)
                Text(entry.date, format: .relative(presentation: .named)).font(.callout).padding(.leading, 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(entry.path)
        .task(id: recents.pictureVersion) { picture = await recents.picture(of: entry) }
    }
}

extension UTType {
    /// A map's source text.
    static let mapFile = UTType(filenameExtension: "map") ?? .plainText
}
