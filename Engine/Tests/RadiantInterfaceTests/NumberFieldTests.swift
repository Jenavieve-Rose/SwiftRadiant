// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import SwiftUI
import Testing

@testable import RadiantInterface

extension KeyboardTests {
    /// The fields of the Face tab by keys alone, in a window that isn't on the screen.
    @Suite("Number fields")
    @MainActor
    struct NumberFieldTests {
        /// A number that a field shows and changes.
        @Observable
        @MainActor
        final class Number {
            /// The number.
            var value: Double? = 5

            /// How often it was changed.
            var changes = 0
        }

        /// A field with its number.
        private struct Field: View {
            /// The number.
            let number: Number

            var body: some View {
                NumberField(symbol: "X", name: "Shift", value: number.value, canBeEmpty: true) {
                    number.value = $0
                    number.changes += 1
                }
            }
        }

        @Test("Return takes a number over, an arrow steps it, Escape puts it back, and an empty field takes it away")
        func typing() async throws {
            let number = Number()
            let window = FieldWindow(Field(number: number), height: 60)
            defer { window.close() }
            try await wait { !window.fields.isEmpty }
            let field = window.fields[0]
            window.makeFirstResponder(field)
            try await wait { window.firstResponder is NSTextView }
            try window.type("30", key: 0)
            #expect(number.changes == 0)
            try window.type("\r", key: 36)
            try await wait { number.value == 30 }
            #expect(number.changes == 1)

            // The field keeps the keys after Return, and needs a moment to take them again.
            try await Task.sleep(for: .milliseconds(500))
            try window.type("\u{F700}", key: 126, modifiers: [.function, .numericPad])
            try await wait { number.value == 31 }
            try window.type("\u{F701}", key: 125, modifiers: [.shift, .function, .numericPad])
            try await wait { number.value == 21 }

            try window.type("99", key: 0)
            try window.type("\u{1B}", key: 53)
            try await wait { !(window.firstResponder is NSTextView) }
            #expect(number.value == 21 && number.changes == 3)

            window.makeFirstResponder(field)
            (window.firstResponder as? NSTextView)?.selectAll(nil)
            try window.type("\u{7F}", key: 51)
            try window.type("\r", key: 36)
            try await wait { number.value == nil }
        }
    }
}
