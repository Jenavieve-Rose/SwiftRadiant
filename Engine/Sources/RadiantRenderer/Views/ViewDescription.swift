// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantGeometry

/// How the 3D view draws faces.
public enum FaceStyle: String, CaseIterable, Sendable {
    /// With their textures.
    case textured

    /// In their textures' average colours.
    case flat

    /// Only their edges.
    case wireframe
}

/// One view of the map in a frame.
///
/// ```swift
/// let view = ViewDescription(content: .solid(camera, .textured), origin: [0, 0], size: [1280, 720])
/// ```
public struct ViewDescription: Equatable, Sendable {
    /// What the view shows.
    public enum Content: Equatable, Sendable {
        /// The map as a viewer in it sees it.
        case solid(PerspectiveCamera, FaceStyle)

        /// The map's lines from one side, over a grid with a step.
        case flat(FlatCamera, FlatAxis, gridStep: Double)
    }

    /// What the view shows.
    public var content: Content

    /// The view's top left corner in the window, in points.
    public var origin: SIMD2<Double>

    /// The view's size in points.
    public var size: SIMD2<Double>

    /// Whether a 3D view shows what only helps to build, such as triggers.
    public var showsHelpers = true

    /// Whether a flat view shows the grid.
    public var showsGrid = true

    /// The step of the grid that a 3D view shows on the floor at height 0, or `nil` for none.
    public var floorGridStep: Double?

    /// Creates a view.
    ///
    /// - Parameters:
    ///   - content: What it shows.
    ///   - origin: Its top left corner, in points.
    ///   - size: Its size in points.
    public init(content: Content, origin: SIMD2<Double>, size: SIMD2<Double>) {
        self.content = content
        self.origin = origin
        self.size = size
    }

    /// Returns what the view's shaders need.
    ///
    /// - Parameters:
    ///   - theme: The colours.
    ///   - pixelsPerPoint: The screen's pixels in a point.
    /// - Returns: The uniforms.
    func uniforms(theme: ViewTheme, pixelsPerPoint: Double) -> ViewUniforms {
        let pixels = size * pixelsPerPoint
        let lineWidth = max(1, pixelsPerPoint * 0.75)
        let extent = SIMD4(Float(pixels.x), Float(pixels.y), Float(lineWidth), Float(pixelsPerPoint))
        switch content {
        case .solid(let camera, let style):
            let floor = SIMD4(Float(camera.position.x), Float(camera.position.y), 0, Float(floorGridStep ?? 1))
            return ViewUniforms(
                clip: camera.clip(aspect: size.x / size.y), theme: theme, size: extent, flat: floor,
                style: style == .flat ? 1 : 0)
        case .flat(let camera, let axis, let step):
            var theme = theme
            if !showsGrid { theme.gridStrength = 0 }
            let flat = SIMD4(
                Float(camera.center.x), Float(camera.center.y), Float(camera.scale * pixelsPerPoint), Float(step))
            return ViewUniforms(
                clip: camera.clip(axis: axis, size: size), theme: theme, size: extent, flat: flat, style: 0)
        }
    }
}
