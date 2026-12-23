// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// The app's entry point: for now a single window that names it.
///
/// Games and their folders arrive in Phase 1, and the editor's own window in Phase 3 (design doc, Phases).
@main
struct SwiftRadiantApp: App {
    /// The app's one window.
    var body: some Scene {
        Window("SwiftRadiant", id: "welcome") {
            VStack(alignment: .leading, spacing: 12) {
                Text("SwiftRadiant").font(.largeTitle.bold())
                Text("A level editor with built-in map compilers. There is nothing to edit yet.")
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(width: 480, alignment: .leading)
        }
        .windowResizability(.contentSize)
    }
}
