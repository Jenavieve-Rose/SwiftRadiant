// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The sheet that asks how thick walls are, for a hollow brush or a curve that gets a back.
struct ThicknessSheet: View {
    /// The button that does it.
    let action: LocalizedStringKey

    /// The grid's step, which is offered as the thickness.
    let gridStep: Int

    /// Whether it asks about the edges too.
    var hasEdges = false

    /// Makes the walls.
    ///
    /// It gets the thickness and whether the edges are closed, and returns why it can't be done.
    let apply: (Double, Bool) -> EditorTools.Refusal?

    /// What is typed.
    @State private var thickness = ""

    /// Whether the edges are closed.
    @State private var closesEdges = true

    /// Why the walls can't be made that way.
    @State private var refusal: EditorTools.Refusal?

    /// Closes the sheet.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            TextField("Wall Thickness", text: $thickness).monospacedDigit()
            if hasEdges { Toggle("Close the Edges", isOn: $closesEdges) }
            if let refusal { Text(refusal.title) }
        }
        .padding(20)
        .frame(width: 320)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button(action, action: finish).disabled(value == nil) }
        }
        .onAppear { thickness = gridStep.formatted() }
        .onChange(of: thickness) { refusal = nil }
    }

    /// The thickness that is typed, or `nil` when it isn't a number.
    private var value: Double? {
        try? Double(thickness.trimmingCharacters(in: .whitespaces), format: .number)
    }

    /// Makes the walls, and closes the sheet if that can be done.
    private func finish() {
        guard let value else { return }
        refusal = apply(value, closesEdges)
        if refusal == nil { dismiss() }
    }
}
