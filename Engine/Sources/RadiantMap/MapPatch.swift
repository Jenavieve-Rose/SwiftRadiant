// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParsePatch, id's q3map/patch.c, and MAX_PATCH_SIZE, id's q3map/qbsp.h, with Ritual's header as
// the map sources of Ritual's tools write it

/// A curved surface as the map file gives it: a grid of control points with texture coordinates
/// (`patchDef2`, `ParsePatch`, `q3map/patch.c`).
///
/// Ritual's header holds the flags and the face settings inside its parentheses, where id's has five numbers:
///
/// ```
/// patchDef2
/// {
///  metals/silvermetal
///  ( 3 3 0 536870912 0 subdivisions 32.496174 )
///  ( ( ( x y z s t ) … ) … )
/// }
/// ```
public struct MapPatch: Hashable, Sendable {
    /// The largest number of control points along either side (`MAX_PATCH_SIZE`, `q3map/qbsp.h`).
    public static let maximumSize = 32

    /// The texture's name under `textures/`, as the editor wrote it.
    public var texture: String

    /// The number of control points along a row.
    public var width: Int

    /// The number of control points along a column.
    public var height: Int

    /// The contents, surface flags and value from the header.
    public var flags: MapSurfaceFlags

    /// Ritual's settings for the patch, in the order written.
    public var settings: [MapSurfaceSetting]

    /// The control points in file order: ``width`` groups, one per column, of ``height`` points each.
    public var columns: [[MapPatchVertex]]

    /// Creates a patch.
    ///
    /// - Parameters:
    ///   - texture: The texture's name under `textures/`.
    ///   - width: The number of control points along a row.
    ///   - height: The number of control points along a column.
    ///   - flags: The contents, surface flags and value.
    ///   - settings: Ritual's settings for the patch.
    ///   - columns: ``width`` columns of ``height`` points.
    public init(
        texture: String, width: Int, height: Int, flags: MapSurfaceFlags, settings: [MapSurfaceSetting],
        columns: [[MapPatchVertex]]
    ) {
        self.texture = texture
        self.width = width
        self.height = height
        self.flags = flags
        self.settings = settings
        self.columns = columns
    }

    /// Returns a control point by row and column, as id's mesh stores it (`verts[row * width + column]`).
    ///
    /// - Parameters:
    ///   - row: The row, from 0 to ``height`` − 1.
    ///   - column: The column, from 0 to ``width`` − 1.
    /// - Returns: The point, or `nil` outside the grid.
    public func vertex(row: Int, column: Int) -> MapPatchVertex? {
        guard columns.indices.contains(column), columns[column].indices.contains(row) else { return nil }
        return columns[column][row]
    }
}

/// A patch's control point: a position and a texture coordinate.
public struct MapPatchVertex: Hashable, Sendable {
    /// The point's position.
    public var position: MapPoint

    /// The point's texture coordinate.
    public var textureCoordinate: SIMD2<Double>

    /// Creates a control point.
    ///
    /// - Parameters:
    ///   - position: The point's position.
    ///   - textureCoordinate: The point's texture coordinate.
    public init(position: MapPoint, textureCoordinate: SIMD2<Double>) {
        self.position = position
        self.textureCoordinate = textureCoordinate
    }
}
