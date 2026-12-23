// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The sheet that puts one texture in the place of another.
struct ReplaceTextureSheet: View {
    /// The map's tools.
    let tools: EditorTools

    /// The texture to look for.
    @State private var old = ""

    /// The texture that takes its place.
    @State private var new = ""

    /// Whether only what is selected changes.
    @State private var isInSelection = false

    /// Whether the texture to look for was nowhere.
    @State private var foundNothing = false

    /// Whether a map can't hold the new name.
    @State private var isRefused = false

    /// Closes the sheet.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            TextField("Find", text: $old)
            TextField("Replace With", text: $new)
            Picker("In", selection: $isInSelection) {
                Text("Whole Map").tag(false)
                Text("Selection").tag(true)
            }
            .pickerStyle(.radioGroup)
            .disabled(!hasSelection)
            if foundNothing { Text("No face has this texture.") }
            if isRefused { Text("A map can’t hold this name.") }
        }
        .padding(20)
        .frame(width: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Replace") {
                    let count = tools.replaceTexture(trimmed(old), with: trimmed(new), inSelection: isInSelection)
                    (foundNothing, isRefused) = (count == 0, count == nil)
                    if !foundNothing, !isRefused { dismiss() }
                }
                .disabled(trimmed(old).isEmpty || trimmed(new).isEmpty)
            }
        }
        .onAppear {
            old = FaceFacts(tools).texture?.value ?? ""
            new = tools.currentTexture ?? ""
        }
        .onChange(of: old) { foundNothing = false }
        .onChange(of: new) { isRefused = false }
    }

    /// Whether anything is selected.
    private var hasSelection: Bool { !tools.session.settledSelection.isEmpty || !tools.session.settledFaces.isEmpty }

    /// Returns a name without the spaces around it.
    ///
    /// - Parameter name: What was typed.
    /// - Returns: The name.
    private func trimmed(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces) }
}
