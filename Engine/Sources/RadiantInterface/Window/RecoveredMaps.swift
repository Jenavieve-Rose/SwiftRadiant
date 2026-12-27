// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGames
import SwiftUI

/// The maps in the welcome window whose changes weren't saved when the app ended.
struct RecoveredMaps: View {
    /// The copies.
    let recovery: RecoveryFolder

    /// The games that are set up.
    let library: GameLibrary

    /// The copy that the question about deleting is about, or `nil`.
    @State private var unwanted: RecoveredMap?

    /// Opens a map window.
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SwiftRadiant ended before these changes were saved.")
            ForEach(recovery.maps) { row(of: $0) }
        }
        .padding(12)
        .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: GlassMetrics.rowCorner))
        .confirmationDialog(
            "Delete the unsaved changes to “\(unwanted?.name ?? "")”?", isPresented: isAsking, presenting: unwanted
        ) { map in
            Button("Delete", role: .destructive) { recovery.delete(map) }
        } message: { map in
            Text(
                map.file == nil
                    ? "The map was never saved. You can’t undo this."
                    : "The map’s own file stays as it is. You can’t undo this.")
        }
    }

    /// Returns the row of a copy.
    ///
    /// - Parameter map: The copy.
    /// - Returns: Its name, when it was made, and the buttons.
    private func row(of map: RecoveredMap) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(map.name).fontWeight(.semibold).lineLimit(1)
                Text("\(map.date.formatted(.relative(presentation: .named))), \(shortName(of: map))").font(.callout)
            }
            Spacer()
            Button("Delete…") { unwanted = map }.accessibilityLabel("Delete the changes to \(map.name)")
            Button("Open") {
                // A second click comes before the window does.
                guard recovery.take(map) else { return }
                library.nextRecovered.append(map)
                openWindow(id: MapWindow.id)
            }
            .disabled(library[map.game].installation == nil)
            .accessibilityLabel("Open \(map.name) with its changes")
        }
        .help(map.file?.path(percentEncoded: false) ?? "This map was never saved")
    }

    /// Returns the short name of a map's game.
    ///
    /// - Parameter map: The map.
    /// - Returns: The name.
    private func shortName(of map: RecoveredMap) -> String { GameProfile.profile(for: map.game).shortName }

    /// Whether the question about deleting is open.
    private var isAsking: Binding<Bool> {
        Binding {
            unwanted != nil
        } set: {
            if !$0 { unwanted = nil }
        }
    }
}
