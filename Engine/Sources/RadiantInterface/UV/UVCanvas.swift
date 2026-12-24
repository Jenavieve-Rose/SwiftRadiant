// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGeometry
import SwiftUI

/// Draws a picture with its grid, and the walls and curves that lie on it.
struct UVCanvas: View {
    /// The least distance between two lines of the grid, in points.
    private static let leastGap = 5.0

    /// Where the walls and curves lie.
    let outline: TextureOutline

    /// How the picture is seen.
    let state: UVViewState

    /// The picture, or `nil` until it is there.
    let picture: CGImage?

    /// Whether Increase Contrast is on.
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Read here, as a canvas draws outside of what SwiftUI follows.
        let (camera, handles, parts) = (state.camera, state.handles(of:in:), state.parts)
        Canvas { context, size in
            let all = Path(CGRect(origin: .zero, size: size))
            context.fill(all, with: .color(.gray))
            if let picture { context.fill(all, with: shading(picture, camera, size)) }
            drawWalls(in: &context, camera, size)
            drawGrid(in: &context, camera, size, parts: parts)
            drawOutline(in: &context, camera, size)
            let middle = camera.point(of: outline.center, in: size)
            let radius = camera.ringRadius(of: outline)
            stroke(
                Path(
                    ellipseIn: CGRect(
                        x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)),
                in: &context)
            for handle in handles(outline, size) {
                let dot = Path(ellipseIn: CGRect(x: handle.point.x - 5, y: handle.point.y - 5, width: 10, height: 10))
                context.fill(dot, with: .color(.white))
                context.stroke(dot, with: .color(.black.opacity(0.6)), lineWidth: 1)
            }
        }
    }

    /// Returns the picture, repeated in every direction.
    ///
    /// - Parameters:
    ///   - picture: The picture, whose pixels can be more or fewer than the game counts.
    ///   - camera: Where the view looks.
    ///   - size: The view's size.
    /// - Returns: The shading.
    private func shading(_ picture: CGImage, _ camera: UVCamera, _ size: CGSize) -> GraphicsContext.Shading {
        // An image's points are the game's pixels across. One that isn't in proportion is off by a little down.
        let image = Image(decorative: picture, scale: Double(picture.width) / camera.tile.x)
            .interpolation(camera.scale > 2 ? .none : .medium)
        return .tiledImage(image, origin: camera.point(of: .zero, in: size))
    }

    /// Darkens what lies beside the walls.
    ///
    /// - Parameters:
    ///   - context: What is drawn into.
    ///   - camera: Where the view looks.
    ///   - size: The view's size.
    private func drawWalls(in context: inout GraphicsContext, _ camera: UVCamera, _ size: CGSize) {
        guard !outline.walls.isEmpty else { return }
        var beside = Path(CGRect(origin: .zero, size: size))
        for wall in outline.walls { beside.addPath(path(wall, camera, size, isClosed: true)) }
        context.fill(beside, with: .color(.black.opacity(0.5)), style: FillStyle(eoFill: true))
    }

    /// Draws the grid, with the edges of the pictures stronger.
    ///
    /// - Parameters:
    ///   - context: What is drawn into.
    ///   - camera: Where the view looks.
    ///   - size: The view's size.
    ///   - parts: The number of parts of a picture.
    private func drawGrid(in context: inout GraphicsContext, _ camera: UVCamera, _ size: CGSize, parts: Int) {
        let low = camera.place(at: .zero, in: size)
        let high = camera.place(at: CGPoint(x: size.width, y: size.height), in: size)
        let isStrong = contrast == .increased
        for (parts, opacity) in [(parts, isStrong ? 0.6 : 0.25), (1, isStrong ? 1 : 0.6)] {
            var lines = Path()
            for axis in 0..<2 where camera.tile[axis] / Double(parts) >= Self.leastGap {
                for step in Self.lines(from: low[axis], to: high[axis], parts: parts) {
                    var place = low
                    place[axis] = Double(step) / Double(parts)
                    let start = camera.point(of: place, in: size)
                    lines.move(to: start)
                    lines.addLine(
                        to: axis == 0
                            ? CGPoint(x: start.x, y: size.height) : CGPoint(x: size.width, y: start.y))
                }
            }
            context.stroke(lines, with: .color(.white.opacity(opacity)), lineWidth: 1)
        }
    }

    /// Returns which lines of the grid are seen.
    ///
    /// - Parameters:
    ///   - low: The first place that is seen, in pictures.
    ///   - high: The last.
    ///   - parts: How many lines each picture has.
    /// - Returns: The numbers of the lines, counted from the picture's own corner. There is always one.
    static func lines(from low: Double, to high: Double, parts: Int) -> ClosedRange<Int> {
        // A texture can be shifted by more than an `Int` holds.
        let number = { (line: Double) in Int(Double.minimum(Double.maximum(line, -1e15), 1e15)) }
        let first = number((low * Double(parts)).rounded(.up))
        return first...max(first, number((high * Double(parts)).rounded(.down)))
    }

    /// Draws the edges of the walls and the lines of the curves.
    ///
    /// - Parameters:
    ///   - context: What is drawn into.
    ///   - camera: Where the view looks.
    ///   - size: The view's size.
    private func drawOutline(in context: inout GraphicsContext, _ camera: UVCamera, _ size: CGSize) {
        var lines = Path()
        for wall in outline.walls { lines.addPath(path(wall, camera, size, isClosed: true)) }
        for line in outline.nets { lines.addPath(path(line, camera, size, isClosed: false)) }
        stroke(lines, in: &context)
    }

    /// Draws a line that can be seen on every picture.
    ///
    /// - Parameters:
    ///   - path: The line.
    ///   - context: What is drawn into.
    private func stroke(_ path: Path, in context: inout GraphicsContext) {
        context.stroke(path, with: .color(.black.opacity(0.6)), lineWidth: 3.5)
        context.stroke(path, with: .color(.yellow), lineWidth: 1.5)
    }

    /// Returns the line through some places.
    ///
    /// - Parameters:
    ///   - places: The places on the picture.
    ///   - camera: Where the view looks.
    ///   - size: The view's size.
    ///   - isClosed: Whether it goes back to the first.
    /// - Returns: The line.
    private func path(
        _ places: [SIMD2<Double>], _ camera: UVCamera, _ size: CGSize, isClosed: Bool
    ) -> Path {
        Path { path in
            path.addLines(places.map { camera.point(of: $0, in: size) })
            if isClosed { path.closeSubpath() }
        }
    }
}
