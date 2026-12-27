// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantGames
import SwiftUI

/// The folder and the add-on of one game.
///
/// ```swift
/// GameDetail(library: library, profile: profile) { openFolderPanel() }
/// ```
struct GameDetail: View {
    /// The games.
    @Bindable var library: GameLibrary

    /// The game.
    let profile: GameProfile

    /// Opens the folder panel for the game.
    let chooseFolder: () -> Void

    /// Opens a folder in the Finder.
    @Environment(\.openURL) private var openURL

    /// What is known about the game.
    private var entry: GameLibrary.Entry { library[profile.id] }

    /// The settings, or an invitation to choose a folder.
    var body: some View {
        Group {
            if let installation = entry.installation {
                form(for: installation)
            } else {
                invitation
            }
        }
        .navigationTitle(profile.name)
    }

    /// The settings of a game that is set up.
    ///
    /// - Parameter installation: The game's folder.
    /// - Returns: The form.
    private func form(for installation: GameInstallation) -> some View {
        Form {
            Section {
                LabeledContent("Folder") { path(of: installation.folder) }
                LabeledContent("Archives", value: installation.archiveCount, format: .number)
                Picker("Mission pack or mod", selection: $library[addOnFolder: profile.id]) {
                    Text("None").tag(String?.none)
                    ForEach(installation.addOns) { addOn in
                        Text(addOn.name).tag(Optional(addOn.folder))
                    }
                }
                .disabled(installation.addOns.isEmpty)
            } footer: {
                HStack {
                    Button("Remove", role: .destructive) { library.remove(profile.id) }
                        .help("Forget this folder. Nothing in it changes.")
                    Spacer()
                    Button("Show in Finder") { openURL(installation.folder) }
                    Button("Change Folder…", action: chooseFolder)
                }
            }
            if MapCompile.isAvailable(for: profile.id) { ProgramSection(library: library, profile: profile) }
            if let problem = entry.problem {
                Section("The other folder wasn’t used") { explanation(of: problem) }
            }
        }
        .formStyle(.grouped)
    }

    /// What a game that isn't set up shows.
    private var invitation: some View {
        ContentUnavailableView {
            Label(entry.problem == nil ? "Not Set Up" : "Folder Can’t Be Used", systemImage: "folder")
        } description: {
            if let problem = entry.problem {
                explanation(of: problem)
            } else {
                Text("Choose the folder of your own copy. It has a folder named “\(profile.files.baseFolder)” in it.")
            }
        } actions: {
            if entry.isChecking {
                ProgressView().controlSize(.small)
            } else {
                Button("Choose Folder…", action: chooseFolder).buttonStyle(.borderedProminent)
            }
        }
    }

    /// Why a folder was turned down.
    ///
    /// - Parameter problem: The folder and the reason.
    /// - Returns: The reason with the folder's path under it.
    private func explanation(of problem: GameLibrary.Problem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(problem.reason.explanation)
            path(of: problem.folder).font(.callout)
        }
    }

    /// A folder's path, shortened in the middle when it is long.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The path, which can be selected.
    private func path(of folder: URL) -> some View {
        let path = (folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
        return Text(path)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .foregroundStyle(.secondary)
            .help(path)
    }
}
