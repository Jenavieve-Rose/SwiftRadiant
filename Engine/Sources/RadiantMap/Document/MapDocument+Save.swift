// SPDX-License-Identifier: GPL-2.0-or-later

extension MapDocument {
    /// The map as a file.
    ///
    /// What didn't change since the file was read has its old bytes, comments and all.
    ///
    /// - Complexity: O(*n*), where *n* is the size of the file.
    public var bytes: [UInt8] {
        var writer = MapDocumentWriter(document: self)
        for (index, entity) in entities.enumerated() { writer.write(entity, number: index) }
        return writer.output + end
    }
}
