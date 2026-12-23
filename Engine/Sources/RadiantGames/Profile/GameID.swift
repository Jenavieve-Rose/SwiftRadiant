// SPDX-License-Identifier: GPL-2.0-or-later

/// A game SwiftRadiant makes maps for.
///
/// It is only a name: what the game can do is in its ``GameProfile``, and views and tools ask the profile, never
/// which game this is. The raw value is what `radianttool --game` takes and what settings store. Alice and Elite
/// Force II join when their Swift ports can load a map.
///
/// ```swift
/// let game = GameID(rawValue: "quake3")
/// ```
public enum GameID: String, CaseIterable, Codable, Hashable, Sendable {
    /// Heavy Metal: F.A.K.K.².
    case fakk2

    /// Quake III Arena.
    case quake3

    /// Quake II.
    case quake2

    /// Quake.
    case quake
}
