<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 4 audit: core editing

Run on 23 December 2026 against the working tree that becomes the commit `Phase 4: Core editing`.
Checklist: design doc 7.5 (S1–S11) and Phase 4's own items: every control has a name for VoiceOver and a keyboard path,
Metal's checks stay silent, and the window is compared with the approved mockups.

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3, on an Apple M4 Pro with a 120 Hz screen.

## Result

**Passed**, with three exceptions that the owner accepted: T4.2's door, T4.4's walls and T4.10's speed for 1,000
brushes.

The last `verify.sh` passed on 23 December 2026: 880 test runs in Debug, Release, with Metal's checks on, and under
Thread Sanitizer. At the owner's request it left out `DragSpeedTests`, which had last passed just before the fixes F-6
to F-16.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | Clean Debug and Release builds; warnings are errors |
| S2 | Pass | `swift format lint --strict` is silent |
| S3 | Pass | No unchecked concurrency, locks, forced casts or `try!` in the modules the phase changed. `print` only writes the speed report of `-MeasureDrawing` |
| S4 | Pass | Tools, drags, facts and settings are values and enums; an edit that can't be made is a typed error |
| S5 | Pass | Names read at the call site: `beginResize(_:isHigh:of:at:grid:)`, `finishClip(keepsBoth:)`, `replaceTexture(_:with:inSelection:)` |
| S6 | Pass | Files that had grown past 300 lines are split; five are between 302 and 319. No module but `RadiantTech3Compiler` (R9) is over 10,000 lines |
| S7 | Pass | The phase adds one reader, for pasted text: text that isn't a map is refused (`ClipboardTests`) |
| S8 | Pass | No failure, no data race, and one skip: a speed test that only runs optimised, where it passed |
| S9 | Pass | Every Swift, Metal, Python and script file has the SPDX line; no game's bytes |
| S10 | Pass | `check-imports.sh`: Apple frameworks only. `check-upstream.sh`: 348 files match; four in `RadiantModels` changed in SwiftF.A.K.K.² for the game's renderer, and Phase 12 decides on them |
| S11 | Pass | `check-game-gating.sh`: no view or tool names a game |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T4.1 | Pass | `EditorToolsTests`, `ShapingToolsTests`, `FaceToolsTests` for each game's format; `ViewportInputTests` with real mouse and key events |
| T4.2 | Accepted by the owner | The owner built a closed room by hand in the running app, with a light and a player start: it compiles without a leak, and with its ceiling taken off the compiler reports one. It has no door. `BuiltRoomTests` builds two rooms with a door, lights and a player start with the same tools, and compiles them without a leak; the owner accepted that for the door on 23 December 2026 |
| T4.3 | Pass | `EditedShapeTests`: every brush of every F.A.K.K.² map, moved, turned, flipped and cut, is the shape the compiler builds, within 0.1 unit |
| T4.4 | Pass, with the exception the owner accepted | `EditedShapeTests`: moves, flips and quarter turns keep every place within half a texel, but for walls that the oldest format can't hold: 220 in quarter turns, 4 in flips, 5 in moves. See Turned textures |
| T4.5 | Pass | `BrushEditingTests`: 2,195 Quake and 793 Quake II brushes, none refused; whole corners move a shape by 0.02 units as a rule and by less than 0.16 in 99 of 100 |
| T4.6 | Pass | `EditorToolsTests`: 10,000 random drags (2,500 for each game) with undo never break a brush, and undoing all gives the first file's bytes, for each game |
| T4.7 | Pass | `TextureBrowserTests`: every texture of the four games shows, or says why not |
| T4.8 | Pass | `EntityToolsTests`: untouched keys keep their order and bytes, two entities change at once, and every key and flag of every definition has a control |
| T4.9 | Pass | `ClipboardTests`; TrenchBroom pasted 22 brushes, 6 patches and 3 entities copied from `cemetery` |
| T4.10 | Accepted by the owner | 1 and 100 brushes are within the limit, 1,000 aren't: 14.5 ms, accepted on 23 December 2026. See Dragging speed |
| Compiler | Pass | `parity.sh --game fakk2`: `swamp1` and `homes2evil` equal `fakktool`'s bytes |

## Turned textures

The oldest format of F.A.K.K.² and Quake III has no way to write some textures on sloped walls. After a turn by an angle
that isn't a quarter, a texture on such a wall slides by up to 440 texels (`cliff1`), 313 (`fakkhouse`) and 277
(`swamp1`). The shape of the wall is right. The editor points such walls out when it happens and never tilts them.

## Dragging speed

Dragging in `cemetery` on screen, on mains power at 120 Hz, from a step of the pointer until it is shown:

| Brushes | Usual | Limit in the plan |
| --- | --- | --- |
| 1 | 5.8 ms | 8.3 ms |
| 100 | 7.0 ms | 8.3 ms |
| 1,000 | 14.5 ms | 8.3 ms |

Flying gives 119.7 frames a second. Before the views stopped working out the selection's facts at every step, the three
were 23, 25 and 46 ms.

## The interface

- **The owner's three looks** passed on 23 December 2026. The third was with a room of their own.
- **What differs from the mockups, on purpose:** the top bar is the system's toolbar, as Apple's guidelines ask; the
  selection's buttons are one Actions menu; the Tools menu is called Brush.
- **Not checked with the settings on:** Reduce Motion, Reduce Transparency and Increase Contrast, as the owner doesn't
  want their Mac's settings changed for it. Also not checked: full screen, and whether the clear glass follows the
  system's Liquid Glass slider.
- **VoiceOver:** the running app's window was read through the accessibility interface with all three panels open. All
  146 controls have a name; the only parts without one are the system's own scroll bar arrows. VoiceOver itself wasn't
  turned on.
- **Keyboard:** every tool, flip and texture command, the views and the panels are in the menus. The Map panel is worked
  with the arrow keys, Return and Escape (`MapPanelKeyTests`).
- **On screen after the last fixes:** the three panels, an entity's keys, a face's settings and the browser's textures,
  entities and models. The new message in Replace Texture (F-15) wasn't looked at.

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | A new map was an empty dark view in which nothing could be drawn: the viewer stood on the floor and looked level, and the 3D view had no grid. Found by the owner | The viewer starts above the floor, the floor has a grid with the Draw tool and in an empty map, and a hint says what to do (`ViewportInputTests`, `DrawingTests`) |
| F-2 | Each step of a drag made menus and texts work out the selection's facts again | They read the state from before the drag |
| F-3 | The hidden parts of selected lines weren't drawn since Phase 3 | They show at 35% |
| F-4 | The size labels of a small object covered each other | Labels that would overlap are left out |
| F-5 | The speed tests failed when other tests ran beside them | `verify.sh` runs them by themselves |
| F-6 | A click on a brush in a layer or group selected the whole layer or group, so Delete, Cut or a move took all of it, also what wasn't highlighted | The brush is selected by itself, as everywhere else in the editor (`ContainerTests`) |
| F-7 | Select Same Class could select layers and groups | They are left out |
| F-8 | Quitting could lose an edit: one made while another map's question was open, or a value still being typed | Typed values are taken over first, and a map edited after its answer is asked about again (`WindowModelTests`) |
| F-9 | With the default layer hidden or locked, what was drawn, pasted or added couldn't be seen or selected | The layer is shown and unlocked in the same undo step |
| F-10 | While textures loaded, a typed position or size, or a flip, began from an old box and gave a wrong place | It begins from the newest map |
| F-11 | Hiding one brush of a door left the door selectable, so Delete took the hidden brush too | The door is hidden as a whole |
| F-12 | A cut could delete a brush whose sides can't be worked out | Such a brush stays as it is |
| F-13 | Spawn flags followed by other text (`12.0`) read as 0, and setting one erased the others | They are read as the games read them |
| F-14 | Copy Texture from a Quake II face without flags left the other face's own flags | It gets those of the texture |
| F-15 | Replace Texture closed as if it had worked when a map can't hold the new name | It says so |
| F-16 | Late results: a texture still loading could land on what was selected next, and a light colour likewise; a typed value could go to the copy after Duplicate or Paste | Each goes to what it was chosen for, or is dropped |

F-6 to F-16 were found by a separate review of the whole phase, and each was checked in the code. F-6 to F-15 have a
test that failed before the fix, except for the message in F-15's window; F-16 has none.

## Known and left

- Undo during an unfinished tool action ends the action and also takes back the last change. Redo brings that back.
- Replace Texture in the whole map also changes hidden and locked objects.
- Undo in a text field can't be chosen from the menu while the map itself has nothing to undo.
- Some commands are enabled when they have nothing to act on, such as Fit with only a light selected.
- The Inspector and the Map panel still work something out at each step of a drag. The speeds above include that.

## Notes for the owner

- **Two bugs of id's tools** were found and decided (`Docs/BUGS.md`): fractional corners in Quake and Quake II, and Fit
  on turned textures.
- **Compiling and Play from the app** come in Phase 6. Until then `radianttool compile` does it.
- **For Phase 5:** the issue list names walls whose texture slid.
