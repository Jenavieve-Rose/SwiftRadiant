<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 5 audit: advanced editing

Run on 23 December 2026 against the working tree that becomes the commit `Phase 5: Advanced editing`.
Checklist: design doc 7.5 (S1–S11) and Phase 5's own tests, T5.1 to T5.11 of the plan.

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3, on an Apple M4 Pro with a 120 Hz screen.

## Result

**Passed.** `verify.sh` ran on 23 December 2026 with clean Debug and Release builds and the phase's 356 tests, once
optimised with Metal's checks on and once under Thread Sanitizer. In that run one test failed under Thread Sanitizer: it
held a cut to five seconds, which that much slower build missed. No data race was reported. The limit now counts only
where speed is measured, and the test's suite then passed in both builds. The other tests weren't run again after that.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | Clean Debug and Release builds; warnings are errors |
| S2 | Pass | `swift format lint --strict` is silent |
| S3 | Pass | No unchecked concurrency, locks, forced casts or `try!` in the files the phase changed. The one `fatalError` is in an initialiser that AppKit asks for and nothing calls. `AVAudioPlayer` is only made on the main actor |
| S4 | Pass | Shapes, drags, issues and script problems are values and enums. A command that can't be done gives its reason (`Refusal`, `CombiningProblem`) |
| S5 | Pass | Names read at the call site: `hollowed(thickness:)`, `makePatches(_:along:points:)`, `problem(withLabel:)` |
| S6 | Pass, with a note | Three files are over 300 lines: `EditorSession` (336), `MapScene` (334) and `EditorTools` (305). One test file has 307 |
| S7 | Pass | Three readers are new: scripts, sounds, and curves with any number of points. Damaged ones are refused or named, never a crash (`ScriptTests`, `SoundPlayerTests`, `OddCurveTests`) |
| S8 | Pass | No data race. All tests pass, as told under Result. Skipped under Thread Sanitizer are only the tests of speed, which passed in the optimised build |
| S9 | Pass | Every Swift, Metal, Python and script file has the SPDX line; no game's bytes |
| S10 | Pass | `check-imports.sh`: Apple frameworks only; `AVFAudio` is new, for the sounds. `check-upstream.sh` as in Phase 4 |
| S11 | Pass | `check-game-gating.sh`: no view or tool names a game |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T5.1 | Pass | `CombiningToolsTests` and `BrushFormTests` for the four games, `PatchToolsTests` and `PatchMakingTests` for the two with curves: each command turns a small map into the expected one, and Undo turns it back |
| T5.2 | Pass | `IssueTests`, `IssueRepairTests` and `IssueListTests`: each issue is found, its fix clears it and makes no other. `IssueCorpusTests` does the same on the maps of the four games |
| T5.3 | Pass | `ScriptCorpusTests`: F.A.K.K.²'s own scripts give a fixed list of slips, and each was looked at in the script. `RetailGameTests`: the shaders name 87 pictures that the game doesn't have, the same as the reference finds, and one unknown word in `aldiewater` |
| T5.4 | Pass | `RebuiltBrushTests`: every brush of every F.A.K.K.² map, rebuilt from its corners, is the same shape within 0.1 unit with its textures |
| T5.5 | Pass | `CornerToolsTests`: 10,000 random drags with undo, 2,500 for each game, never break a brush, and undoing all gives the first bytes. On new boxes 99 of 100 drags move something, alike in the four games |
| T5.6 | Pass | `BrushCombiningTests`: for each game 180 pairs subtracted, 180 intersected, 246 brushes hollowed and 250 merged; points tested before and after are where they should be, and no pieces overlap |
| T5.7 | Pass | The same tests: in Quake and Quake II the points of every wall made are whole |
| T5.8 | Pass | `BuiltCurvesTests`: our compiler builds every curve of the Patch menu point for point. `PatchMakingTests`: each fills its brush to within 0.01 unit |
| T5.9 | Pass | `UVToolsTests` and `TextureChangeTests`: a drag moves the texture by the same amount, for the three face formats and for curves |
| T5.10 | Pass | `EditorSessionCorpusTests`: all issues of `cemetery` in 14 to 29 ms, and after an edit in 9 ms, away from the main actor |
| T5.11 | Pass | `BuiltCurvesTests`: a room with an arch, a bent pipe and a hollowed wall, built with the tools, compiles without a leak |
| Compiler | Pass | `parity.sh --game fakk2`: `swamp1` (5,974,816 bytes) and `homes2evil` (7,786,076 bytes) equal the reference's, after the changes to shared shader and map code |

## The interface

- **The owner's three looks** passed on 23 December 2026: shapes and combining, curves and the UV editor, and then
  layers, groups, issues and sounds.
- **On screen before the third look:** going to an issue, fixing and undoing one, the Map panel with a group and an
  empty layer, playing a sound, and adding it to the map as a speaker.
- **Not looked at on screen after the review's fixes:** they change what commands do and a few texts, not the layout.
- **Not checked:** as in Phase 4, the accessibility settings and full screen.

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | The issue list cut the middle out of long texts, and with it the line number in a script | Rows take up to three lines |
| F-2 | Hollow with very thin walls deleted the brush, or left the room open: in Quake and Quake II below about one unit, elsewhere at 0.01 | It is refused with the reason |
| F-3 | Changing a curve lost its comment and the header words that only another editor knows | Both stay |
| F-4 | A position typed while a corner was chosen moved the corner and not the brush | The brush moves |
| F-5 | A fix asked for right after an edit went by the old list: it could remove a target that was just put right | The map is looked at again first, and only what is still wrong is fixed |
| F-6 | Numbers beyond what an integer holds ended the app: a curve's point, a texture's shift, a typed light value | They are held to the largest there is |
| F-7 | Commands on curves with an even or tiny number of points ended the app, and the list said nothing of them | They are refused with the reason, and the list names such curves |
| F-8 | Of two equal brushes the fix deleted the visible one when the other was in a hidden layer | The one in the hidden layer is named |
| F-9 | A detail brush and a structural one in one place counted as the same, and the fix deleted the second | They are named without a fix |
| F-10 | Every fix also removed all empty groups, ignored ones included | Only those that are to be fixed go |
| F-11 | A map whose only player place is `info_player_intermission` had no issue | It says that there is no player start |
| F-12 | Mistakes in a script stayed in the list when nothing named the script any more | They go |
| F-13 | A key that an entity has twice gave two issues of the same name, and the fix removed the good one too | One issue, without a fix |

F-2 to F-13 were found by a separate review of the whole phase, and each was checked in the code. All have a test that
failed before the fix. The review also named two tests that proved less than they said: Hollow's boxes are now compared
one by one, and the random drags count only those that changed something. That count differed from one launch to the next,
because the test took a corner from an unordered set. It no longer does, and four launches gave the same maps byte for
byte, so the editor itself doesn't depend on such an order.

## Known and left

- In a map without undo steps, Undo in a text field can't be chosen from the menu.
- After hundreds of random drags a brush in Quake or Quake II has corners between whole units. Most further moves of such
  a brush are refused, because its walls can't follow them.
- Selecting something may start another look for issues. It takes 9 ms on `cemetery`, away from the main actor.
- What is ignored in the issue list is forgotten when the map is closed.

## Notes for the owner

- **Bugs in id's editor and in Quake's compiler** were found and decided: `Docs/BUGS.md`, "Found in Phase 5".
- **Five slips in Ritual's scripts** that change what the player gets went to SwiftF.A.K.K.²'s session at the owner's
  request. Our editor only reports them.
- **The script checker** (`RadiantScripts`) depends on nothing of the editor, so SwiftF.A.K.K.² can use it for its
  Track K.
