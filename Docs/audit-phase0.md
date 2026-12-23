<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Phase 0 audit: project foundation

Run on 22 December 2026 against the working tree that becomes the commit `Phase 0: Project foundation`.
Checklist: design doc 7.5 (S1–S11) and Phase 0's own items (A0.1–A0.3).

Tools: macOS 27.3, Xcode 27.3, Swift 6.4.3.

## Result

**Clean, after six fixes.** `Scripts/verify.sh --sanitizer-only` exits 0; the optimised tests had passed before it.
`radianttool` and `fakktool` at `d106d0e` write the same bytes for both of Ritual's maps.

## Standard audit

| Id | Result | Evidence |
| --- | --- | --- |
| S1 | Pass | `verify.sh` exits 0 with no `warning:` line. The package builds Debug and Release, the app Debug, all `arm64` only. `swiftLanguageModes: [.v6]`, the four upcoming features, strict memory safety, and warnings as errors in the package and the Xcode project |
| S2 | Pass | `swift format lint --strict` prints nothing for the package, the app and the tests |
| S3 | Pass | No `try!`, `fatalError`, `preconditionFailure`, `as!`, force unwrap, `@unchecked Sendable` or `nonisolated(unsafe)`. `unsafe` marks one call in the sources, the `CGContext` of `JPEGImage`, and the allocation counter in the collision tests; both were copied as they were |
| S4 | Pass | The code this phase wrote (`GameFolders`, `GameFiles`, `radianttool`) uses values, enums and typed errors |
| S5 | Pass | Names read at the call site: `GameFiles`, `GameFolders`, `compile --game fakk2` |
| S6 | Pass, with exceptions | Longest file `TikiModelDefinition.swift`, 297 lines. `RadiantTech3Compiler` has 11,426 lines, over the limit of about 10,000: decision R9 keeps it whole until Phase 8. Three copied functions pass 40 lines: 41 in `BSPRecords.swift`, 49 and 58 in two compiler tests |
| S7 | Pass | The decoders were copied with their tests of short, damaged and out-of-range input, and those pass |
| S8 | Pass | 294 tests in 67 suites pass. 11 tagged `.long` did not run; see Notes |
| S9 | Pass | Every Swift file, script and document carries the SPDX line. No committed file is binary |
| S10 | Pass | `check-imports.sh` passes, and names a planted `import SDL3` |
| S11 | Pass | `check-game-gating.sh` passes, names a planted game test and ignores one in a comment |

## Phase 0 items

| Id | Result | Evidence |
| --- | --- | --- |
| A0.1 | Pass | The table above |
| A0.2 | Pass | In SwiftF.A.K.K.², `Editor`, the design doc's snapshot, the map compiler and the asset readers have no difference from `d106d0e`. Its later commits and open edits are its own module split |
| A0.3 | Pass | None of the repository's files has the same SHA-1 as any of 578 files in Ritual's development kit, the map sources and the example maps. `Reference/captures` and `Reference/build` are ignored by git |

## Tests

| Id | Result | Evidence |
| --- | --- | --- |
| T0.1 | Pass | Optimised: 294 tests; one failed at first (F-1) and passed when run again alone. Thread Sanitizer: all 294 pass with no race reported. The retail suites ran |
| T0.2 | Pass | `radianttool` and `fakktool`, the same bytes. `swamp1.bak` with `-noextra`: 5,974,816 bytes, SHA-256 `249e10c8fece8c41…`. `homes2evil.map` with `-farplane 3500 -oldvis`: 7,786,076 bytes, SHA-256 `ac59a26cb4f4fa41…`, by `parity.sh --game fakk2 --map homes2evil` |
| T0.3 | Pass | The self-tests of `check-imports.sh`, `check-upstream.sh` and `phase-tests.sh`, all run by `verify.sh` |
| T0.4 | Pass | `check-game-gating.sh --self-test`, run by `verify.sh` |
| T0.5 | Pass | `parity.sh` for each game, compiled twice with the same bytes: Quake `room.bsp` 9,760 bytes; Quake II `room.bsp` 25,360; Quake III `room.bsp` 57,904 and `room.aas` 5,168. No tool contains a fused multiply-add |

## Found and fixed

| Id | What | Fix |
| --- | --- | --- |
| F-1 | A test helper listed a file with its leading slash, unlike the reference | `ConsoleListing.whichText` drops one leading slash |
| F-2 | `verify.sh` could not wait for its parallel checks and reported all as failed: zsh does not expand `$!` in an assignment to an array's element | The process id goes through a plain variable |
| F-3 | id's light tools for Quake II and Quake III cut a pointer in half on a 64-bit machine | Patches in `Reference/patches`; `Docs/BUGS.md` |
| F-4 | Quake III's tools did not build on a Mac: a Windows type, a cast used as an lvalue, Windows names, and a Mac section meant for PowerPC | Two patches, and settings in `Reference/build.py` and `prefix.h` |
| F-5 | The test room's brushes faced inwards | The order of the points in `Reference/parity.py` |
| F-6 | `README.md` had no SPDX line, and one test file had it below the imports | Both now begin with it |

## Notes for the owner

- **Long tests not run.** Eleven copied tests are tagged `.long` and did not run here: nine of the
  compiler and two of the collision code. For the compiler, T0.2 compares whole files with `fakktool` instead.
  `verify.sh --long` runs them all.
- **One more module.** `RadiantCollision` was added (decision R8), because the compiler's tests trace through its maps.
- **Speed.** Built normally, `radianttool` compiles `swamp1` in 56 seconds and `fakktool` in 63. The option that lets
  tests reach internal code makes it take 151, so times are only measured on a normal build.
- **A bug in id's `qbsp3`** crashes it on a map with no valid world brush. The owner chose a clear error for our
  Phase 9 compiler (`Docs/BUGS.md`).
- **Drift.** SwiftF.A.K.K.² has since changed `Package.swift` and `check-test-targets.sh` for its split; both let a
  module share another's tests, which this project doesn't need.

## Carried forward

None.
