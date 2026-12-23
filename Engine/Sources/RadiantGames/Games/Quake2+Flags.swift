// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SURF_*` and `CONTENTS_*`, Quake II's qcommon/qfiles.h

extension GameProfile {
    /// Quake II's surface flags.
    static let quake2SurfaceFlags = [
        FlagDefinition(0x1, "light", "The face gives off light, as much as its value says."),
        FlagDefinition(0x2, "slick", "Players slide on it."),
        FlagDefinition(0x4, "sky", "The sky shows in its place."),
        FlagDefinition(0x8, "warp", "It ripples like water."),
        FlagDefinition(0x10, "trans33", "It is one third opaque.", opacity: 0.33),
        FlagDefinition(0x20, "trans66", "It is two thirds opaque.", opacity: 0.66),
        FlagDefinition(0x40, "flowing", "Its texture scrolls."),
        FlagDefinition(0x80, "nodraw", "It is never drawn."),
        FlagDefinition(0x100, "hint", "The compiler divides the map along it first."),
        FlagDefinition(0x200, "skip", "The compiler ignores it, so a hint brush needs only one hint face."),
    ]

    /// Quake II's content flags that a brush can have.
    static let quake2ContentFlags = [
        FlagDefinition(0x1, "solid", "Nothing can enter it."),
        FlagDefinition(0x2, "window", "It is solid but can be seen through."),
        FlagDefinition(0x4, "aux", "The game gives it no meaning."),
        FlagDefinition(0x8, "lava", "It is lava, which burns."),
        FlagDefinition(0x10, "slime", "It is slime, which hurts."),
        FlagDefinition(0x20, "water", "It is water."),
        FlagDefinition(0x40, "mist", "It can be walked through and seen through."),
        FlagDefinition(0x8000, "areaportal", "It divides areas that a door can hide from each other."),
        FlagDefinition(0x1_0000, "playerclip", "It stops players."),
        FlagDefinition(0x2_0000, "monsterclip", "It stops monsters."),
        FlagDefinition(0x4_0000, "current_0", "It pushes east."),
        FlagDefinition(0x8_0000, "current_90", "It pushes north."),
        FlagDefinition(0x10_0000, "current_180", "It pushes west."),
        FlagDefinition(0x20_0000, "current_270", "It pushes south."),
        FlagDefinition(0x40_0000, "current_up", "It pushes up."),
        FlagDefinition(0x80_0000, "current_down", "It pushes down."),
        FlagDefinition(0x100_0000, "origin", "Its middle is the point its entity turns around."),
        FlagDefinition(0x800_0000, "detail", "It is left out of the visibility calculation."),
        FlagDefinition(0x1000_0000, "translucent", "It can be seen through."),
        FlagDefinition(0x2000_0000, "ladder", "It can be climbed."),
    ]
}
