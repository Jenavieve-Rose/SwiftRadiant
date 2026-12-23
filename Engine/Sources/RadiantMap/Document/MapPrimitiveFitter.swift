// SPDX-License-Identifier: GPL-2.0-or-later

/// Makes changed and new primitives fit a map: its format, and what its game's compiler reads.
struct MapPrimitiveFitter {
    /// What the map's game accepts.
    private let dialect: MapDialect

    /// The map's format.
    private let format: MapFormat

    /// Creates a fitter.
    ///
    /// - Parameter document: The map.
    init(document: MapDocument) {
        dialect = document.dialect
        format = document.format
    }

    /// Returns a primitive as this map can hold it.
    ///
    /// - Parameter primitive: The primitive.
    /// - Returns: The primitive, with whole numbers where the game's compiler needs them.
    /// - Throws: ``MapEditError`` for a texture's name or a format the map can't hold.
    func fitted(_ primitive: MapDocument.Primitive) throws(MapEditError) -> MapDocument.Primitive {
        switch primitive {
        case .unknown: return primitive
        case .patch(let patch):
            try MapEditError.check(patch.shape.texture)
            return primitive
        case .brush(var brush):
            for index in brush.faces.indices { try fit(&brush.faces[index]) }
            return .brush(brush)
        }
    }

    /// Makes a face one that this map can hold.
    ///
    /// - Parameter face: The face.
    /// - Throws: ``MapEditError`` for a texture's name or a format the map can't hold.
    private func fit(_ face: inout MapDocument.Face) throws(MapEditError) {
        guard face.projection.format == format else { throw .otherFormat(face.projection.format) }
        if case .current = face.state { return }
        try MapEditError.check(face.texture)
        let isNew = face.state.text == nil
        if face.flags == nil, (isNew && dialect.hasFaceFlags) || !face.settings.isEmpty {
            face.flags = MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0)
        }
        // A fraction that was in the file stays: the compiler drops it now as it did before.
        guard isNew || face.hasNewProjection, case .standard(var placement) = face.projection else { return }
        if dialect.hasWholeShifts { placement.shift = placement.shift.rounded(.toNearestOrAwayFromZero) }
        if dialect.hasWholeRotation { placement.rotation = placement.rotation.rounded() }
        face.projection = .standard(placement)
        face.hasNewProjection = false
    }
}

extension MapEditError {
    /// Checks that a map can hold a text.
    ///
    /// - Parameter text: The text.
    /// - Throws: ``unwritableText(_:)`` when it has a quote, a control character or one outside the game's 8-bit
    ///   text.
    static func check(_ text: String) throws(MapEditError) {
        let isWritable = text.unicodeScalars.allSatisfy { (0x20...0xFF).contains($0.value) && $0 != "\"" }
        if !isWritable { throw .unwritableText(text) }
    }
}

extension MapDocument.Primitive {
    /// The primitive with its lead left out, for a copy.
    var withoutLead: MapDocument.Primitive {
        let trimmed = { (text: MapText) in MapText(text, keepsLead: false, keepsTrail: true) }
        switch self {
        case .brush(var brush):
            brush.opening = brush.opening.map(trimmed)
            return .brush(brush)
        case .patch(var patch):
            patch.state.replaceText(trimmed)
            return .patch(patch)
        case .unknown(var block):
            block.text = trimmed(block.text)
            return .unknown(block)
        }
    }
}
