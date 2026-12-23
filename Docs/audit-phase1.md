<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 1 audit: games and files

Run on 22 December 2026 against the working tree that becomes the commit `Phase 1: Games and files`.
Checklist: design doc 7.5 (S1–S11) and Phase 1's own items (A1.1, A1.2).

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3.

## Result

**Clean, after six fixes.** `Scripts/verify.sh` exits 0, with every phase test run optimised and under Thread
Sanitizer. Three small changes came after it: one more test suite and one more test, two corrected words in the entity
files, and the marks in the window's symbols. Each was built without a warning; the new tests and the suite of entity
files passed, also under Thread Sanitizer. `swamp1` still compiles to the bytes `fakktool` writes.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | `verify.sh` exits 0 with no `warning:` line: the package in Debug and Release, the app in Debug, all `arm64` |
| S2 | Pass | `swift format lint --strict` prints nothing |
| S3 | Pass | None of the banned forms in the phase's files. `unsafe` marks one call, the `CGImage` that `radianttool texture -o` writes, whose initialiser takes a C pointer; it is nil |
| S4 | Pass | Profiles, installations and catalogs are values; capabilities are enums and option sets; errors are typed |
| S5 | Pass | Names read at the call site: `GameInstallation(of:at:)`, `files(addOn:)`, `EntityCatalog(profile:addOn:files:)` |
| S6 | Pass, with exceptions | Longest file `GameCommand.swift`, 283 lines. `CompileCommand.parse`, from Phase 0, has 43 lines. `RadiantTech3Compiler` still has 11,426 (R9) |
| S7 | Pass | PAK, WAD, WAL, PCX, map textures and definition files are tested cut short and damaged |
| S8 | Pass | 80 tests in 17 suites, none skipped |
| S9 | Pass | Every new file has the SPDX line; none is binary |
| S10 | Pass | `check-imports.sh` passes |
| S11 | Pass | `check-game-gating.sh` passes with `RadiantInterface` now in place |

## Phase 1 items

| Id | Result | Evidence |
| --- | --- | --- |
| A1.1 | Pass | The table above |
| A1.2 | Pass | S11; the window reads every name and reason from the profile |
| 1.5 | Pass | The app was run and looked at in light and dark: no game set up, a game ready, a mission pack remembered, a wrong folder with its reason ("This is the folder of Quake II."), a search that found a game and one that found none, and Remove |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T1.1 | Pass | `RetailGameTests`: every archive of each installed game and mission pack opens, every file reads, every texture decodes. The counts are below |
| T1.2 | Pass | `CapabilityTableTests` against the design doc's section 6; `ProfileConsistencyTests` |
| T1.3 | Pass | Every definition file reads without a problem. 11 classes the retail maps use have no description; each is listed with its reason in `RetailGameTests.undescribed` |
| T1.4 | Pass | `ArchiveRuleTests`, `PackArchiveTests`, and `PrecedenceTests` from Phase 0 |
| T1.5 | Pass | Every shorter version of two definition files, and every byte of them changed in turn, reads without a crash; short and damaged archives and images give an error |
| T1.6 | Pass | `GameInstallationTests` and `GameLibraryTests` |
| Compiler | Pass | The file system and the shader library changed, so `parity.sh --game fakk2 --map swamp1` ran again: 5,974,816 equal bytes, SHA-256 `249e10c8fece8c41…`, as in Phase 0 |

Textures found and decoded:

| Game | Base game | Mission packs |
| --- | --- | --- |
| Quake, 1996 | 573 | `hipnotic` 984, `rogue` 794 |
| Quake, 2021 | 1,305 | `hipnotic` 1,341, `rogue` 1,331 |
| Quake II | 2,188 | `xatrix` 2,680, `rogue` 2,748 |
| Quake III | 1,939 | `missionpack` 2,628 |
| F.A.K.K.² | 2,794 | — |

387 of Quake III's shaders, 473 with its mission pack and 43 of F.A.K.K.²'s name no picture in the game's files.

Ten mods were tried as well, which the plan doesn't require to pass. Every texture of `ad`, `copper`, `dopa`,
`immortal`, `SdSmega`, `ctf`, `mg1`, `mg3`, `cpma` and `EntityPlus` decodes.

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | A Quake II archive holds a name with `..` in it, which the reader refused | Such a name is allowed inside a PAK only, and is never looked up as a folder |
| F-2 | A texture name with a dot lost its end | Only an image's own extension is removed |
| F-3 | A game folder that is a symlink wasn't listed | The link is followed first |
| F-4 | An `.fgd` class whose base comes later in the file lost its keys | Base classes are joined once the whole file is read |
| F-5 | A comment that starts with stars, or never ends, lost its class | Both read; the second is reported as a problem |
| F-6 | In the light appearance, the tick on the selected game could hardly be seen | The marks inside the symbols are white |

## Notes for the owner

- **Texture WADs.** The 1996 Quake has none, so its textures come out of the maps, which hold full copies.
- **Licences.** The Quake II mission packs' entity text is GPL version 2 only, so those two files say so, as does
  `NOTICE`. That suits this project, but not a later move to version 3 alone.
- **QuakeC, for Phase 10.** The 2021 release's own notes recommend another compiler than id's `qcc`, which may not
  compile that source. Phase 10's plan has to choose which source to compare with.
- **A map cut short.** `ztnmap1.bsp`, a loose Quake II map on this Mac, ends 113 bytes early inside its entity text.
  Phase 9's reader should report that and still open it.
- **Bugs.** `Docs/BUGS.md` has five new entries for id's code, all decided, and seven for Ritual's game code,
  held until SwiftF.A.K.K.²'s module split is done.
- **Drift.** The same two files as in Phase 0.

## Carried forward

None.
