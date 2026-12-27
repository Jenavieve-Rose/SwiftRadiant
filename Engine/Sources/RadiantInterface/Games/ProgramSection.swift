// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantCompile
import RadiantGames
import SwiftUI
import UniformTypeIdentifiers

/// The choice of what a game is played with, in the Games window.
struct ProgramSection: View {
    /// The games.
    let library: GameLibrary

    /// The game.
    let profile: GameProfile

    var body: some View {
        Section {
            LabeledContent("Play with") {
                Menu(entry.program?.name ?? "Nothing") {
                    Button("Choose App…") { choose(in: .applicationDirectory) }
                    if let bottles = GameProgram.bottles {
                        Button("Choose Program in a Bottle…") { choose(in: bottles) }
                    }
                    if entry.program != nil {
                        Divider()
                        Button("Nothing") { use(nil) }
                    }
                }
                .fixedSize()
            }
        } footer: {
            VStack(alignment: .leading) {
                if let problem = entry.programProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                } else if let program = entry.program, !program.exists {
                    Label("\(program.name) isn’t there any more.", systemImage: "exclamationmark.triangle")
                } else {
                    Text("Play (⌘R) in a map’s window starts it in that map.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// What is known about the game.
    private var entry: GameLibrary.Entry { library[profile.id] }

    /// Asks for an app or a program and uses it.
    ///
    /// - Parameter folder: Where to begin.
    private func choose(in folder: URL) {
        Task {
            if let url = await GameProgram.ask(for: profile, in: folder, over: NSApp.keyWindow) { use(url) }
        }
    }

    /// Uses an app or a program from now on.
    ///
    /// - Parameter url: What was chosen, or `nil` for nothing.
    private func use(_ url: URL?) { Task { await library.chooseProgram(url, for: profile.id) } }
}

extension GameProgram {
    /// Asks what to play a game with.
    ///
    /// This is AppKit's panel, as SwiftUI's can't begin in a folder that the Finder hides, such as that of the bottles.
    ///
    /// - Parameters:
    ///   - profile: The game.
    ///   - folder: Where to begin.
    ///   - window: The window to ask in, or `nil` for a panel of its own.
    /// - Returns: What was chosen, or `nil`.
    @MainActor
    static func ask(for profile: GameProfile, in folder: URL, over window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle, .exe]
        panel.directoryURL = folder
        panel.message = "Choose what to play \(profile.name) with."
        panel.prompt = "Choose"
        let response = if let window { await panel.beginSheetModal(for: window) } else { await panel.begin() }
        return response == .OK ? panel.url : nil
    }
}
