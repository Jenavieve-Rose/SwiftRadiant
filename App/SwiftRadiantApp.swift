// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantInterface
import SwiftUI

/// The app's entry point: a window for each open map, and one where games are set up.
@main
struct SwiftRadiantApp: App {
    /// What asks about unsaved maps before the app quits.
    @NSApplicationDelegateAdaptor private var delegate: EditorAppDelegate

    /// The games that are set up on this Mac.
    @State private var library = GameLibrary(defaults: .standard)

    /// The map to open at the start, from `-OpenMap PATH` when the app is started from a shell.
    @State private var firstMap = UserDefaults.standard.string(forKey: "OpenMap").map { URL(filePath: $0) }

    /// The app's windows and menus.
    var body: some Scene {
        WindowGroup(id: MapWindow.id, for: URL.self) { $url in
            MapWindow(url: $url, library: library)
                .onAppear {
                    if url == nil, let first = firstMap { url = first }
                    firstMap = nil
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .defaultLaunchBehavior(.presented)
        .commands { EditorCommands(library: library) }

        Window("Games", id: "games") {
            GamesView(library: library)
        }
        .defaultSize(width: 780, height: 460)
        // Its place in the saved state would keep the map window from opening.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
