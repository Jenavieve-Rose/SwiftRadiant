<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 2 audit: map documents

Run on 22 and 23 December 2026 against the working tree that becomes the commit `Phase 2: Map documents`.
Checklist: design doc 7.5 (S1–S11) and Phase 2's own item (A2.1).

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3.

## Result

**Clean, after three fixes.** `Scripts/verify.sh` exits 0, with every phase test run optimised and under Thread
Sanitizer. One test suite came after it, for T2.6; it passed the same way, and nothing it tests had changed. Both
F.A.K.K.² maps still compile to the bytes `fakktool` writes.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | `verify.sh` exits 0 with no `warning:` line: the package in Debug and Release, the app in Debug, all `arm64` |
| S2 | Pass | `swift format lint --strict` prints nothing |
| S3 | Pass | None of the banned forms in the phase's files. `unsafe` marks one call, in `MapScanner`: it compares a word with the bytes of a string, inside the closure that lends them |
| S4 | Pass | `MapDocument` and everything in it are values; faces, brushes and patches are enums and structures; errors are typed |
| S5 | Pass | Names read at the call site: `add(_:to:)`, `move(_:toLayer:)`, `members(of:)`, `edit("Move") { … }` |
| S6 | Pass | Longest source file `MapDocumentReader+Primitives.swift`, 245 lines; longest test file 312. No function over 40 |
| S7 | Pass | T2.5 below |
| S8 | Pass, with exceptions | 89 tests in 18 suites. Two compiler tests are skipped, as they run only with `--long`; the test of speed is skipped under Thread Sanitizer, where speed means nothing |
| S9 | Pass | Every new file has the SPDX line except the two map fixtures, which must stay as TrenchBroom wrote them; they hold only our own boxes. None is binary |
| S10 | Pass | `check-imports.sh` passes |
| S11 | Pass | `check-game-gating.sh` passes with `RadiantEditor` now in place |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T2.1 | Pass | `MapCorpusTests`: all 484 maps on this Mac are saved as the same bytes. The counts are below |
| T2.2 | Pass | `EditorSessionCorpusTests`: on the middle and the largest map of each game, move, copy, group, delete and set a key; undo gives the original bytes and redo the edited ones |
| T2.3 | Pass | `MapCorpusTests`: in every map with a brush, moving one leaves each byte outside it the same, and the file reads back equal |
| T2.4 | Pass | `MapCorpusTests`: the compiler's own reader finds the same in Ritual's maps |
| T2.5 | Pass | `MapDocumentDamageTests`: each sample cut at every byte and with every byte changed, and a real map of each game cut at 100 places. Each gives an error that names its line, or a map saved as it was read |
| T2.6 | Pass | `TrenchBroomLayerTests`, with two maps that TrenchBroom 2026.3-RC1 saved. Layers (one hidden, one locked, two left out of exports), a group and its linked copy were made there; SwiftRadiant moved objects into the layers and added a layer and a group; TrenchBroom opened that without a warning, showed the same members, put a group around ours and saved. Every layer, member, link and setting is still there |
| T2.7 | Pass | `ad_azad`, 11 MB, in an optimised build: opened in 0.081 s, an edit 0.41 ms (median of 50, slowest 0.53), saved in 0.011 s. 5,000 steps of undo take 124 MB, about 25 KB each |
| T2.8 | Pass | `parity.sh --game fakk2`: `swamp1` 5,974,816 equal bytes, SHA-256 `249e10c8fece8c41…`; `homes2evil` 7,786,076, `ac59a26cb4f4fa41…` |

Maps read and saved:

| Game | Maps |
| --- | --- |
| Quake | 300 |
| Quake II | 62 |
| Quake III | 51 |
| F.A.K.K.² | 40 |
| Alice | 27 |
| Elite Force II | 4 |

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | A face added after another lacked the space that id's editors write at its end | It follows its neighbour's layout |
| F-2 | A face copied unchanged from a map in another format was accepted | `MapEditError.otherFormat`, with a test that failed before |
| F-3 | `radianttool map check` took a folder reached through a symlink for a file | The file system is asked which it is |

## Notes for the owner

- **Rounding.** The plan says shifts and rotations are rounded on an edit where the game's compiler drops their
  fraction. That now happens only when the texture's placement is what changed. Moving a brush leaves the fraction
  as it was, since the compiler drops it either way.
- **Layers in Quake, for Phase 10.** Layers and groups are saved as `func_group`. `qbsp3` and `q3map` merge that
  with the world, but id's `qbsp` for Quake doesn't know it and would make each a separate model. Our compiler has to
  merge them first.
- **Compiler's map type.** It is now `MapSource`, so that `MapDocument` can be the editor's. Only names changed.
- **Ritual's bugs.** The seven held since Phase 1 went to SwiftF.A.K.K.² on 23 December 2026 (`Docs/BUGS.md`).
- **Linked groups.** TrenchBroom gives every group a link number, also one without a copy. SwiftRadiant keeps the
  numbers and writes none for a group of its own; TrenchBroom adds it. As planned, an edit here changes only one of the
  copies.
- **Drift.** The two files of Phase 0, and now `Scripts/phase-tests.sh`: SwiftF.A.K.K.²'s picks a whole test target
  when one of its helper files changed. Worth taking over in Phase 3.
