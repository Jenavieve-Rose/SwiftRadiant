// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantGames
public import SwiftUI
import UniformTypeIdentifiers

/// The window where games are set up: a list of every game, and the folder and add-on of the selected one.
///
/// ```swift
/// Window("Games", id: "games") { GamesView(library: library) }
/// ```
public struct GamesView: View {
    /// What a folder is being chosen for.
    private enum Purpose: Equatable {
        /// One game.
        case game(GameID)

        /// Every game in it.
        case search
    }

    /// The games.
    private let library: GameLibrary

    /// The selected game.
    @State private var selection: GameID?

    /// What the folder panel is open for, or was last.
    @State private var purpose = Purpose.search

    /// Whether the folder panel is open.
    @State private var isChoosingFolder = false

    /// The name of a folder that a search found nothing in.
    @State private var emptyFolder: String?

    /// Creates the window's content.
    ///
    /// - Parameter library: The games.
    public init(library: GameLibrary) {
        self.library = library
        _selection = State(initialValue: library.profiles.first?.id)
    }

    /// The list and the selected game.
    public var body: some View {
        NavigationSplitView {
            List(library.profiles, selection: $selection) { profile in
                GameRow(profile: profile, entry: library[profile.id])
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250)
        } detail: {
            if let selection {
                GameDetail(library: library, profile: GameProfile.profile(for: selection)) {
                    choose(for: .game(selection))
                }
            } else {
                ContentUnavailableView("Select a Game", systemImage: "gamecontroller")
            }
        }
        .toolbar {
            Button("Find Games…", systemImage: "folder.badge.questionmark") { choose(for: .search) }
                .labelStyle(.titleAndIcon)
                .help("Look for every game in a folder and the folders inside it")
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { use(folder) }
        }
        .fileDialogMessage(message)
        .fileDialogConfirmationLabel(purpose == .search ? "Search" : "Choose")
        .alert("No Games Found", isPresented: isShowingEmptyFolder, presenting: emptyFolder) { _ in
        } message: { name in
            Text("“\(name)” and the folders directly inside it hold none of the games.")
        }
        .task { await library.whenReady() }
        .frame(minWidth: 680, minHeight: 380)
    }

    /// The text in the folder panel.
    private var message: Text {
        switch purpose {
        case .search: Text("Choose a folder to look for games in.")
        case .game(let game):
            Text("Choose the folder of \(GameProfile.profile(for: game).name).")
        }
    }

    /// Whether the alert about a search is open.
    ///
    /// Closing it forgets the folder.
    private var isShowingEmptyFolder: Binding<Bool> { Binding($emptyFolder) }

    /// Opens the folder panel.
    ///
    /// - Parameter purpose: What the folder is for.
    private func choose(for purpose: Purpose) {
        self.purpose = purpose
        isChoosingFolder = true
    }

    /// Uses the folder that was chosen.
    ///
    /// - Parameter folder: The folder.
    private func use(_ folder: URL) {
        let purpose = purpose
        Task {
            switch purpose {
            case .game(let game): await library.choose(folder, for: game)
            case .search:
                let found = await library.search(folder)
                if let first = found.first { selection = first } else { emptyFolder = folder.lastPathComponent }
            }
        }
    }
}

extension Binding where Value == Bool {
    /// Creates a binding that is `true` while an optional value is there, and removes the value when set to `false`.
    ///
    /// - Parameter value: The optional value.
    fileprivate init(_ value: Binding<(some Sendable)?>) {
        self.init {
            value.wrappedValue != nil
        } set: { isPresent in
            if !isPresent { value.wrappedValue = nil }
        }
    }
}
