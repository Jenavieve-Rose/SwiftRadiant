<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 3 audit: viewports

Run on 23 December 2026 against the working tree that becomes the commit `Phase 3: Viewports`.
Checklist: design doc 7.5 (S1–S11) and Phase 3's own items: Metal's checks stay silent, every control has a name for
VoiceOver and a keyboard path, and the window is compared with the approved mockups.

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3, on an Apple M4 Pro with a 120 Hz screen.

## Result

**Clean, after four fixes, with one result the owner accepted.** T3.2 asks for no missed refresh at 120 frames a
second. `cemetery` missed 6 of about 7,190 in a minute in one view and 5 in four, about as many as an empty room, and the
app was late with none of its frames. The owner accepted that on 23 December 2026. Both F.A.K.K.² maps still compile to
the bytes `fakktool` writes.

`Scripts/verify.sh` exits 0. The keyboard and VoiceOver work came after it. The checks, the warning-free builds, and
every test of the two modules that work touched (`RadiantInterface`, `RadiantEditor`) were run again on the final code,
optimised with Metal validation and under Thread Sanitizer.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | No `warning:` line from our code: the package in Debug and Release, the app in Debug, all `arm64`. `verify.sh` leaves out one line that SwiftPM prints about its own build graph for the bundle with the Metal library |
| S2 | Pass | `swift format lint --strict` prints nothing |
| S3 | Pass | None of the banned forms in the phase's 132 files. `unsafe` marks what lends bytes or drawables to Metal, and AppKit's `window` and `delegate` properties, which Swift counts as unsafe |
| S4 | Pass | Shapes, looks, cameras and rows are values; what goes wrong with a brush or a model is an enum or a typed error |
| S5 | Pass | Names read at the call site: `focus(on:)`, `setHidden(_:layer:)`, `move(by:in:adds:)` |
| S6 | Pass | Longest source file `MapScene.swift`, 277 lines; longest test file 250. No function over 40. `RadiantTech3Compiler` stays whole by decision R9; every other module is under 5,000 |
| S7 | Pass | `StillMalformedTests`: a sample of each new model format cut at every byte and with each byte changed gives an error or a model, never a crash |
| S8 | Pass, with exceptions | 239 tests. Nine compiler tests are skipped, as they run only with `--long`; the byte comparison below covers the compiler |
| S9 | Pass | Every new Swift, Metal and script file has the SPDX line. No binary file; no game's bytes |
| S10 | Pass | `check-imports.sh` passes. `check-upstream.sh`: 348 copied files, none changed upstream since |
| S11 | Pass | `check-game-gating.sh` passes: no view, tool or renderer names a game |

## Tests

The ids are those of the phase's plan; T3.1 and T3.2 are also the design doc's.

| Id | Result | Evidence |
| --- | --- | --- |
| T3.1 | Pass | `DrawingTests`: a small map gives the same picture every time, textured, flat and as wireframe. The three hashes are recorded for this graphics chip and macOS 27.3 |
| T3.2 | Accepted by the owner | `cemetery` in the running app, flying for a minute: 119.90 frames a second in one view and 119.92 in four, 0 frames late, but 6 and 5 refreshes missed. See Drawing speed |
| T3.3 | Pass | `EditorShapeTests.brushes`: on every F.A.K.K.² map, each face has the compiler's corners within 0.1 unit |
| T3.4 | Pass | `EditorShapeTests`: on the same maps, textures lie within 0.1 texel of the compiler's, and every point of a patch is one of the compiler's |
| T3.5 | Pass | `MapShapesTests.corpus`: all 484 maps on this Mac become shapes. Fewer than 1 brush in 200 encloses nothing, and each says why |
| T3.6 | Pass | `PickingTests`: random lines through a map find what a search of every triangle finds |
| T3.7 | Pass, with two refused | `StillRetailTests`, with the counts below; `EntityModelRetailTests`: every class whose game names a model shows it, with its pictures |
| T3.8 | Pass | `MapShapesTests` and `DrawingTests`: after an edit only the changed object is worked out, and shapes and picture equal those of a new start |
| T3.9 | Pass | In the running app: a map of each game opened, selected in, seen in one view and four, a layer hidden and locked, undone and saved. Saving with a hidden layer adds exactly the one line that says so. The owner flew, clicked and saved in their own test |
| Compiler | Pass | `parity.sh --game fakk2`, as shared shader code changed: `swamp1` 5,974,816 equal bytes, SHA-256 `249e10c8fece8c41…`; `homes2evil` 7,786,076, `ac59a26cb4f4fa41…` |

Models read:

| Kind | Loaded | Refused |
| --- | --- | --- |
| MDL (Quake) | 1,682 | 0 |
| Item boxes (Quake) | 68 | 2 |
| MD2 (Quake II) | 468 | 0 |
| MD3 (Quake III) | 643 | 0 |
| TIKI (F.A.K.K.²) | 847 | 0 |

The two are `b_shot2.bsp` and `b_splash.bsp` in the 2021 release's third mission pack. They use a newer format, BSP2,
and the error says so; both show as boxes.

## Drawing speed

One minute of flying in each, full window, 120 Hz, with no build or test running:

| Map | Views | Frames a second | Refreshes missed | Not asked for by macOS | Late | CPU, 99 in 100 / most | GPU, 99 in 100 / most |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Empty room | 1 | 119.93 | 4 | 3 | 0 | 0.44 / 1.38 ms | 0.85 / 3.06 ms |
| `cemetery` | 1 | 119.90 | 6 | 4 | 0 | 3.37 / 4.57 ms | 4.10 / 5.98 ms |
| `cemetery` | 4 | 119.92 | 5 | 4 | 0 | 2.57 / 3.61 ms | 7.24 / 9.67 ms |
| `ad_azad` | 1 | 119.93 | 4 | 3 | 1 | 1.67 / 9.71 ms | 4.76 / 5.81 ms |
| `ad_azad` | 4 | 119.93 | 4 | 3 | 0 | 1.64 / 1.84 ms | 7.42 / 10.38 ms |

- **Most of the misses are refreshes for which macOS asked the app for no frame.** An empty room has as many, so they don't
  come from how much is drawn. Their cause isn't known.
- **The slowest GPU frames in four views took longer than one refresh (8.3 ms),** though 99 in 100 didn't. None was shown
  late.
- **Earlier runs the same day were worse:** three of six in one view gave 94.8, 106.3 and 116.6 frames a second, also
  with no frame late. The reason isn't known.
- **6 to 8 frames in each run never reached the screen,** in the empty room too.
- **Opening:** `cemetery` had all its shapes and textures 0.27 s after its window began loading them, `ad_azad` 0.20 s.

## The interface

- **Metal's checks** (the API's and the shaders') say nothing in any test that draws.
- **VoiceOver.** The names the running app gives were listed for the main window with both panels open and something
  selected, the start panel and the Games window. Every control has one.
- **Keyboard.** Each command is in the menu bar. In the views, the keys fly, zoom and change the grid. In the Map panel,
  Command-F goes to the filter, the arrow keys go through the rows, Return zooms to one, and Escape gives the keys back
  to the map (`MapPanelKeyTests`, and tried in the running app).
- **Mockups.** The window, its pills and both panels match, in light and dark. What differs, on purpose:
  - Play, Compile and the texture browser are missing, as only controls that work are shown.
  - The Inspector has no Face tab until Phase 4, and there is no row of issues until Phase 5.
  - The Map panel hides and locks layers, not single objects.
  - The 3D view has no small axis marker.
- **AppKit** appears beyond the view that hosts Metal: the save panel, the question when a map is closed unsaved, and
  the window's title bar, which SwiftUI can't put inside a pill.

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | VoiceOver read the map's name menu twice, called the views "Map" like the panel, had no name for the filter and didn't offer hiding or locking a layer | Each is named once and for what it is, and layers have both actions |
| F-2 | The Map panel couldn't be used without a mouse | The keyboard path above |
| F-3 | Find Objects did nothing the first time, while the panel was still closed: the field was asked to take the keys before it was in the window | It is asked once it is there. `MapPanelKeyTests` failed before |
| F-4 | A shader defined twice in one script showed its first definition; the game uses the last | The owner chose the last for F.A.K.K.² (`Docs/BUGS.md`) |

## Notes for the owner

- **Four bugs in the original tools** were found and decided in this phase (`Docs/BUGS.md`). The compiler's output is
  unchanged by all four.
- **For Phase 5:** the issue list warns about each wall that the compiler will move.
- **BSP2** item boxes can be read when Phase 11 brings that format.
- **Drawing speed** is measured again in Phase 4, as the dips of the earlier runs are unexplained.
- **Pictures of recent maps** are kept in `~/Library/Caches/SwiftRadiant/MapPictures`.
