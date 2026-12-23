// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import SwiftUI
import UniformTypeIdentifiers

/// The panel a window without a map shows: the games at the left, and the maps that were opened last.
struct StartPanel: View {
    /// The window's model.
    let model: MapWindowModel

    /// The game that a new map is for.
    @State private var game: GameID?

    /// The picture behind the panel.
    @State private var background: CGImage?

    /// Opens the window with the games.
    @Environment(\.openWindow) private var openWindow

    /// The games that are set up.
    private var library: GameLibrary { model.library }

    /// The game that a new map is for: the chosen one, that of the last map, or the first that is ready.
    private var newMapGame: GameID? {
        let ready = library.readyGames.map(\.id)
        let last = library.recents.entries.first.flatMap { GameID(rawValue: $0.game) }
        return [game, last, ready.first].lazy.compactMap(\.self).first { ready.contains($0) }
    }

    var body: some View {
        ZStack {
            StartBackground(picture: background)
            VStack(alignment: .leading, spacing: 12) {
                if case .asking(let map) = model.phase { question(about: map) } else { start }
                if case .failed(let reason) = model.phase {
                    Label(reason, systemImage: "exclamationmark.triangle").fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(width: isAsking ? 420 : 820)
            .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.startCorner))
        }
        .task { await library.whenReady() }
        .task(id: library.recents.pictureVersion) {
            guard let last = library.recents.entries.first else { return }
            background = await library.recents.picture(of: last)
        }
    }

    /// Whether the panel asks which game a map is for.
    private var isAsking: Bool { if case .asking = model.phase { true } else { false } }

    /// The games, the maps and the buttons.
    private var start: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SwiftRadiant").font(.title.bold()).frame(height: 36).padding(.leading, 10)
                ForEach(library.profiles) { profile in
                    GameButton(
                        profile: profile, entry: library[profile.id], isChosen: profile.id == newMapGame
                    ) {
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
            .frame(width: 236)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Recent maps").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Open…") { model.isChoosingFile = true }.buttonStyle(.bordered)
                    Button("New Map") { if let newMapGame { Task { await model.create(for: newMapGame) } } }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .foregroundStyle(.black)
                        .disabled(newMapGame == nil)
                }
                .controlSize(.large)
                .buttonBorderShape(.capsule)
                .frame(height: 36)
                recentMaps
            }
        }
    }

    /// The maps that were opened last, with their pictures.
    @ViewBuilder private var recentMaps: some View {
        if library.recents.entries.isEmpty {
            Text("Maps you open appear here.").frame(maxWidth: .infinity, minHeight: 160)
        } else {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(library.recents.entries.prefix(6)) { entry in
                    RecentMapButton(entry: entry, recents: library.recents) { model.wantedURL = entry.url }
                }
            }
        }
    }

    /// Asks which game a map is for.
    ///
    /// - Parameter map: The map's file.
    /// - Returns: The question.
    private func question(about map: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which game is “\(map.lastPathComponent)” for?").font(.title2.bold())
            ForEach(library.readyGames) { profile in
                Button(profile.name) { Task { await model.open(map, for: profile.id) } }.buttonStyle(StartRowStyle())
            }
            if library.readyGames.isEmpty {
                Text("Set a game up first.")
                Button("Set Up a Game…", systemImage: "plus") { openWindow(id: "games") }.buttonStyle(StartRowStyle())
            }
        }
    }
}

/// What is behind the start panel: the last map, out of focus, or plain dark.
private struct StartBackground: View {
    /// The picture of the last map.
    let picture: CGImage?

    var body: some View {
        ZStack {
            Color(red: 0.118, green: 0.122, blue: 0.141)
            if let picture {
                GeometryReader { geometry in
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .blur(radius: 14, opaque: true)
                        .overlay(.black.opacity(0.35))
                        .clipped()
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A row of the start panel that can be clicked.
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
                in: .rect(cornerRadius: GlassMetrics.startCorner - 16)
            )
            .contentShape(.rect)
    }
}

/// A game in the start panel.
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

/// A map in the start panel: its picture, its name and when it was open.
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
                    .clipShape(.rect(cornerRadius: GlassMetrics.startCorner - 16))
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
