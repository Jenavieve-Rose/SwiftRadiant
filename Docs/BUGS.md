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

## Found in Phase 1

The first table is id's code, the second Ritual's game code. None changes what SwiftRadiant writes.

| Bug | Where | Reached | Decision |
| --- | --- | --- | --- |
| PCX rows are read as if they were never padded: `bytes_per_line` is ignored, so such a picture comes out slanted. A run that is too long is written past the end of the picture | `LoadPCX`: Quake II's `common/lbmlib.c` and engine, Quake III's `common/imagelib.c` and `code/renderer/tr_image.c`, and copies in GtkRadiant | No: none of the 767 PCX files of Quake II has padding or such a run | Owner, 22 December 2026: keep ours, recorded only. The port reads padded rows and stops at the end of the picture (`PCXImageTests`) |
| Archive names are sorted as if a pointer were 4 bytes, so a 64-bit build mixes halves of pointers, and opens the archives in the wrong order or crashes | `FS_AddGameDirectory`, Quake III's `code/qcommon/files.c` line 2506 | Every start of a 64-bit build of id's code; never on the 32-bit machines it shipped for | Owner, 22 December 2026: keep ours, recorded only. The port sorts names, not pointers (`ArchiveRuleTests`) |
| A map's lumps are copied without a check against the end of the file, so a map that was cut short is read past its end | `CMod_LoadEntityString` and the other lump loaders, Quake II's `qcommon/cmodel.c` | Yes, by the copy of `ztnmap1.bsp` on the owner's Mac: its entity text ends 113 bytes after the file does | Owner, 22 December 2026: our Phase 9 reader opens such a map with a warning that names the short section, and leaves out the unfinished entity. Its test comes with that reader |
| The comment of the ammo regenerator names `item_doubler`, so id's editor describes the doubler twice and the regenerator never | `bg_misc.c` line 805, Quake III | Yes: Team Arena's maps use `item_ammoregen` 30 times | Owner, 22 December 2026: corrected by `Reference/entities.py` (`BundledEntitiesTests.corrections`) |
| "determoveinfoned" for "determined" in the lifts' text | `g_func.c`: `func_plat`, Quake II, and `func_plat2`, its second mission pack | Shown in the editor only | Owner, 22 December 2026: corrected by `Reference/entities.py` (`BundledEntitiesTests.corrections`) |

Ritual's game code was read for facts while F.A.K.K.²'s entities were described. The descriptions say what the game
does, not what a flag's name promises. They went to SwiftF.A.K.K.² on 23 December 2026, with ways to fix each, once its
module split was done. Fixes are decided and recorded there. It already had two of them, as the table says.

| Bug | Where | Retail maps reach it |
| --- | --- | --- |
| `NOT_MONSTERS` and `NOT_PROJECTILES` do the opposite of their names: setting them lets monsters and missiles through | `Teleporter::Teleporter`, `misc.cpp` line 1315 | Yes: 5 of the 29 teleporters in the maps set one of the flags or both |
| `MONSTERS` on `trigger_givepowerup` bars monsters instead of admitting them | `TriggerGivePowerup`, `trigger.cpp` | No: none of the 3 in the maps has the flag |
| A beam aimed by angles ends at a point measured from the world's centre, not from the beam | `FuncBeam::Activate`, `beam.cpp` line 785 | Yes: 4 beams by our count, about 18 by SwiftF.A.K.K.²'s. Known there as B9.9, behind `g_fixBeams` |
| `delay` on `func_useanim` is documented but does nothing: its event has no handler | `UseAnim`, `misc.cpp` line 1475 | No map sets it |
| `amount` on `func_supplywater` is documented but always 1 | `SupplyWater`, `misc.cpp` line 3674 | No: maps only ask for 1 |
| A list of debris models longer than 1,023 letters is written past its buffer | `ExplodeObject::SetDebrisModel`, `explosion.cpp` line 574 | No. The Swift port doesn't have it |
| `trigger_reverb` can't be placed: its class is registered as a second `trigger_music` | `TriggerReverb`, `trigger.cpp` | No map names `trigger_reverb`, but `maf208`'s `trigger_music` makes a reverb trigger instead. Fixed there as B8.32 |

## Found in Phase 3

| Bug | Where | Reached | Decision |
| --- | --- | --- | --- |
| A wall whose plane nearly lies along an axis, or nearly on a whole number, is moved there, so a long wall that leans very little ends up in another place than the editor drew it | `SnapPlane`, called by `FindFloatPlane` and `MapPlaneFromPoints`: id's `q3map/map.c` and Quake II's `qbsp3/map.c`. Ritual's compiler does the same; ours is `PlaneSet.find` | Yes, on retail maps | Owner, 23 December 2026: the compiler stays as it is, so that its output matches retail's. The editor draws walls where they were placed (`EditorShapeTests`), and the issue list of Phase 5 warns about each wall the compiler will move |
| The normals of a skeletal model are turned with the first bone of each corner, though the files don't store them in that bone's space, so about a third of them point away from their triangles | `RT_Surface`, the reference's `tr_tikidata.cpp`, about line 349, and the copy we took from it | Yes: every skeletal model of F.A.K.K.² | Owner, 23 December 2026: the editor works the normals out from the posed triangles. This changes the display only (`StillTikiTests.skeletalNormal`, `StillRetailTests.tiki`) |
| A map compile gives a model's surface the first shader that names it, and the game the last, so a baked model can look different from the same model in the game | Ritual's compiler, seen in its output; ours is `GeometryCompile.shaderName` | Yes: 8 surfaces of retail models, `cap_*` in `obj_cemstatue_*` | Owner, 23 December 2026: the editor shows the last, as in the game (`StillTikiTests.idle`); the compiler keeps the first, so that its output matches retail's (`StaticModelTests`) |
| A script that defines the same shader twice gives the game the last definition and a map compile the first, so a wall can look different from what it was compiled as. Quake III's game takes the first too | `ScanAndLoadShaderFiles` in Ritual's renderer, which puts each definition in front of those before; `ShaderInfoForShader` in the map compilers | Yes: six shaders of F.A.K.K.², such as `textures/eden/wl_arch1`, `textures/eden/tr_garden_tarp` and `greenblood2` | Owner, 23 December 2026: the editor shows the last for F.A.K.K.², as in the game (`TextureLibraryTests.shaderDefinedTwice`); the compiler keeps the first (`ShaderParsingTests.definitionsInOneScript`) |

## Found in Phase 4

| Bug | Where | Reached | Decision |
| --- | --- | --- | --- |
| The fraction of a wall's corner points is dropped, so a wall that was cut or turned to a place between whole numbers ends up elsewhere: about 0.65 units off as a rule, and up to 2.6 for tilted walls | `ParseBrush`, id's `qbsp/map.c` for Quake and `qbsp3/map.c` for Quake II, which read the points with `atoi`. Quake III's and F.A.K.K.²'s compilers keep the fraction | Yes: 83 of 249 Quake maps and all 62 Quake II maps at hand have such walls | Owner, 23 December 2026: for these two games the editor gives every wall it makes or changes the best whole corners, so it shows what the compiler builds. Walls that aren't touched stay as they are, and the issue list of Phase 5 warns about them. The compilers of Phases 9 and 10 read the points as id's do |
| Fit takes two fixed corners of the wall's box as the outermost ones of the texture, so a texture that is turned by more than a right angle gets a wrong scale and place. It also measures the box and not the wall, so a turned texture, or one on a sloping wall, is fitted too loosely | `Face_FitTexture`, id's `q3radiant/Brush.cpp` | No: a command of the editor only. No game, compiler or retail map reaches it | Owner, 23 December 2026: keep ours, recorded only. Our Fit looks at every corner of the wall (`TextureEditingTests`) |

## Found in Phase 5

These are commands of id's editor only. No game, compiler or shipped map reaches them.

| Bug | Where | Decision |
| --- | --- | --- |
| Hollow cuts each wall from the whole brush and not from what is left of it, so the walls overlap at every edge | `CSG_MakeHollow`, id's `q3radiant/CSG.CPP` | Owner, 23 December 2026: fixed in ours. The walls meet without overlapping |
| New curves count their steps in whole numbers, so a sheet of 9 columns from a brush 100 units wide is 96 wide, and a bevel or end cap can stop short of the top | `Patch_BrushToMesh` and `Patch_GenericMesh`, id's `q3radiant/PMESH.CPP` | Owner, 23 December 2026: fixed in ours. A curve fills its brush |
| Subtract looks at the first face only to see whether a brush asks not to be cut (`qer_nocarve`), so an ordinary wall whose first face has a texture such as `common/nodraw` is never cut | `CSG_Subtract`, id's `q3radiant/CSG.CPP` | Owner, 23 December 2026: ours leaves a brush whole only when all its faces ask for it (`CombiningToolsTests.sparing`) |
| A new sheet lies at height 0 and not at the brush it was made from | `Patch_GenericMesh`, id's `q3radiant/PMESH.CPP` | Owner, 23 December 2026: fixed in ours. It lies in the middle of the brush |
| The picture's size along a curve is divided by the length of its first row or column. Where that is a single point, as at the tip of a cone or on the edges that Thicken adds there, 0 is divided by 0 and the map gets texture coordinates that aren't numbers | `Patch_Naturalize`, id's `q3radiant/PMESH.CPP` | Owner, 23 December 2026: fixed in ours: measured along the whole curve (`PatchTexturingTests`) |
| Pictures are upside down on new curves, and after Fit and Natural | `Patch_Naturalize` and `Patch_FitTexturing`, the same file | Owner, 23 December 2026: fixed in ours: upright, and never mirrored |
| The cap of a bevel ends in the wrong corner unless its brush is square, as that corner is worked out as a mirror image. The cap also faces into the curve | `CapSpecial`, the same file | Owner, 23 December 2026: fixed in ours (`PatchCapTests`) |
| Thicken moves a curve's points by the thickness, so where it bends the wall comes out up to 15% too thin. It also closes edges that already meet | `Patch_Thicken`, the same file | Owner, 23 December 2026: fixed in ours: the surface itself is moved by the thickness, and a seam gets no wall (`PatchEditingTests`, `PatchCapTests`) |
| Inserting a row or a column changes the curve's shape and smears its picture. Turning a curve inside out leaves the picture mirrored | `Patch_InsertColumn`, `Patch_InsertRow` and `patchInvert`, the same file | Owner, 23 December 2026: fixed in ours: the shape stays as it was, and the picture reads the right way (`PatchEditingTests`) |
| A cone bulges like the tip of a bullet, as its middle row is as wide as its foot | `Patch_BrushToMesh`, the same file | Owner, 23 December 2026: ours has straight sides (`PatchMakingTests`) |
| A cap for a round end of more than 17 points would be written past the end of a table. id's editor has at most 15, so it doesn't happen there | `Cap`, the same file | Ours has curves of up to 31 points and a cap for each (`PatchCapTests`) |

Quake's compiler can't build some shapes that the Draw tool makes. Found on 23 December 2026 with posts of 6 to 32 sides
in a small room. Owner, 23 December 2026: fixed in our compiler for Quake, which Phase 10 writes: no such limits. Shipped
maps still come out the same.

| Bug | Where | Reached |
| --- | --- | --- |
| A brush that needs more than 16 walls for the players' and monsters' clipping hulls stops the compile with "numbrushfaces == MAX_FACES", though the list has room for 128. A post of 14 sides does it | `AddBrushPlane`, id's `qutils/QBSP/BRUSH.C` | No shipped map: they all compiled |
| The limit of 32 corners is checked after the 33rd was written past the ends of `hull_points` and `hull_corners`. A post of 20 sides or more ends the compiler without a message | `AddHullPoint`, the same file | No shipped map |

Slips in Ritual's own scripts, which our script checker found in the shipped game on 23 December 2026
(`ScriptCorpusTests` pins the list). They are in the game's data: our editor only reports them. Owner, 23 December 2026:
the first five were passed on to SwiftF.A.K.K.², where a fix for players belongs.

| Bug | Where | What the player gets |
| --- | --- | --- |
| A thread starts `Trainer_Forgot_Guns`, a label that no script has | `maps/fakkhouse.scr`, line 53, and `fakkhouse_demo.scr`, line 53 | Nothing happens where the trainer's scene about the forgotten guns would play |
| A thread starts `VMAMA_AMBUSH3_THREAD`, a label that no script has | `maps/fog.scr`, line 338 | The third ambush never happens |
| A thread starts `horde_group1_thread` without naming the script `swamp3.scr`, which has it | `maps/swamp3_cinemas.scr`, line 65 | That group isn't started from there |
| `goto` is missing after `ifgreater 4` | `maps/towncenter_evil.scr`, line 563 | The limit of four attackers at once isn't kept |
| `$wait .2` has a dollar sign too many, so it names an entity | `maps/cal902_cinemas.scr`, line 303 | No pause of 0.2 seconds |
| A camera or a door is named without a command, a comment lacks its slashes, or a condition has nothing after it: 61 lines | `maf207` to `maf211`, `training`, `fakkhouse`, `fog`, `shield`, `under` and their demos | Nothing, but a warning in the console |
