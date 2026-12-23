// SPDX-License-Identifier: GPL-2.0-or-later

/// What several objects say when they are asked for the same thing.
public enum Answer<Value: Equatable & Sendable>: Equatable, Sendable {
    /// They all say this.
    case same(Value)

    /// They differ.
    case mixed

    /// What they all say, or `nil` when they differ.
    public var value: Value? { if case .same(let value) = self { value } else { nil } }

    /// Adds what another object says.
    ///
    /// - Parameters:
    ///   - value: What it says.
    ///   - answer: The answer so far, or `nil` for the first object.
    static func add(_ value: Value, to answer: inout Answer?) {
        switch answer {
        case nil: answer = .same(value)
        case .same(let old): if old != value { answer = .mixed }
        case .mixed: break
        }
    }
}
