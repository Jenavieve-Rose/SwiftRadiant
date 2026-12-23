// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import SwiftUI

/// A game in the list, with whether it is ready.
///
/// ```swift
/// GameRow(profile: profile, entry: library[profile.id])
/// ```
struct GameRow: View {
    /// The game.
    let profile: GameProfile

    /// What is known about it.
    let entry: GameLibrary.Entry

    /// The symbol, the name and a line about the state.
    var body: some View {
        Label {
            VStack(alignment: .leading) {
                Text(profile.name)
                Text(state).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            symbol
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// The state in a few words.
    private var state: String {
        if entry.isChecking { return "Checking…" }
        if entry.installation != nil { return entry.addOn?.name ?? "Ready" }
        return entry.problem == nil ? "Not set up" : "Folder can’t be used"
    }

    /// The state as a symbol.
    ///
    /// Its shape tells the states apart without the colour. The mark in it is white, so that it can
    /// be seen on a selected row too.
    @ViewBuilder private var symbol: some View {
        if entry.installation != nil {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green)
        } else if entry.problem != nil {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.white, .orange)
        } else {
            Image(systemName: "circle.dashed").foregroundStyle(.secondary)
        }
    }
}
