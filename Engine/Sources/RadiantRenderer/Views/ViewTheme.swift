// SPDX-License-Identifier: GPL-2.0-or-later

/// The colours of a view, red, green and blue from 0 to 1.
public struct ViewTheme: Equatable, Sendable {
    /// Behind everything.
    public var background: SIMD3<Float>

    /// The grid of the flat views.
    public var grid: SIMD3<Float>

    /// How strong the grid's strongest lines are.
    public var gridStrength: Float

    /// The lines of objects without a colour of their own.
    public var line: SIMD3<Float>

    /// What is selected.
    public var accent: SIMD3<Float>

    /// Creates a theme.
    ///
    /// - Parameters:
    ///   - background: The colour behind everything.
    ///   - grid: The grid's colour.
    ///   - gridStrength: How strong the grid's strongest lines are.
    ///   - line: The colour of the lines.
    ///   - accent: The colour of what is selected.
    public init(
        background: SIMD3<Float>, grid: SIMD3<Float>, gridStrength: Float, line: SIMD3<Float>, accent: SIMD3<Float>
    ) {
        self.background = background
        self.grid = grid
        self.gridStrength = gridStrength
        self.line = line
        self.accent = accent
    }

    /// The editor's colours, which are the same in a light and a dark window.
    public static let standard = ViewTheme(
        background: SIMD3(0.118, 0.122, 0.141), grid: SIMD3(0.60, 0.64, 0.74), gridStrength: 0.26,
        line: SIMD3(0.66, 0.68, 0.72), accent: SIMD3(1.0, 0.62, 0.25))
}
