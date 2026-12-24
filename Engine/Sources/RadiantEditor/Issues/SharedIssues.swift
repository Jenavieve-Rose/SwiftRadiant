// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// Issues that name something once, with every object that has it.
struct SharedIssues {
    /// What is wrong.
    let kind: MapIssue.Kind

    /// The names in small letters, in the map's order.
    private var order: [String] = []

    /// Each name as the map has it first, and the objects.
    private var found: [String: (name: String, objects: [MapDocument.ObjectID])] = [:]

    /// Starts without any.
    ///
    /// - Parameter kind: What is wrong.
    init(_ kind: MapIssue.Kind) { self.kind = kind }

    /// Adds an object.
    ///
    /// - Parameters:
    ///   - name: What it names.
    ///   - object: The object.
    mutating func add(_ name: String, _ object: MapDocument.ObjectID) {
        let small = name.lowercased()
        if found[small] == nil { order.append(small) }
        found[small, default: (name, [])].objects.append(object)
    }

    /// The issues, one for each name.
    var issues: [MapIssue] {
        order.compactMap { small in
            found[small].map { MapIssue(kind, named: small, objects: $0.objects, text: $0.name) }
        }
    }
}
