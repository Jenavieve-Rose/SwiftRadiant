// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_SetTexture and FindReplaceTextures, id's q3radiant/SELECT.CPP; SetFaceTexdef, id's
// q3radiant/Brush.cpp
import RadiantMap

/// What a texture brings to a face.
public struct TextureFacts: Equatable, Sendable {
    /// The picture's width and height in pixels.
    public var size: SIMD2<Double>

    /// The surface flags it gives.
    public var surfaceFlags: UInt32

    /// The content flags it gives.
    public var contentFlags: UInt32

    /// The amount of light it says a face gives off.
    public var value: Int32

    /// Whether Subtract leaves brushes with it whole.
    public var forbidsCarving: Bool

    /// Creates the facts, or without anything those of a texture that nobody knows.
    ///
    /// - Parameters:
    ///   - size: The picture's width and height in pixels.
    ///   - surfaceFlags: The surface flags it gives.
    ///   - contentFlags: The content flags it gives.
    ///   - value: The amount of light it says a face gives off.
    ///   - forbidsCarving: Whether Subtract leaves brushes with it whole.
    public init(
        size: SIMD2<Double> = [64, 64], surfaceFlags: UInt32 = 0, contentFlags: UInt32 = 0, value: Int32 = 0,
        forbidsCarving: Bool = false
    ) {
        self.size = size
        self.surfaceFlags = surfaceFlags
        self.contentFlags = contentFlags
        self.value = value
        self.forbidsCarving = forbidsCarving
    }
}

/// A number that some games let a mapper set on a face.
public enum FaceSetting: CaseIterable, Hashable, Sendable {
    /// The units of the wall for each pixel of its lightmap.
    case density

    /// How finely a curve is divided.
    case subdivision

    /// The light the face gives off.
    case light
}

extension TextureFacts {
    /// The flags of a face that has only what its texture gives.
    var flags: MapSurfaceFlags {
        MapSurfaceFlags(
            contents: Int32(bitPattern: contentFlags), surfaceFlags: Int32(bitPattern: surfaceFlags), value: value)
    }
}

extension FaceSetting {
    /// The name of a change to it, as the Edit menu shows it.
    var changeName: String {
        switch self {
        case .density: "Change Lightmap Density"
        case .subdivision: "Change Subdivision"
        case .light: "Change Light"
        }
    }
}

extension [MapSurfaceSetting] {
    /// Returns one of the numbers.
    ///
    /// - Parameter setting: Which one.
    /// - Returns: The number, or `nil` when the face doesn't have it.
    func value(of setting: FaceSetting) -> Double? {
        for entry in self {
            switch (entry, setting) {
            case (.density(let value), .density), (.subdivisions(let value), .subdivision), (.light(let value), .light):
                return value
            default: continue
            }
        }
        return nil
    }

    /// Sets one of the numbers, or takes it away.
    ///
    /// - Parameters:
    ///   - setting: Which one.
    ///   - value: The number, or `nil` to take it away.
    mutating func set(_ setting: FaceSetting, to value: Double?) {
        let place = firstIndex { [$0].value(of: setting) != nil }
        let new = value.map { value -> MapSurfaceSetting in
            switch setting {
            case .density: .density(value)
            case .subdivision: .subdivisions(value)
            case .light: .light(value)
            }
        }
        replace(at: place, with: new)
    }

    /// Puts a setting in the place of another, or at the end.
    ///
    /// - Parameters:
    ///   - place: The other's position, or `nil` when there is none.
    ///   - new: The setting, or `nil` to take the other away.
    mutating func replace(at place: Int?, with new: MapSurfaceSetting?) {
        switch (place, new) {
        case (let place?, let new?): self[place] = new
        case (let place?, nil): remove(at: place)
        case (nil, let new?): append(new)
        case (nil, nil): break
        }
    }
}
