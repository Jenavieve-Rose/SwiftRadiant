// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantMap
import SwiftUI
import Testing

@testable import RadiantInterface

extension KeyboardTests {
    /// The Inspector's keys of entities, by real key events in a window that isn't on the screen (4.3a, T4.8).
    @Suite("Entity details")
    @MainActor
    struct EntityDetailsTests {
        /// The Inspector's part for entities, which follows the selection.
        private struct Details: View {
            /// The map's tools.
            let tools: EditorTools

            /// The game's kinds of entities.
            let catalog: EntityCatalog

            /// What the panels share.
            let panels: PanelState

            var body: some View {
                VStack {
                    EntityDetails(facts: EntityFacts(tools.session, catalog: catalog), tools: tools) {}
                }
                .environment(panels)
            }
        }

        /// Two lights and the tools for them.
        ///
        /// - Returns: The tools, and the lights.
        /// - Throws: An error when they can't be made.
        private func open() throws -> (tools: EditorTools, lights: [MapDocument.ObjectID]) {
            let session = EditorSession(profile: .profile(for: .quake))
            var lights: [MapDocument.ObjectID] = []
            try session.edit("Add") { document throws(MapEditError) in
                for value in ["100", "200"] {
                    lights.append(
                        try document.addEntity(
                            .init(pairs: [.init(key: "classname", value: "light"), .init(key: "light", value: value)])))
                }
            }
            return (EditorTools(session: session), lights)
        }

        /// Returns what an entity has for a key.
        ///
        /// - Parameters:
        ///   - key: The key.
        ///   - id: The entity.
        ///   - tools: The map's tools.
        /// - Returns: The value.
        private func value(_ key: String, of id: MapDocument.ObjectID, _ tools: EditorTools) -> String? {
            tools.session.document.entities.first { $0.id == id }?.value(forKey: key)
        }

        @Test("A typed value goes to every selected entity, and to them alone when another is selected before Return")
        func typing() async throws {
            let (tools, lights) = try open()
            let catalog = EntityCatalog([try BundledEntities.file(named: "quake")])
            let panels = PanelState()
            tools.session.selection = Set(lights)
            let window = FieldWindow(Details(tools: tools, catalog: catalog, panels: panels))
            defer { window.close() }
            let row = try #require(
                EntityFacts(tools.session, catalog: catalog).rows.filter { $0.key.choices.isEmpty }
                    .firstIndex { $0.key.name == "light" })
            try await wait { window.fields.count > row }
            let field = window.fields[row]
            #expect(field.stringValue.isEmpty, "They differ")
            window.makeFirstResponder(field)
            try await wait { window.firstResponder is NSTextView }
            try window.type("300", key: 0)
            try window.type("\r", key: 36)
            try await wait { lights.allSatisfy { value("light", of: $0, tools) == "300" } }

            tools.session.selection = [lights[0]]
            try await Task.sleep(for: .milliseconds(100))
            window.makeFirstResponder(window.fields[row])
            try await wait { window.firstResponder is NSTextView }
            (window.firstResponder as? NSTextView)?.selectAll(nil)
            try window.type("50", key: 0)
            try await wait { panels.unfinishedEdit != nil }
            // What the map does when it is clicked, before it selects anything.
            panels.finishEditing()
            tools.session.selection = [lights[1]]
            window.makeFirstResponder(nil)
            try await Task.sleep(for: .milliseconds(100))
            #expect(value("light", of: lights[0], tools) == "50" && value("light", of: lights[1], tools) == "300")
            #expect(panels.unfinishedEdit == nil)
        }

        @Test("The last field adds a key, and emptying a key's field takes it away")
        func adding() async throws {
            let (tools, lights) = try open()
            tools.session.selection = [lights[0]]
            let window = FieldWindow(Details(tools: tools, catalog: EntityCatalog([]), panels: PanelState()))
            defer { window.close() }
            try await wait { window.fields.count == 2 }
            window.makeFirstResponder(window.fields[1])
            try await wait { window.firstResponder is NSTextView }
            try window.type("wait", key: 0)
            try window.type("\r", key: 36)
            try await wait { value("wait", of: lights[0], tools) == "" && window.fields.count == 3 }
            window.makeFirstResponder(window.fields[0])
            (window.firstResponder as? NSTextView)?.selectAll(nil)
            try window.type("\u{7F}", key: 51)
            try window.type("\r", key: 36)
            try await wait { value("light", of: lights[0], tools) == nil && window.fields.count == 2 }
        }

        @Test("Colours keep the way the map writes them")
        func colors() {
            #expect(ColorText("1 0.5 0") == ColorText(red: 1, green: 0.5, blue: 0))
            #expect(ColorText("255 127.5 0") == ColorText(red: 1, green: 0.5, blue: 0))
            #expect(ColorText("1 1") == nil && ColorText("a b c") == nil)
            let color = ColorText(red: 1, green: 0.5, blue: 0.3333)
            #expect(color.text(like: "") == "1 0.5 0.333" && color.text(like: "255 0 0") == "255 128 85")
        }
    }
}
