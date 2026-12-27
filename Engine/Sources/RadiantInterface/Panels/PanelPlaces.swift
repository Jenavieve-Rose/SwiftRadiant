// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// A panel that floats over the map.
enum PanelKind: String, CaseIterable, Codable {
    /// The list of the map's objects and issues.
    case map

    /// The UV editor.
    case uv

    /// The compiler's settings, progress and messages.
    case compile

    /// The keys and sizes of what is selected.
    case inspector

    /// The game's textures, entities, models and sounds.
    case browser

    /// The panel's title.
    var title: LocalizedStringKey {
        switch self {
        case .map: "Map"
        case .uv: "UV Editor"
        case .compile: "Compile"
        case .inspector: "Inspector"
        case .browser: "Browser"
        }
    }

    /// The panel's width, where there is room for it.
    var width: CGFloat {
        switch self {
        case .map: MapPanel.width
        case .uv: UVPanel.width
        case .compile: CompilePanel.width
        case .inspector: InspectorPanel.width
        case .browser: BrowserPanel.width
        }
    }
}

/// Where the user put a panel: its distances from the nearest sides of the window.
///
/// So a panel near the right side stays there when the window gets wider.
///
/// ```swift
/// let place = PanelPlace(of: frame, in: area)
/// let origin = place.origin(of: frame.size, in: largerArea)
/// ```
struct PanelPlace: Codable, Equatable {
    /// The least height that a panel gets when its place leaves it less, if the window has it.
    private static let leastHeight: CGFloat = 240

    /// Whether ``x`` counts from the right side.
    private let isTrailing: Bool

    /// Whether ``y`` counts from the lower side.
    private let isBottom: Bool

    /// The distance from the left or the right side, in points.
    private let x: CGFloat

    /// The distance from the upper or the lower side, in points.
    private let y: CGFloat

    /// Creates the place of a panel.
    ///
    /// - Parameters:
    ///   - frame: The panel's frame.
    ///   - area: The room for panels in the window.
    init(of frame: CGRect, in area: CGSize) {
        let (right, bottom) = (area.width - frame.maxX, area.height - frame.maxY)
        (isTrailing, isBottom) = (right < frame.minX, bottom < frame.minY)
        x = isTrailing ? right : frame.minX
        y = isBottom ? bottom : frame.minY
    }

    /// Returns how high the panel can be.
    ///
    /// - Parameter area: The room for panels in the window.
    /// - Returns: The height from the panel's place to the other side of the window.
    func room(in area: CGSize) -> CGFloat { max(area.height - y, min(area.height, Self.leastHeight)) }

    /// Returns where the panel begins.
    ///
    /// - Parameters:
    ///   - size: The panel's size.
    ///   - area: The room for panels in the window.
    /// - Returns: The upper left corner, moved into the window when it would be outside.
    func origin(of size: CGSize, in area: CGSize) -> CGPoint {
        let point = CGPoint(
            x: isTrailing ? area.width - x - size.width : x, y: isBottom ? area.height - y - size.height : y)
        return Self.inside(point, size: size, area: area)
    }

    /// Returns the nearest point at which a panel is in the window.
    ///
    /// - Parameters:
    ///   - point: The panel's upper left corner.
    ///   - size: The panel's size.
    ///   - area: The room for panels in the window.
    /// - Returns: The corner. A panel that is larger than the window keeps its title and left side in it.
    static func inside(_ point: CGPoint, size: CGSize, area: CGSize) -> CGPoint {
        CGPoint(
            x: max(0, min(point.x, area.width - size.width)), y: max(0, min(point.y, area.height - size.height)))
    }
}

/// The places of the panels that the user moved, which the app remembers for every window.
///
/// ```swift
/// places.all[.browser] = PanelPlace(of: frame, in: area)
/// places.reset()
/// ```
@MainActor
@Observable
final class PanelPlaces {
    /// Where the places are kept.
    static let key = "PanelPlaces"

    /// The place of each panel that was moved.
    var all: [PanelKind: PanelPlace] {
        didSet {
            guard all != oldValue else { return }
            let named = Dictionary(uniqueKeysWithValues: all.map { ($0.key.rawValue, $0.value) })
            defaults?.set(all.isEmpty ? nil : try? JSONEncoder().encode(named), forKey: Self.key)
        }
    }

    /// Where everything is kept, or `nil` when nothing is remembered.
    @ObservationIgnored private let defaults: UserDefaults?

    /// Reads the places.
    ///
    /// - Parameter defaults: Where they are kept, or `nil` to remember nothing.
    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        let named = defaults?.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: PanelPlace].self, from: $0) }
        let places = (named ?? [:]).compactMap { name, place in PanelKind(rawValue: name).map { ($0, place) } }
        all = Dictionary(uniqueKeysWithValues: places)
    }

    /// Whether any panel was moved.
    var hasMoved: Bool { !all.isEmpty }

    /// Puts every panel back to where it is at first.
    func reset() { all = [:] }
}

/// A panel that is being dragged.
struct PanelDrag: Equatable {
    /// The panel.
    let kind: PanelKind

    /// Where it is now.
    let frame: CGRect
}
