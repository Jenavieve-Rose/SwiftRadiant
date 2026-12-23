// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantInterface
import SwiftUI

/// The app's entry point: for now the window where games are set up.
///
/// The editor's own window arrives in Phase 3 (design doc, Phases).
@main
struct SwiftRadiantApp: App {
    /// The games that are set up on this Mac.
    @State private var library = GameLibrary(defaults: .standard)

    /// The app's one window.
    var body: some Scene {
        Window("Games", id: "games") {
            GamesView(library: library)
        }
        .defaultSize(width: 780, height: 460)
    }
}
