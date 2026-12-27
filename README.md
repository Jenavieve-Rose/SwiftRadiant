<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# SwiftRadiant

SwiftRadiant is a level editor for Apple Silicon Macs with the map compilers built in. It is being written in
Swift 6.4, SwiftUI and Metal 4, for six games:

- Heavy Metal: F.A.K.K.²
- Quake III Arena
- Quake II
- Quake
- American McGee's Alice
- Star Trek: Elite Force II

You choose a game, and the app offers what that game can use: its textures or shaders, curved patches, terrain,
entities, models and compile stages.

## Where it stands

You can build a map for the first four games. The window is the map itself: textured in 3D, or as lines from the top,
front and side, in one view or four. You draw brushes, move, resize, turn, flip and cut them, and put textures on their
faces. You add entities and models from a browser with pictures, and set their keys, options and targets. Copied objects
paste into other editors as text, and every change can be undone. You also edit corners and edges, hollow and combine
brushes, shape curved patches, and keep order with layers, groups and a list of problems.

F.A.K.K.² maps can be compiled and played from the app; the other games' compilers come later. The F.A.K.K.² compiler
writes the same bytes as SwiftF.A.K.K.²'s, which reproduces the geometry and light of two of the game's own maps bit
for bit.

[Docs/DesignDoc.html](Docs/DesignDoc.html) holds the plan. Version 0.1 makes and plays F.A.K.K.² maps, 0.9
covers the first four games, and 1.0 covers all six.

## Look at a map

```bash
xcodebuild -project SwiftRadiant.xcodeproj -scheme SwiftRadiant -configuration Release -derivedDataPath build/app build
open build/app/Build/Products/Release/SwiftRadiant.app
```

Set up a game, then open a map. Hold the right mouse button to look around, and fly with W, A, S, D, E and Q. Z zooms
to what is selected, and Command-5 switches between one view and four. Command-F finds an object by its class or name:
the arrow keys go through what it finds, Return zooms to one, and Escape goes back to the map.

The Brush menu lists every tool with its key.

## Compile and play a map

In the app, Command-B compiles the open map and Command-R plays it, compiling first when something changed. The first
time you play, it asks for the game's app, which you can change in the Games window. The compiled map goes into the
game's `maps` folder; SwiftRadiant asks before it replaces one that it didn't make. If the map leaks, Command-L goes to
the leak.

You can also compile from the command line. You need macOS 27, Swift 6.4 and your own copy of the game.

```bash
swift run --package-path Engine -c release radianttool compile --game fakk2 mymap.map -data "/path/to/FAKK2/fakk"
```

`-fastvis` makes a quick visibility pass, `-noextra` leaves out the extra light samples, and `-fixbugs` fixes known
bugs of the original compilers, which are listed in [Docs/BUGS.md](Docs/BUGS.md). Run `compile` alone to see
every switch.

## Look into a game

```bash
swift run --package-path Engine -c release radianttool entities --game quake2 -data "/path/to/Quake2" func_door
```

`list` names every file of a game, `texture` describes a texture or writes it as a PNG, and `entities` describes what
a map can hold. The games are `fakk2`, `quake3`, `quake2` and `quake`; `-addon` opens a mission pack or mod with one.

## Check a map

```bash
swift run --package-path Engine -c release radianttool map check --game quake2 "/path/to/maps"
```

`check` opens every map in a folder and makes sure that SwiftRadiant would save it byte for byte; it writes nothing.
`info` says what is in one map: its format, brushes, patches, layers and entities.

## Work on it

| Command | What it does |
| --- | --- |
| `Scripts/verify.sh` | Every check, clean Debug and Release builds, and the current phase's tests |
| `Scripts/parity.sh --game fakk2` | Compiles two maps with SwiftRadiant and with the original, and compares the bytes |
| `xcodegen generate` | Makes the Xcode project again after `project.yml` changes |

Tests that need a game's files look for `Heavy Metal - FAKK 2/fakk`, `Map Sources` and `Example Maps` beside this
repository, or at `SWIFTRADIANT_FAKK2_DATA`, `SWIFTRADIANT_MAP_SOURCES` and `SWIFTRADIANT_EXAMPLES`. Without them
those tests are skipped.

## Credits and licence

SwiftRadiant is free software under the GNU General Public License, version 2 or later ([LICENSE](LICENSE)). Its
compilers are translations of id Software's map tools, released under the same licence. [NOTICE](NOTICE) gives the
details, and [Docs/UPSTREAM.md](Docs/UPSTREAM.md) lists every file that came from another project. No game's data
is included.
