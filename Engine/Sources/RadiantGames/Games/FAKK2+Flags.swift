// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SURF_*` and `CONTENTS_*` in Ritual's `surfaceflags.h`

extension GameProfile {
    /// F.A.K.K.²'s surface flags, by their `surfaceparm` keywords.
    static let fakk2SurfaceFlags = [
        FlagDefinition(1 << 0, "nodamage", "Falling on it never hurts."),
        FlagDefinition(1 << 1, "slick", "Players slide on it."),
        FlagDefinition(1 << 2, "sky", "The sky shows in its place."),
        FlagDefinition(1 << 3, "ladder", "It can be climbed."),
        FlagDefinition(1 << 4, "noimpact", "Missiles vanish on it without exploding."),
        FlagDefinition(1 << 5, "nomarks", "Shots leave no marks on it."),
        FlagDefinition(1 << 6, "castshadow", "It casts a shadow even when it isn't drawn."),
        FlagDefinition(1 << 7, "nodraw", "It is never drawn."),
        FlagDefinition(1 << 10, "nolightmap", "It gets no lightmap."),
        FlagDefinition(1 << 11, "alphashadow", "Its shadow has the holes of its texture."),
        FlagDefinition(1 << 13, "nosteps", "Footsteps on it are silent."),
        FlagDefinition(1 << 14, "nonsolid", "Nothing collides with it."),
        FlagDefinition(1 << 15, "ricochet", "Shots bounce off it."),
        FlagDefinition(1 << 16, "wood", "It is wood."),
        FlagDefinition(1 << 17, "metal", "It is metal."),
        FlagDefinition(1 << 18, "rock", "It is stone."),
        FlagDefinition(1 << 19, "dirt", "It is dirt."),
        FlagDefinition(1 << 20, "grill", "It is a metal grill."),
        FlagDefinition(1 << 21, "organic", "It is grass or soft earth."),
        FlagDefinition(1 << 22, "squishy", "It is mud or flesh."),
        FlagDefinition(1 << 23, "nodlight", "Moving lights don't show on it."),
        FlagDefinition(1 << 24, "hint", "The compiler divides the map along it first."),
    ]

    /// F.A.K.K.²'s content flags that a shader can give, by their `surfaceparm` keywords.
    static let fakk2ContentFlags = [
        FlagDefinition(1 << 0, "solid", "Nothing can enter it."),
        FlagDefinition(1 << 3, "lava", "It is lava, which burns."),
        FlagDefinition(1 << 4, "slime", "It is slime, which hurts."),
        FlagDefinition(1 << 5, "water", "It is water."),
        FlagDefinition(1 << 6, "fog", "It is fog."),
        FlagDefinition(1 << 15, "areaportal", "It divides areas that a door can hide from each other."),
        FlagDefinition(1 << 16, "playerclip", "It stops players."),
        FlagDefinition(1 << 17, "monsterclip", "It stops monsters."),
        FlagDefinition(1 << 18, "cameraclip", "It stops the camera."),
        FlagDefinition(1 << 19, "weaponclip", "It stops shots and other attacks."),
        FlagDefinition(1 << 24, "origin", "Its middle is the point its entity turns around."),
        FlagDefinition(1 << 27, "detail", "It is left out of the visibility calculation."),
        FlagDefinition(1 << 28, "structural", "It takes part in the visibility calculation."),
        FlagDefinition(1 << 29, "trans", "Surfaces inside it are kept."),
        FlagDefinition(1 << 31, "nodrop", "Items and bodies that fall into it vanish."),
    ]
}
