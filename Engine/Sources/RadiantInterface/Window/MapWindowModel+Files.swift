// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGames
import UniformTypeIdentifiers

/// Why a map wasn't saved.
enum SaveProblem: Equatable {
    /// Another program changed the file.
    case changedOnDisk(URL)

    /// Something else, in a sentence.
    case other(String)

    /// The alert's title.
    var title: String {
        switch self {
        case .changedOnDisk(let url): "“\(url.lastPathComponent)” was changed by another program."
        case .other: "The map couldn’t be saved."
        }
    }

    /// The alert's text.
    var message: String {
        switch self {
        case .changedOnDisk: "Saving replaces those changes with what is in this window."
        case .other(let reason): reason
        }
    }
}

extension MapWindowModel {
    /// Saves the map, after asking where to when it has no file yet.
    ///
    /// - Returns: `true` if the map is in its file now.
    @discardableResult
    func save() async -> Bool {
        guard let map else { return false }
        panels.finishEditing()
        guard let file = map.session.fileURL else { return await saveAs() }
        return await save(to: file)
    }

    /// Asks for a file and saves the map there.
    ///
    /// The window belongs to that file from then on.
    ///
    /// SwiftUI's own panel for this writes the file itself, and not in the way ``EditorSession/save(to:replacingOtherChanges:)``
    /// does, so this is AppKit's.
    ///
    /// - Returns: `true` if the map is in the file now.
    @discardableResult
    func saveAs() async -> Bool {
        guard let map else { return false }
        panels.finishEditing()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mapFile]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = map.session.fileURL?.lastPathComponent ?? "Untitled.map"
        panel.directoryURL = map.session.fileURL?.deletingLastPathComponent()
        // NSView's window is an unowned reference; the view is in its window while a menu acts on it.
        let window = unsafe viewport?.window
        let response = if let window { await panel.beginSheetModal(for: window) } else { await panel.begin() }
        guard response == .OK, let file = panel.url else { return false }
        return await save(to: file)
    }

    /// Saves the map.
    ///
    /// - Parameters:
    ///   - file: The file.
    ///   - replacingOtherChanges: `true` to save even if another program changed the file.
    /// - Returns: `true` if the map is in the file now.
    @discardableResult
    func save(to file: URL, replacingOtherChanges: Bool = false) async -> Bool {
        guard let map else { return false }
        do {
            try await map.session.save(to: file, replacingOtherChanges: replacingOtherChanges)
        } catch {
            saveProblem = error == .changedOnDisk ? .changedOnDisk(file) : .other(error.description)
            return false
        }
        if !map.session.hasUnsavedChanges { map.autosave?.delete() }
        let game = map.session.profile.id
        library.remember(game, for: file)
        library.recents.add(file, game: game)
        wantedURL = file
        await keepPicture()
        return true
    }

    /// Keeps a picture of the map for the welcome window, from where the viewer is.
    func keepPicture() async {
        guard let map, let file = map.session.fileURL, let picture = map.scene.picture(from: state.camera) else {
            return
        }
        await library.recents.setPicture(picture, for: file)
    }
}
