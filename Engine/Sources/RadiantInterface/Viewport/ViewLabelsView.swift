// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGeometry
import SwiftUI

/// Shows ``ViewLabels`` over the map: the numbers and the handles.
struct ViewLabelsView: View {
    /// The numbers.
    let labels: ViewLabels

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            rings
            cutLines
            clipNumbers
            netLines
            cornerDots(chosen: false)
            cornerDots(chosen: true)
            ForEach(labels.handles) { handle in
                Circle()
                    .fill(.white)
                    .stroke(.black.opacity(0.6), lineWidth: 1)
                    .frame(width: 10, height: 10)
                    .position(handle.place)
            }
            ForEach(Array(labels.marks.enumerated()), id: \.offset) { _, place in
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 17))
                    .shadow(radius: 2)
                    .position(place)
            }
            ForEach(labels.labels) { label in
                Text(label.length.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)))
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.72), in: .capsule)
                    .fixedSize()
                    .position(label.place)
            }
        }
        .allowsHitTesting(false)
        // The text at the bottom says the size in one piece.
        .accessibilityHidden(true)
    }

    /// The rings to turn the selection with.
    private var rings: some View {
        ForEach(labels.rings) { ring in
            Path { $0.addLines(ring.points) }
                .stroke(.black.opacity(0.5), lineWidth: 4)
                .overlay { Path { $0.addLines(ring.points) }.stroke(color(of: ring.axis), lineWidth: 2) }
        }
    }

    /// The lines of a cut, in each view that shows its points.
    private var cutLines: some View {
        ForEach(Array(Set(labels.clipPoints.map(\.view))).sorted(), id: \.self) { view in
            let line = Path { path in
                path.addLines(labels.clipPoints.filter { $0.view == view }.map(\.place))
            }
            line.stroke(.black.opacity(0.5), lineWidth: 4)
            line.stroke(.yellow, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
    }

    /// The numbers on the points of a cut.
    private var clipNumbers: some View {
        ForEach(labels.clipPoints) { point in
            Text("\(point.index + 1)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 18, height: 18)
                .background(.yellow, in: .circle)
                .position(point.place)
        }
    }

    /// The lines between the points of curves, as one outline.
    private var netLines: some View {
        let path = Path { path in
            for line in labels.nets { path.addLines(line) }
        }
        return path.stroke(.black.opacity(0.5), lineWidth: 2.5).overlay {
            path.stroke(.white.opacity(0.8), lineWidth: 1)
        }
    }

    /// The dots on corners, and the squares on edges.
    ///
    /// They are one outline, as there can be thousands.
    ///
    /// - Parameter isChosen: Whether those that were chosen are drawn, or the others.
    /// - Returns: The dots.
    private func cornerDots(chosen isChosen: Bool) -> some View {
        let dots = labels.corners.filter { $0.isChosen == isChosen }
        let path = Path { path in
            for dot in dots {
                let box = CGRect(x: dot.place.x - 4, y: dot.place.y - 4, width: 8, height: 8)
                if dot.handle.second == nil { path.addEllipse(in: box) } else { path.addRect(box) }
            }
        }
        return path.fill(isChosen ? .yellow : .white).stroke(.black.opacity(0.7), lineWidth: 1)
    }

    /// Returns the colour of an axis, as editors have long shown them.
    ///
    /// - Parameter axis: The axis.
    /// - Returns: Red, green or blue.
    private func color(of axis: MapAxis) -> Color {
        switch axis {
        case .x: .red
        case .y: .green
        case .z: Color(red: 0.35, green: 0.6, blue: 1)
        }
    }
}
