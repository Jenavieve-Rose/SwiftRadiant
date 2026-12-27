// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantInterface
import SwiftUI

/// The app's entry point: a small window at the start, one for each open map, and one where games are set up.
@main
struct SwiftRadiantApp: App {
    /// What asks about unsaved maps before the app quits.
    @NSApplicationDelegateAdaptor private var delegate: EditorAppDelegate

    /// The games that are set up on this Mac.
    @State private var library = GameLibrary(
        defaults: .standard,
        recoveryFolder: .applicationSupportDirectory.appending(
            path: "\(Bundle.main.bundleIdentifier ?? "SwiftRadiant")/Unsaved Maps", directoryHint: .isDirectory))

    /// The map to open at the start, from `-OpenMap PATH` when the app is started from a shell.
    private let firstMap = UserDefaults.standard.string(forKey: "OpenMap").map { URL(filePath: $0) }

    /// The app's windows and menus.
    var body: some Scene {
        Window("Welcome to SwiftRadiant", id: WelcomeWindow.id) { WelcomeWindow(library: library, firstMap: firstMap) }
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
            .windowBackgroundDragBehavior(.enabled)
            .defaultPosition(.center)
            .defaultLaunchBehavior(.presented)
            .restorationBehavior(.disabled)

        WindowGroup(id: MapWindow.id, for: URL.self) { $url in
            MapWindow(url: $url, library: library)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1440, height: 900)
        // The app always starts with the welcome window, and not with the last maps.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands { EditorCommands(library: library) }

        Window("Games", id: "games") {
            GamesView(library: library)
        }
        .defaultSize(width: 780, height: 460)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
