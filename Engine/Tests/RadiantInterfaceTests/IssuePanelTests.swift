// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantFileSystem
import RadiantGames
import RadiantMap
import RadiantTestSupport
import SwiftUI
import Testing

@testable import RadiantInterface

extension KeyboardTests {
    /// The list of issues in the Map panel, in a window that isn't on the screen (5.5c).
    @Suite("The list of issues")
    @MainActor
    struct IssuePanelTests {
        @Test("Issues are found while the map is edited, the arrows go through them, and a fix takes them away")
        func list() async throws {
            let session = EditorSession(profile: .profile(for: .quake3))
            let scene = try MapScene(session: session)
            let model = MapWindowModel(library: GameLibrary(defaults: UserDefaults()))
            let workspace = try TemporaryWorkspace()
            let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["baseq3"]))
            model.show(scene, files: files)
            let following = Task { await scene.followIssues(files: files) }
            defer { following.cancel() }
            try await wait { scene.issues.isReady }
            #expect(scene.issues.count == 0)

            try session.edit("Add") { document throws(MapEditError) in
                try document.addEntity(.init(pairs: [.init(key: "classname", value: "info_player_start")]))
                for name in ["a", "b"] {
                    try document.addEntity(
                        .init(pairs: [
                            .init(key: "classname", value: "target_relay"), .init(key: "target", value: name),
                        ]))
                }
            }
            try await wait { scene.issues.count == 2 }
            let relays = session.document.entities.suffix(2).map(\.id)

            let window = FieldWindow(MapPanel(model: model, scene: scene, panels: model.panels))
            defer { window.close() }
            model.showIssues()
            try await wait { !model.panels.wantsIssues && window.firstResponder !== window }
            // The first row is the kind, and under it are its two issues.
            let down = String(try #require(UnicodeScalar(NSDownArrowFunctionKey)))
            for (index, expected) in [[], [relays[0]], [relays[1]]].enumerated() {
                try window.type(down, key: 125, modifiers: [.function, .numericPad])
                try await wait { model.panels.currentIssue == scene.issues.rows[index].id }
                #expect(session.selection == Set(expected))
            }
            model.goToIssue(1)
            #expect(session.selection == [relays[0]], "After the last comes the first")
            model.goToIssue(-1)
            #expect(session.selection == [relays[1]])

            model.fix(try #require(model.currentIssueRow))
            try await wait { scene.issues.count == 1 }
            #expect(session.undoName == "Fix Issue" && model.currentIssueRow == nil)
            model.fix(try #require(scene.issues.rows.first))
            try await wait { scene.issues.rows.isEmpty }
            session.undo()
            session.undo()
            try await wait { scene.issues.count == 2 }
        }

        @Test("A fix that is asked for right after an edit repairs only what is still wrong")
        func outdatedList() async throws {
            let session = EditorSession(profile: .profile(for: .quake3))
            let scene = try MapScene(session: session)
            let model = MapWindowModel(library: GameLibrary(defaults: UserDefaults()))
            let workspace = try TemporaryWorkspace()
            let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["baseq3"]))
            model.show(scene, files: files)
            let following = Task { await scene.followIssues(files: files) }
            defer { following.cancel() }
            try session.edit("Add") { document throws(MapEditError) in
                try document.addEntity(.init(pairs: [.init(key: "classname", value: "info_player_start")]))
                for name in ["a", "b"] {
                    try document.addEntity(
                        .init(pairs: [
                            .init(key: "classname", value: "target_relay"), .init(key: "targetname", value: "there"),
                            .init(key: "target", value: name),
                        ]))
                }
            }
            try await wait { scene.issues.count == 2 }
            let relays = session.document.entities.suffix(2).map(\.id)
            // The list doesn't know yet that this one was put right.
            try scene.tools.setKey("target", to: "there", of: [relays[0]])
            model.fix(try #require(scene.issues.rows.first))
            try await wait { scene.issues.isReady && scene.issues.rows.isEmpty }
            let targets = session.document.entities.suffix(2).map { $0.value(forKey: "target") }
            #expect(targets == ["there", nil])
        }

        @Test("A script beside the map counts before the game's, and a new version of it is read")
        func scripts() async throws {
            let workspace = try TemporaryWorkspace()
            try workspace.write(Data("start:\nend".utf8), to: "fakk/maps/a.scr")
            try workspace.write(Data("there:\nend".utf8), to: "fakk/maps/b.scr")
            let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["fakk"]))
            let profile = GameProfile.profile(for: .fakk2)
            let text = """
                {
                "classname" "worldspawn"
                }
                {
                "classname" "info_player_start"
                "thread" "mine"
                }
                {
                "classname" "info_player_start"
                "thread" "b.scr::there"
                }
                """
            try workspace.write(Data(text.utf8), to: "own/a.map")
            let map = workspace.root.appending(path: "own/a.map")
            let session = try await EditorSession.open(map, profile: profile)
            let scene = try MapScene(session: session)
            let following = Task { await scene.followIssues(files: files) }
            defer { following.cancel() }
            let texts = { scene.issues.rows.compactMap { $0.issue?.text } }
            try await wait { texts() == ["There is no label “mine”"] }
            try workspace.write(Data("mine:\njumpe\nend".utf8), to: "own/a.scr")
            scene.scriptRevision += 1
            try await wait { texts() == ["a.scr, line 2: “jumpe” isn’t a command"] }
        }
    }
}
