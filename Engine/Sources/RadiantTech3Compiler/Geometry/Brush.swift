// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: side_t, bspbrush_t, BoundBrush, CreateBrushWindings, BrushFromBounds and BrushVolume, id's
// q3map/qbsp.h and q3map/brush.c

/// One side of a brush (`side_t`).
struct BrushSide: Sendable {
    /// The side's plane; its normal points out of the brush.
    var plane: Int

    /// The side's shader in the compile's ``ShaderTable``, or `nil` for a bevel or a split's new side.
    var shader: Int?

    /// The texture projection: world to texture `s` and `t`, the offset in the fourth component (`vecs`).
    var textureVectors = (SIMD4<Float>.zero, SIMD4<Float>.zero)

    /// Where the origin the brush was moved to lies in the world, from which its texture is measured.
    var textureOrigin = Vec3.zero

    /// The polygon of the side that lies on the brush, or `nil` when none does.
    var winding: Winding?

    /// The hull of the side's parts that are not inside other brushes (`visibleHull`).
    var visibleHull: Winding?

    /// Whether the side was added to make the brush collide well, not drawn (`bevel`).
    var isBevel = false

    /// Whether the side is a fog brush's inside face (`backSide`).
    ///
    /// Always `false`: id's `AddBackSides` has its body commented out, so its compiler never adds one, and
    /// Ritual's fog records agree (`cemetery.bsp` and `cliff1.bsp` name only the brushes' own sides). The flag
    /// stays so the code that skips back sides reads as id's does.
    var isBackSide = false

    /// Whether some part of the side lies in a leaf that is not solid (`visible`).
    var isVisible = false

    /// Creates a side.
    ///
    /// - Parameters:
    ///   - plane: The plane's number.
    ///   - shader: The shader in the compile's table, or `nil`.
    init(plane: Int, shader: Int?) {
        self.plane = plane
        self.shader = shader
    }
}

/// A brush of the map or a piece of one (`bspbrush_t`).
struct Brush: Sendable {
    /// The entity the brush came from, counted as q3map counts them (`entitynum`).
    var entity = 0

    /// The brush's place among its entity's brushes in the file (`brushnum`).
    var sourceIndex = 0

    /// The brush this one is a piece of, as an index into the compile's brush list (`original`).
    var original = -1

    /// The sides.
    var sides: [BrushSide] = []

    /// The content flags (`contents`).
    var contents: UInt32 = 0

    /// The surface flags of every side but the first, together (`allFlags` of `SetBrushContents`).
    ///
    /// id's compiler gathers them and drops them; Ritual's writes them as the brush record's flags. In
    /// `homes2evil.bsp` brush 1380 (`genmetal` first, five `fl_street1` sides) has rock and no metal, and brush
    /// 59's caulk bevels add nothing; every brush record of both oracles has these flags.
    var surfaceFlags: UInt32 = 0

    /// Whether a `detail` entity made the brush detail, which Ritual's compiler also writes into its side
    /// records' contents (`homes2evil.bsp` brushes 0 to 10).
    var hasDetailSides = false

    /// The shader whose name the BSP's brush record takes (`contentShader`).
    var contentShader: Int?

    /// Whether the brush stays out of the structural BSP (`detail`).
    var isDetail = false

    /// Whether the brush hides what is behind it (`opaque`).
    var isOpaque = false

    /// The areas on each side of an area portal brush (`portalareas`).
    var portalAreas = SIMD2<Int>(-1, -1)

    /// The box around the sides' windings.
    var bounds = Bounds()

    /// The brush's number in the BSP (`outputNumber`).
    var outputNumber = -1

    /// Sets the box from the windings and returns whether it lies inside the world (`BoundBrush`).
    ///
    /// - Returns: Whether every axis has some size and stays inside the world's limits.
    @discardableResult
    mutating func bound() -> Bool {
        var box = Bounds()
        for side in sides {
            guard let winding = side.winding else { continue }
            for point in winding.points { box.add(point) }
        }
        bounds = box
        for axis in 0..<3
        where box.mins[axis] < GeometryConstants.minimumWorldCoordinate
            || box.maxs[axis] > GeometryConstants.maximumWorldCoordinate || box.mins[axis] >= box.maxs[axis]
        {
            return false
        }
        return true
    }

    /// Makes each side's winding by cutting its plane by the other sides, then bounds the brush
    /// (`CreateBrushWindings`).
    ///
    /// id's code gives bevels no winding. Ritual's gives them one when a brush is remade at its entity's origin:
    /// a bevel touches the brush along an edge, and its winding is that edge as a zero-area polygon, which
    /// Ritual's files keep as a face (`swamp1.bsp` 9, `homes2evil.bsp` 73, all on inline models).
    ///
    /// - Parameters:
    ///   - planes: The compile's planes.
    ///   - includingBevels: Whether bevels get a winding too, as when a brush is moved to its origin.
    /// - Returns: Whether the brush has a size inside the world.
    @discardableResult
    mutating func createWindings(planes: PlaneSet, includingBevels: Bool = false) -> Bool {
        for index in sides.indices where includingBevels || !sides[index].isBevel {
            let plane = planes[sides[index].plane]
            var winding: Winding? = Winding(plane: plane.normal, distance: plane.distance)
            for other in sides.indices {
                guard let current = winding else { break }
                if index == other || sides[other].plane == (sides[index].plane ^ 1) || sides[other].isBevel
                    || sides[other].isBackSide
                {
                    continue
                }
                let cut = planes[sides[other].plane ^ 1]
                winding = current.chopped(normal: cut.normal, distance: cut.distance, epsilon: 0)
            }
            sides[index].winding = winding
        }
        return bound()
    }

    /// A six-sided brush filling a box (`BrushFromBounds`).
    ///
    /// - Parameters:
    ///   - bounds: The box.
    ///   - planes: The compile's planes, which may gain the box's.
    /// - Returns: The brush.
    static func box(_ bounds: Bounds, planes: inout PlaneSet) -> Brush {
        var brush = Brush()
        var sides = [BrushSide](repeating: BrushSide(plane: 0, shader: nil), count: 6)
        for axis in 0..<3 {
            var normal = Vec3.zero
            normal[axis] = 1
            sides[axis].plane = planes.find(normal: normal, distance: bounds.maxs[axis])
            normal[axis] = -1
            sides[3 + axis].plane = planes.find(normal: normal, distance: -bounds.mins[axis])
        }
        brush.sides = sides
        brush.createWindings(planes: planes)
        return brush
    }

    /// The volume, from cones of each side to the first winding's first point (`BrushVolume`).
    ///
    /// - Parameter planes: The compile's planes.
    /// - Returns: The volume.
    func volume(planes: PlaneSet) -> Float {
        guard let first = sides.firstIndex(where: { $0.winding != nil }), let corner = sides[first].winding?.points[0]
        else { return 0 }
        var volume: Float = 0
        for side in sides[first...] {
            guard let winding = side.winding else { continue }
            let plane = planes[side.plane]
            let height = -(GeometryMath.dot(corner, plane.normal) - plane.distance)
            volume += height * winding.area
        }
        return volume / 3
    }
}
