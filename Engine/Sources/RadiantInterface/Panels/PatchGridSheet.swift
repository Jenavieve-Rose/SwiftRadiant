// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGeometry
import SwiftUI

/// The sheet that asks how many points a new flat patch has.
struct PatchGridSheet: View {
    /// The numbers that a side can have.
    private static let counts = Array(stride(from: 3, through: 31, by: 2))

    /// The map's tools.
    let tools: EditorTools

    /// The axis that the view looks along, or `nil` for the 3D view.
    let view: MapAxis?

    /// The number of columns.
    @State private var columns = 3

    /// The number of rows.
    @State private var rows = 3

    /// Closes the sheet.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            picker("Columns", $columns)
            picker("Rows", $rows)
        }
        .padding(20)
        .frame(width: 320)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Make Patch") {
                    tools.makePatches(.sheet, along: view, points: [columns, rows])
                    dismiss()
                }
            }
        }
    }

    /// Makes the choice of a number of points.
    ///
    /// - Parameters:
    ///   - title: What is counted.
    ///   - count: The number, which can be set.
    /// - Returns: The menu.
    private func picker(_ title: LocalizedStringKey, _ count: Binding<Int>) -> some View {
        Picker(title, selection: count) {
            ForEach(Self.counts, id: \.self) { Text($0, format: .number).tag($0) }
        }
    }
}
