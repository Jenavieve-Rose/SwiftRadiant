// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// The Map menu: compiling, playing, and following a leak.
struct MapCommands: View {
    /// The front window, or `nil` when none has a map.
    let model: MapWindowModel?

    var body: some View {
        let (compile, scene) = (model?.map?.compile, model?.map?.scene)
        Button("Compile", systemImage: "hammer") { Task { await model?.compile() } }
            .keyboardShortcut("b")
            .disabled(compile?.isAvailable != true || compile?.isRunning == true)
        Button("Compile Settings…") { model?.panels.showsCompile = true }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            .disabled(compile == nil)
        Button("Play", systemImage: "play") { Task { await model?.play() } }
            .keyboardShortcut("r")
            .disabled(compile?.isAvailable != true || compile?.isPlaying == true)
        Button("Stop Compiling", systemImage: "stop") { compile?.stop() }
            .keyboardShortcut(".")
            .disabled(compile?.isRunning != true)
        Divider()
        Button("Check for Issues", systemImage: "exclamationmark.triangle") { model?.showIssues() }
            .disabled(compile == nil)
        Group {
            Button("Go to Leak") { model?.goToLeak() }.keyboardShortcut("l")
            Button("Next Leak Point") { model?.goToLeakPoint(1) }
                .keyboardShortcut("l", modifiers: [.command, .option])
            Button("Previous Leak Point") { model?.goToLeakPoint(-1) }
                .keyboardShortcut("l", modifiers: [.command, .option, .shift])
        }
        .disabled(scene?.leak == nil)
    }
}
