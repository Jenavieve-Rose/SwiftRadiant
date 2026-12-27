<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 6 audit: compile and play (version 0.1)

Run on 26 and 27 December 2026 against the working tree that becomes the commit `Phase 6: Compile and play`.
Checklist: design doc 7.5 (S1–S11) and Phase 6's own tests, T6.1 to T6.10 of the plan.

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3, on an Apple M4 Pro with a 120 Hz screen.

## Result

**Passed.** `verify.sh` ran on 27 December 2026 with clean Debug and Release builds without a warning of ours. The phase's
217 tests passed optimised with Metal's checks on, and three tests of speed by themselves; 218 passed under Thread
Sanitizer. Three long tests of the compiler's light, which only `--long` runs, were left out; T6.4 compares the light of
two whole maps. Before that run, two separate reviews had found 27 defects, which are fixed (see "Found and
fixed").

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | Clean Debug and Release builds; warnings are errors |
| S2 | Pass | `swift format lint --strict` is silent |
| S3 | Pass | No unchecked concurrency, forced casts or `try!` in the files the phase changed |
| S4 | Pass | Stages, results, programs and the link to a running game are values and enums. What can't be done gives its reason (`MapCompileError`, `GameProgram`'s and `GameLauncher`'s problems) |
| S5 | Pass | Names read at the call site: `changes(in:)`, `follow(while:)`, `frames(of:)` |
| S6 | Pass, with a note | Seven files are over 300 lines: `EditorSession` (362), `GameLibrary` (354), `MapScene` (346), `MapWindowModel` (339), `ViewportRenderer` (326), `CompilePanel` (309) and `WelcomeWindow` (308). Two test files are too |
| S7 | Pass | What is read from outside is checked: the settings, the record of written files, the recovered copies and the panels' places are left out when they are damaged; the game's answer is one number |
| S8 | Pass | No data race. All tests pass, as told under Result. Under Thread Sanitizer only the tests of speed are left out |
| S9 | Pass | Every Swift, Metal, Python and script file has the SPDX line; no game's bytes |
| S10 | Pass | `check-imports.sh`: Apple frameworks only |
| S11 | Pass | `check-game-gating.sh`: no view or tool names a game |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T6.1 | Pass | The owner's second look, 26 December 2026: a room built in the app, compiled and walked in with ⌘R |
| T6.2 | Pass | The owner's first look, and `CompileTests` and `FollowedCompileTests`: the trail runs from the entity through the hole |
| T6.3 | Pass | The owner's third look. Before it, on screen: an ampoule moved 64 units in the editor moved in the running game, and the BSP file kept its date; deleted in the editor, it went in the game |
| T6.4 | Pass | `parity.sh --game fakk2`, with progress being followed: `swamp1` and `homes2evil` equal the reference's, byte for byte. The compiler hasn't changed since |
| T6.5 | Pass | `StoppedCompileTests`: a compile of `swamp1` that is stopped in any stage is over within a second. `CompileTests`: no file is written, and the next compile is right |
| T6.6 | Pass | `WorkMonitorTests` and `FollowedCompileTests`: progress only grows, and each stage ends at 1 |
| T6.7 | Pass | `CompileSettingsTests`: every option of the profile reaches the compiler. `MapOutputTests` and `CompileTests`: a BSP that isn't ours stays |
| T6.8 | Pass, with a note | `ProfileConsistencyTests` and `GameProgramTests`. In SwiftF.A.K.K.² folders with spaces and plus signs arrive whole. The original game cuts its line at every plus sign, so Play refuses such a map name for a bottle and says why |
| T6.9 | Pass | `RecoveryTests`: after the app is gone the copy opens with the edit, and the map's own file is unchanged |
| T6.10 | Pass, with a note | In SwiftF.A.K.K.²'s branch: 1,039 tests of the game, the server and the host, recorded runs among them. One of the screen's timing failed once beside two builds, and passed three times alone. After the reviews' fixes only what they touch ran again: the 16 tests of the editor's changes, and 76 of events, spawning, saves, the start and the server, the comparison of levels among them |

## The interface

- **The owner's three looks** passed on 26 December 2026: compiling and leaks; Play and autosave; the running game that
  follows, with the Browser's new corner and panels that can be moved.
- **On screen before the third look:** each panel dragged, two over each other, the places after a new start, the
  smallest window, and View > Reset Panel Positions.
- **Not looked at on screen:** Play When Done, and that Don't Save removes the recovered copy (`RecoveryTests` covers
  the second).
- **Not checked:** as in Phase 4, the accessibility settings and full screen.

## Found and fixed

Two separate reviews on 26 December 2026, one of the editor and one of the game's side, found 15 and 12 defects. All
were checked in the code and fixed on 27 December; those that a test can show were first seen failing in one.

In the editor:

- **Play could start another map:** the file of another window, or of a map saved under a new name, was taken for this
  window's compile. Play now asks whether the file is the very one that this window's last compile wrote.
- **A second Play started the game twice** or cut the first one off from the editor. However often Play is chosen, by
  ⌘R, its button or “Play when done”, one game starts.
- **Settings changed during a compile** were noted as those it had used, and **a map edited during Play's own compile**
  was played as it had been before. Play now compiles once more in both cases.
- **A recovered copy could be opened in two windows,** and closing one deleted the copy of the other. Opening takes it
  off the list at once; one that can't be opened comes back.
- **A game's folder that was moved** was made again, with only the map in it. Now the compile says that the file can't be
  written.
- **A file that someone else wrote during the compile** was replaced without a question.
- **The running game was told too little or too much:** the origin of an entity with brushes, and a group that becomes
  an entity, need a compile, and now the panel says so.
- **A game that doesn't quit** no longer loses its link to the editor, and a script that was deleted beside the map also
  goes from the game's folder.
- Quitting waits for a copy that is being written; a panel closed during its own drag keeps no drag; warnings come before
  the buttons that follow a leak; the portals' lines aren't made again with each step of a drag; four comments were wrong.

In the game's branch:

- **A wrong key could end the level.** The new entities' keys are now taken over at once, and one that fails leaves only
  its own entity out, with a warning.
- **Doors, paths, ropes and secrets** lost their links or were counted twice when they were made again. The game now
  leaves them as they are, and the editor says that they need a new start.
- **Any script or saved setting could name the editor's file.** Only the words that start the game count now.
- An entity that is told as the map has it stays the same object; spawn flags of an entity that is left out no longer go
  to the next one; a file that can't be read for a moment is read again.

## Known and left

- **A running game follows entities only.** Lights, what lights point at, static models, brushes and the world need a new
  compile, and the panel says so. The same goes for what the game links or counts when a level starts: doors, path nodes,
  the points of spline and gravity paths, rope pieces and secrets.
- **An entity that is made again in the running game starts anew:** what scripts had set on it is lost. Only entities that
  were changed are made again. What such an entity does later, as its script or a trigger says, can still end the level,
  as in any map.
- **Two windows that start their games in the same moment** aren't kept apart: the second one may say that the game is
  already running.
- **A level from a saved game doesn't follow the editor,** and neither does the original game in CrossOver.
- The app remembers where the panels are, but not which ones were open.

## Notes for the owner

- **SwiftF.A.K.K.²'s side is on its branch `editor-reload`,** in the worktree `SwiftF.A.K.K.2-editor-reload`. Until it is
  merged, only that build follows the editor.
- **The compiled maps** go into the `maps` folder of the game or the mod. The app never replaces a file there that it
  didn't write, or that changed since, without asking.
