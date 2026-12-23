// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SURF_*` and `CONTENTS_*`, id's code/game/surfaceflags.h, and the keywords of `infoParms`, id's
// q3map/shaders.c

extension GameProfile {
    /// Quake III's surface flags, by their `surfaceparm` keywords.
    static let quake3SurfaceFlags = [
        FlagDefinition(0x1, "nodamage", "Falling on it never hurts."),
        FlagDefinition(0x2, "slick", "Players slide on it."),
        FlagDefinition(0x4, "sky", "The sky shows in its place."),
        FlagDefinition(0x8, "ladder", "It can be climbed."),
        FlagDefinition(0x10, "noimpact", "Missiles vanish on it without exploding."),
        FlagDefinition(0x20, "nomarks", "Shots leave no marks on it."),
        FlagDefinition(0x40, "flesh", "It sounds and splashes like flesh."),
        FlagDefinition(0x80, "nodraw", "It is never drawn."),
        FlagDefinition(0x100, "hint", "The compiler divides the map along it first."),
        FlagDefinition(0x400, "nolightmap", "It gets no lightmap."),
        FlagDefinition(0x800, "pointlight", "It is lit at its corners instead of by a lightmap."),
        FlagDefinition(0x1000, "metalsteps", "Footsteps on it clank."),
        FlagDefinition(0x2000, "nosteps", "Footsteps on it are silent."),
        FlagDefinition(0x4000, "nonsolid", "Nothing collides with it."),
        FlagDefinition(0x8000, "lightfilter", "Light that passes through it takes its colour."),
        FlagDefinition(0x1_0000, "alphashadow", "Its shadow has the holes of its texture."),
        FlagDefinition(0x2_0000, "nodlight", "Moving lights don't show on it."),
        FlagDefinition(0x4_0000, "dust", "Walking on it raises dust."),
    ]

    /// Quake III's content flags that a shader can give, by their `surfaceparm` keywords.
    static let quake3ContentFlags = [
        FlagDefinition(0x8, "lava", "It is lava, which burns."),
        FlagDefinition(0x10, "slime", "It is slime, which hurts."),
        FlagDefinition(0x20, "water", "It is water."),
        FlagDefinition(0x40, "fog", "It is fog."),
        FlagDefinition(0x200, "nobotclip", "Bots ignore it when they plan where they can stand."),
        FlagDefinition(0x8000, "areaportal", "It divides areas that a door can hide from each other."),
        FlagDefinition(0x1_0000, "playerclip", "It stops players."),
        FlagDefinition(0x2_0000, "monsterclip", "It stops monsters."),
        FlagDefinition(0x10_0000, "clusterportal", "It divides the map into parts that bots plan separately."),
        FlagDefinition(0x20_0000, "donotenter", "Bots avoid it."),
        FlagDefinition(0x40_0000, "botclip", "It stops bots."),
        FlagDefinition(0x100_0000, "origin", "Its middle is the point its entity turns around."),
        FlagDefinition(0x800_0000, "detail", "It is left out of the visibility calculation."),
        FlagDefinition(0x1000_0000, "structural", "It takes part in the visibility calculation."),
        FlagDefinition(0x2000_0000, "trans", "Surfaces inside it are kept."),
        FlagDefinition(0x8000_0000, "nodrop", "Items and bodies that fall into it vanish."),
    ]
}
