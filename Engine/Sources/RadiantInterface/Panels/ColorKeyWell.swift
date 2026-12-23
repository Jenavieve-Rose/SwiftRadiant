// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// A colour of a key, which opens the Mac's colour panel.
struct ColorKeyWell: View {
    /// The key's name.
    let name: String

    /// The colour as the map has it, or the usual one.
    let text: String

    /// Called with a new colour once it has come to rest.
    let onChange: (String) -> Void

    /// The colour that is being chosen.
    @State private var chosen: Color?

    /// What colours are worked out for.
    @Environment(\.self) private var environment

    var body: some View {
        ColorPicker(name, selection: color, supportsOpacity: false)
            .labelsHidden()
            .help("Choose a color")
            .task(id: chosen) {
                // The panel sends a colour for every move of the pointer, and each would be a step to undo.
                guard let chosen else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                take(chosen)
                self.chosen = nil
            }
            .onDisappear { if let chosen { take(chosen) } }
    }

    /// Hands a colour on.
    ///
    /// - Parameter color: The colour.
    private func take(_ color: Color) {
        let parts = color.resolve(in: environment)
        onChange(ColorText(red: parts.red, green: parts.green, blue: parts.blue).text(like: text))
    }

    /// The colour in the well.
    private var color: Binding<Color> {
        Binding {
            let parts = ColorText(text) ?? ColorText(red: 1, green: 1, blue: 1)
            return chosen
                ?? Color(.sRGB, red: Double(parts.red), green: Double(parts.green), blue: Double(parts.blue))
        } set: {
            chosen = $0
        }
    }
}

/// A colour as maps write it: three numbers up to 1, or up to 255.
struct ColorText: Equatable {
    /// How red it is, from 0 to 1.
    let red: Float

    /// How green it is, from 0 to 1.
    let green: Float

    /// How blue it is, from 0 to 1.
    let blue: Float

    /// Creates a colour.
    ///
    /// - Parameters:
    ///   - red: How red it is, from 0 to 1.
    ///   - green: How green it is, from 0 to 1.
    ///   - blue: How blue it is, from 0 to 1.
    init(red: Float, green: Float, blue: Float) { (self.red, self.green, self.blue) = (red, green, blue) }

    /// Reads a colour.
    ///
    /// - Parameter text: The numbers.
    init?(_ text: String) {
        guard let parts = Self.numbers(text) else { return nil }
        let scale: Float = parts.contains { $0 > 1 } ? 255 : 1
        let all = parts.map { min(1, max(0, $0 / scale)) }
        self.init(red: all[0], green: all[1], blue: all[2])
    }

    /// Writes the colour.
    ///
    /// - Parameter other: The text it replaces, whose largest number tells how the map writes colours.
    /// - Returns: The numbers.
    func text(like other: String) -> String {
        let isWhole = Self.numbers(other)?.contains { $0 > 1 } == true
        return [red, green, blue].map { part in
            let part = min(1, max(0, Double(part)))
            if isWhole { return "\(Int((part * 255).rounded()))" }
            let tidy = (part * 1000).rounded() / 1000
            return tidy == tidy.rounded() ? "\(Int(tidy))" : "\(tidy)"
        }
        .joined(separator: " ")
    }

    /// Reads three numbers.
    ///
    /// - Parameter text: The numbers.
    /// - Returns: The numbers, or `nil` when there are more, fewer or others.
    private static func numbers(_ text: String) -> [Float]? {
        let words = text.split(whereSeparator: \.isWhitespace)
        let numbers = words.compactMap { Float($0) }.filter(\.isFinite)
        return words.count == 3 && numbers.count == 3 ? numbers : nil
    }
}
