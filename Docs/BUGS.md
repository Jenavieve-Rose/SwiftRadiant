<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Bugs in the original tools, and what SwiftRadiant does about each

Each bug found in id's code, or in code built on it, goes to the project's owner, who decides what SwiftRadiant
does. A bug that shows in a game's shipped maps is kept by default, so output stays equal to the original's, and
`radianttool compile -fixbugs` (`MapCompileOptions.fixesKnownBugs`) turns on every fix kept behind a switch.

## The Quake III family's compiler

Found while SwiftF.A.K.K.²'s compiler was written, and decided there on 21 December 2026. The compiler came here
with those decisions. "Oracle" means Ritual's own `swamp1` and `homes2evil`.

| Bug | Where | Retail data reaches it | Decision (21 Dec 2026) | Test |
| --- | --- | --- | --- | --- |
| MD4 word declared `unsigned long`, 64 bits on LP64, so digests come out wrong | id's `code/qcommon/md4.c` and `common/md4.c` (the reference's engine copy already uses `uint32_t`) | Yes: every BSP header checksum is an MD4 block checksum | Test only: keep our 32-bit MD4; no patch, no upstream report | `GameTextTests` (RFC 1320 vectors); `BSPChecksumTests` (63 archive BSPs and every retail map in pak0) |
| `/* */` comment ends at the first `*` or before the first `/`: `&&` where `\|\|` is needed | `GetToken`, id's `common/scriplib.c` line 211 | No: none of the 39 map sources holds `/*` | Fixed in the port: comments end at `*/` | `MapTokenizerTests.blockComment` (lone `*` and lone `/`; fails on id's loop); all 39 sources still round-trip |
| `TokenAvailable` asked twice says yes for a word put back from the next line: `UnGetToken` does not rewind the line | `TokenAvailable`, id's `common/scriplib.c` | Yes: Ritual's face-settings loop asks twice on every face without settings, in all 38 maps | Keep the port's fix | `MapTokenizerTests.availableTwice` (two calls at the end of a face; error line numbers) |
| Brush-model vertices lit at their stored position, not their entity's origin | `VertexLighting`, id's `q3map/light.c` | Yes: homes2evil's `script_object` models | Keep Ritual's fix (retail matches it), no switch | `LightOracleTests` (TC.4) |
| A filter left uncleared when there is no image, so light leaks through | `SetFacetFilter`, id's `q3map/light_trace.c` | No: only alpha-shadow surfaces, which neither oracle has | Fix behind a switch (`fixAlphaShadowWithoutImage`); id's behaviour by default | Light piece tests |
| (Withdrawn) a pivot scaled twice in `TextureMatrixFromPoints` | Was the port's own extra line, not id's code | — | Removed from the port; id's code is right, nothing to switch | Light piece tests (facet texture matrix) |
| π mistyped as 3.141592657; a trace stops at the first solid leaf, not the true first hit | `PointToPolygonFormFactor` (`q3map/light.c`), `TraceLine` (`q3map/light_trace.c`) | Yes: every map; retail matches id's behaviour | Fix behind switches (`exactFormFactorPi`, `keepSolidHitPoint`); parity by default | `LightOracleTests` stay exact with the default; piece tests cover each switch |
| Cluster numbers checked with `>` where `>=` is needed, so a number equal to the count writes past the arrays | `LoadPortals`, id's `q3map/vis.c` lines 903–904 | No: every cluster in the archive's portal file is in range | Keep the port's fix: such a file is refused with an error | `PortalFileTests` (error cases) |
| A portal winding copied as a fixed 12-point struct, so a portal of more points is read past its end | `CreatePassages`, id's `q3map/visflow.c` line 1378 | Not on swamp1 (11 points at most) | Keep the port's fix: the whole winding is used | `VisibilityCompilerTests` |
| The flows read other portals' results by timing (`stat_done ? portalvis : portalflood`), so threaded output varies run to run | The flows, id's `q3map/visflow.c` | Yes: any threaded compile | A deterministic sliding window, default 32 (parallel; the owner first chose 64, then 32 because at 64 one cluster of homes2evil sees 263 clusters for retail's 188, outside ±20%); `-window 1` is the serial order of Ritual's compilers (Visual C++ 6 `qsort` ties) byte for byte | `VisibilityDeterminismTests` |
| The sort helper never returns 1, so t-junction edges sort in an order that depends on the C library's `qsort` | `EdgeCompare`, id's `q3map/tjunction.c` (fixed in q3map2) | Yes: every map; Ritual's compiler has it | Keep, documented: the port reproduces the original library's order, so surfaces equal retail's | `TJunctionOrderTests` |
| An edge counts as axial when its direction's parts add up to 1, so (2/3, 2/3, −1/3) does | `AddEdge`, id's `q3map/tjunction.c` (still in q3map2) | Yes: about 10 edges of homes2evil | Keep, documented: surfaces equal retail's | `GeometryOracleTests` (TC.2) |
| Bevel sides of brushes moved by their entity's origin get windings, which makes zero-area surfaces | Ritual's compiler, seen in its output | Yes: 9 surfaces in swamp1, 73 in homes2evil | Fix behind a switch (`fixesRitualBugs`); retail's output by default | `RitualBugSwitchTests`, `GeometryOracleTests` (TC.2) |
| A leaf in an area portal can be left without an area (−1) | Ritual's compiler, seen in its output | Yes: homes2evil leafs 2637 and 2639 | Fix behind a switch (`fixesRitualBugs`); retail's output by default | `RitualBugSwitchTests`, `GeometryOracleTests` (TC.2) |
| A model's triangle loop steps one index instead of three, so models are listed in leaves they don't touch | `FilterMiscModelSurfIntoTree`, id's `q3map/surface.c` | No: Ritual's compiler lists models by their points | Recorded only: the port doesn't have it | `StaticModelTests` |
| A triangle fan writes three times the indexes it uses (the loop runs to `numVerts*3`) | `SurfaceAsTriFan`, the q3map code Ritual built on; id's released `q3map/surface.c` keeps the old loop only as a `FIXME` comment | Yes: 310 fans in homes2evil, 27 in swamp1; the extra indexes are never drawn | Fix behind a switch (`fixesRitualBugs`); retail's output by default | `RitualBugSwitchTests`, `GeometryOracleTests` (TC.2) |
| Lightmap coordinates left uninitialised on baked models and on patches without a lightmap | Ritual's compiler, seen in its output (id's `q3map/misc_model.c` writes zeros) | Yes: every baked model, and two homes2evil patches; the engine never reads them | Recorded only: the values can't be reproduced, so the port writes zeros | `GeometryOracleTests` (TC.2) |
| The worldspawn key `farplane_cull` read backwards: 1 turns the far plane's culling off, 0 leaves it on, against the game's own documentation | Ritual's compiler, seen in its output | No: no retail or example map has the key | Fixed in the port: 0 turns culling off, 1 or no key leaves it on | `FarplaneTests` |
| A divide by zero in the closing summary of a one-thread vis run with a far plane, so no file is written | Ritual's compiler, seen by running it | Not seen in any file: such a run leaves none | Recorded only: the port has no such division | — |
| The separator cache is stored before a call has found every separator: `ClipToSeperators` can return early, and every later portal of the same leaf reuses the short list, so too much stays visible | `ClipToSeperators`, `RecursiveLeafFlow` and `RecursivePassagePortalFlow` under `SEPERATORCACHE`, id's `q3map/visflow.c` | Yes: retail swamp1, made with Ritual's `newq3map`; not homes2evil, made with Ritual's older `q3map`, which has no cache | Fix behind a switch (`fixesKnownBugs`); `newq3map`'s output by default. `newq3map`'s method stays the default, with the older one as a choice | `SeparatorCacheTests`, `OracleVisibilityTests` (TC.3) |
| A point light closer than 16 units to a surface has no floor on its distance, so it makes a hot spot; id's code takes every distance under 16 as 16 | Ritual's compiler, seen in its output | Yes: 124 lightmap texels and 64 vertices of homes2evil, 13 and 17 of swamp1 | Fix behind a switch (`limitsNearLights`); retail's output by default | `LightRoundingTests.nearLights`, `OracleLightTests` (TC.4) |
| The worldspawn key `gridsize` ignored, though the engine reads it, so such a map's characters are lit from the wrong grid | Ritual's compiler, seen in its output | No: none of 93 map files has the key | Honour the key, as id's compiler and the engine do | `LightPieceTests.gridSizeKey` |
| A normal rounded to just over 1 gives `acos` a NaN, and turning that into an integer is undefined in C | `NormalToLatLong`, id's `common/mathlib.c` | No: neither oracle map reaches it | Guarded in the port, with no other change of output: the byte is 0, as x87 gives | `LightRoundingTests` |


## id's tools on a 64-bit Mac

Found while the reference tools were built for Phase 0. Each in this first table is corrected only in the copy `Reference/build.py`
compiles, by a patch in `Reference/patches`; none changes what a tool writes. SwiftRadiant's own compilers have no
such code, because Swift aligns its own arrays.

| Bug | Where | Reached | What was done |
| --- | --- | --- | --- |
| A pointer is rounded up to 32 bytes through `int`, which cuts a 64-bit pointer in half, so the first node written crashes the program | `MakeTnodes`, Quake II's `qrad3/trace.c`; `InitTrace`, Quake III's `q3map/light_trace.c` | Every light compile on a 64-bit machine; never on the 32-bit machines the tools shipped for | Patched to `size_t` (`01-trace-pointer-alignment.patch`) |
| `GetFileSpace` rounds a pointer up through `long` | `light/light.c`, Quake | Only with the 32-bit `long` above; right on a 64-bit Mac otherwise | Patched to `size_t` (`01-light-pointer-alignment.patch`) |
| An MD4 word is declared `unsigned long`, 64 bits here, so digests come out wrong | `common/md4.c`, `code/qcommon/md4.c`, Quake III | `bspc`, for a map's checksum | The 32-bit `long` corrects it |

Two more lines of Quake III's tools no longer compile and are patched without a change in behaviour:
`02-windows-only-atom.patch` and `03-cast-as-lvalue.patch`.

## Found in Phase 0, for a later phase

| Bug | Where | Reached | Decision |
| --- | --- | --- | --- |
| When no brush of the world is valid, the map's bounds keep their starting values, inside out, so the range of blocks is empty and `BlockTree` calls itself until the stack is full | `ProcessWorldModel` and `BlockTree`, Quake II's `qbsp3/qbsp3.c` | Only a map whose world brushes are all broken, such as one with every brush turned inside out; no shipped map | Owner, 22 December 2026: our Quake II compiler (Phase 9) stops with an error that says the world has no valid brush. The reference is left as it is. A test covers it when the port is written |
