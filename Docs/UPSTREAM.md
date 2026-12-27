<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# Files copied from other repositories

SwiftRadiant took its F.A.K.K.² compiler, and the readers the compiler needs, from SwiftF.A.K.K.² at `d106d0e` on
22 December 2026. Every file copied from another repository has a row here. `Scripts/check-upstream.sh` reads
this table and, in `verify.sh`:

- fails if a `verbatim` file was edited here, if a row names a missing file, or if a file that looks copied has
  no row;
- reports drift: the original changed after the row's commit. Port the change if it applies here, then move the
  row's commit forward (or keep it and say why in the last column).

Kinds: `verbatim` is byte-identical to the original at the commit; `adapted` was changed here, as the last column
says. "Module names" means only imports, module names and the like changed.

A comment or test in a copied file may cite a number such as `T4.1`, `D11` or `chunk C.3`. Those are the numbers of
SwiftF.A.K.K.²'s design document, not of this project's.

348 files, 80 of them verbatim.

| File here | Original | Commit | Kind | What changed |
| --- | --- | --- | --- | --- |
| `.gitignore` | `SwiftFAKK2:.gitignore` | `08264f3` | adapted | More games' data types, and the reference tools' output |
| `.swift-format` | `SwiftFAKK2:.swift-format` | `d106d0e` | verbatim | Nothing |
| `LICENSE` | `SwiftFAKK2:LICENSE` | `d106d0e` | verbatim | Nothing |
| `NOTICE` | `SwiftFAKK2:NOTICE` | `d106d0e` | adapted | Rewritten for six games: id's map tools, SwiftF.A.K.K.², trademarks |
| `project.yml` | `SwiftFAKK2:project.yml` | `1448314` | adapted | One app, `SwiftRadiant`; the test targets' new names |
| `Reference/build.py` | `SwiftFAKK2:Reference/build.py` | `d106d0e` | adapted | Rewritten: compiles id's Quake, Quake II and Quake III tools from their source folders |
| `Reference/parity.py` | `SwiftFAKK2:Reference/parity.py` | `1448314` | adapted | Rewritten: compares compilers, by game, instead of a port's phases |
| `Scripts/check-imports.sh` | `SwiftFAKK2:Scripts/check-imports.sh` | `1448314` | adapted | Only the frameworks used so far; the module names; no `Editor` |
| `Scripts/check-test-targets.sh` | `SwiftFAKK2:Scripts/check-test-targets.sh` | `08264f3` | adapted | `radianttool` and the `SwiftRadiantEngine` package names |
| `Scripts/check-upstream.sh` | `SwiftFAKK2:Scripts/check-upstream.sh` | `d106d0e` | adapted | Several repositories, named in each row; reads git's trees, so it needs few processes |
| `Scripts/parity.sh` | `SwiftFAKK2:Scripts/parity.sh` | `d106d0e` | adapted | Chooses a game instead of a phase |
| `Scripts/phase-tests.sh` | `SwiftFAKK2:Scripts/phase-tests.sh` | `08264f3` | adapted | No design-document numbers |
| `Scripts/verify.sh` | `SwiftFAKK2:Scripts/verify.sh` | `08264f3` | adapted | The checks that need no build run at once; builds wait in the queue; one app; the game-gating check; no game tables |
| `SwiftRadiant.xcodeproj/project.pbxproj` | `SwiftFAKK2:SwiftFAKK2.xcodeproj/project.pbxproj` | `d106d0e` | adapted | Module names; no phase numbers |
| `SwiftRadiant.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | `SwiftFAKK2:SwiftFAKK2.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | `d106d0e` | verbatim | Nothing |
| `Engine/Package.swift` | `SwiftFAKK2:Engine/Package.swift` | `1448314` | adapted | SwiftRadiant's module table; `radianttool`; tests name the further modules they need |
| `Engine/Sources/RadiantBSP/BSPDecodedLumps.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPDecodedLumps.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantBSP/BSPHeader.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPHeader.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPLightRecords.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLightRecords.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPLump.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLump.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantBSP/BSPLumpTable+Counts.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLumpTable+Counts.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPLumpTable+Geometry.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLumpTable+Geometry.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPLumpTable+Surfaces.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLumpTable+Surfaces.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPLumpTable.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPLumpTable.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPMap.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPMap.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantBSP/BSPRecords.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPRecords.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/BSPTreeRecords.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/BSPTreeRecords.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantBSP/SurfaceFlags.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Maps/SurfaceFlags.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantCollision/Areas/AreaPortals+Flood.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Areas/AreaPortals+Flood.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Areas/AreaPortals.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Areas/AreaPortals.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Map/ClipBox.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Map/ClipBox.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Map/ClipMap.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Map/ClipMap.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantCollision/Map/ClipMapLoader+Patches.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Map/ClipMapLoader+Patches.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantCollision/Map/ClipMapLoader.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Map/ClipMapLoader.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Map/ClipRecords.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Map/ClipRecords.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/CollisionGrid+Subdivision.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/CollisionGrid+Subdivision.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/CollisionGrid.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/CollisionGrid.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchCollide.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchCollide.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchCollideBuilder+Bevels.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchCollideBuilder+Bevels.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchCollideBuilder+Borders.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchCollideBuilder+Borders.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchCollideBuilder.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchCollideBuilder.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchMath.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchMath.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchPlaneTable.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchPlaneTable.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Patches/PatchWinding.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Patches/PatchWinding.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Queries/ClipMap+Boxes.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Queries/ClipMap+Boxes.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Queries/ClipMap+Points.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Queries/ClipMap+Points.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Queries/ClipMap+Visibility.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Queries/ClipMap+Visibility.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Queries/ClipVisitMarks.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Queries/ClipVisitMarks.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantCollision/RadiantCollision.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/FAKKCollision.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+PositionTest.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+PositionTest.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+SightBrush.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+SightBrush.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+SightTrace.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+SightTrace.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+Trace.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+Trace.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+TraceBrush.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+TraceBrush.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/ClipMap+TraceTree.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/ClipMap+TraceTree.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/PatchCollide+Trace.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/PatchCollide+Trace.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/Trace.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/Trace.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/TraceContext.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/TraceContext.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantCollision/Traces/TraceStage.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/TraceStage.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantCollision/Traces/TraceWork.swift` | `SwiftFAKK2:Engine/Sources/FAKKCollision/Traces/TraceWork.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFileSystem/CRC32.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/CRC32.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFileSystem/DeflateStream.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/DeflateStream.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFileSystem/GameArchive.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/GameArchive.swift` | `d106d0e` | adapted | Only what a read-only mount needs: no pak checksums or pure-server state. A PAK is an archive too, and a file is read by its position |
| `Engine/Sources/RadiantFileSystem/GameFilePath.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/GameFilePath.swift` | `d106d0e` | adapted | Module names; reads through `GameFiles`, with no folder to save into; names in a PAK may hold `..` |
| `Engine/Sources/RadiantFileSystem/GameFolder.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/GameFolder.swift` | `d106d0e` | adapted | No listing or writing |
| `Engine/Sources/RadiantFileSystem/GameFolders.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/GameFolders.swift` | `d106d0e` | adapted | Roots, games, a language and the game's archive rule instead of the console variables; refuses a game that isn't a folder's name |
| `Engine/Sources/RadiantFileSystem/OpenedArchives.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/OpenedArchives.swift` | `d106d0e` | adapted | Problems are returned instead of printed to the console; opens PAK archives |
| `Engine/Sources/RadiantFileSystem/PackArchive.swift` | `SwiftQuake2:Engine/Sources/Quake2FileSystem/PAKArchive.swift` | `4330109` | adapted | Rewritten for a read-only mount of any size, with the names' first copy winning |
| `Engine/Sources/RadiantFileSystem/PakOrder.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/PakOrder.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFileSystem/RandomAccessFile.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/RandomAccessFile.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantFileSystem/SearchPath+Languages.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/SearchPath+Languages.swift` | `d106d0e` | adapted | Notices in plain words instead of console messages |
| `Engine/Sources/RadiantFileSystem/SearchPath.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/SearchPath.swift` | `d106d0e` | adapted | Built from `GameFolders`; no pure-server order; each game's own rule for which archives open, and in what order |
| `Engine/Sources/RadiantFileSystem/ZipArchive.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/ZipArchive.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFileSystem/ZipDirectory.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/ZipDirectory.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFileSystem/ZipEntry.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/ZipEntry.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFileSystem/ZipEntryReader.swift` | `SwiftFAKK2:Engine/Sources/FAKKFileSystem/ZipEntryReader.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFoundation/Angles.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Angles.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/Axis.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Axis.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/BinaryReader.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/BinaryReader.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/Bounds.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Bounds.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/ByteWriter.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/ByteWriter.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/EngineError.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/EngineError.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/FixedPointText.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/FixedPointText.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/GamePath.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/GamePath.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/GameText.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/GameText.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/MalformedDataError.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/MalformedDataError.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/MD4.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/MD4.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/NumberPrefix.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/NumberPrefix.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/ParallelStage.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/ParallelStage.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/Plane.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Plane.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/QuakeAngle.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/QuakeAngle.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/Quaternion.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Quaternion.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantFoundation/RitualMath.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/RitualMath.swift` | `d106d0e` | adapted | Only `angleVectors` |
| `Engine/Sources/RadiantFoundation/ScriptWords.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Sounds/ScriptWords.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantFoundation/Vector3.swift` | `SwiftFAKK2:Engine/Sources/FAKKFoundation/Vector3.swift` | `d106d0e` | adapted | `negated`, from `Vector3+Ritual.swift` |
| `Engine/Sources/RadiantImages/FTXImage.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Images/FTXImage.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantImages/JPEGImage.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Images/JPEGImage.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantImages/RGBAImage.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Images/RGBAImage.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantImages/TargaHeader.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Images/TargaHeader.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantImages/TargaImage.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Images/TargaImage.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapBrush.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapBrush.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantMap/MapSource.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapDocument.swift` | `d106d0e` | adapted | Renamed from `MapDocument`; module names |
| `Engine/Sources/RadiantMap/MapNumber.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapNumber.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapPatch.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapPatch.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantMap/MapReader+Primitives.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapReader+Primitives.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapReader.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapReader.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapSurfaceSetting.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapSurfaceSetting.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapTokenizer.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapTokenizer.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantMap/MapWriter.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/MapSource/MapWriter.swift` | `d106d0e` | adapted | `MapDocument` renamed `MapSource` |
| `Engine/Sources/RadiantModels/Model/TikiModel+Animations.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Animations.swift` | `d106d0e` | adapted | Module names. Kept there: the later changes serve the game's renderer, and Phase 12's TIKI viewer decides on them |
| `Engine/Sources/RadiantModels/Model/TikiModel+Batch.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Batch.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantModels/Model/TikiModel+Commands.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Commands.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Model/TikiModel+Description.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Description.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Model/TikiModel+LerpedTags.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+LerpedTags.swift` | `d106d0e` | adapted | Module names. Kept there: the later changes serve the game's renderer, and Phase 12's TIKI viewer decides on them |
| `Engine/Sources/RadiantModels/Model/TikiModel+Loading.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Loading.swift` | `d106d0e` | adapted | Module names. Kept there: the later changes serve the game's renderer, and Phase 12's TIKI viewer decides on them |
| `Engine/Sources/RadiantModels/Model/TikiModel+Tags.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel+Tags.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Model/TikiModel.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Model/TikiModel.swift` | `d106d0e` | adapted | Module names. Kept there: the later changes serve the game's renderer, and Phase 12's TIKI viewer decides on them |
| `Engine/Sources/RadiantModels/ModelLimits.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/ModelLimits.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantModels/ModelReading.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/ModelReading.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiFlattener.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiFlattener.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiModelDefinition.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiModelDefinition.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiParser+Animations.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiParser+Animations.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiParser+Commands.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiParser+Commands.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiParser+Setup.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiParser+Setup.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiParser.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiParser.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiScript.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiScript.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiSurfaceDefinition+Matching.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiSurfaceDefinition+Matching.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Script/TikiTokens.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Script/TikiTokens.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/AnimationSample.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/AnimationSample.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantModels/Skeletal/BonePose.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/BonePose.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/SkeletalAnimation.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/SkeletalAnimation.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/SkeletalMesh.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/SkeletalMesh.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/SkeletalModel+Surfaces.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/SkeletalModel+Surfaces.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/SkeletalModel.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/SkeletalModel.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Skeletal/SkeletalPose.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/Skeletal/SkeletalPose.swift` | `d106d0e` | adapted | No controller from angles, which needed the rest of `RitualMath` |
| `Engine/Sources/RadiantModels/TagOrientation.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/TagOrientation.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/TAN/TANModel+Frames.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/TAN/TANModel+Frames.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/TAN/TANModel.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/TAN/TANModel.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/TAN/TANSurface.swift` | `SwiftFAKK2:Engine/Sources/FAKKTiki/TAN/TANSurface.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantModels/Still/BrushModelLumps.swift` | `SwiftQuake:Engine/Sources/QuakeAssets/BSPMap.swift` | `9cb6916` | adapted | Item boxes only: version 29, the first model's faces, the first size of each texture (also from `BSPMap+Records.swift` and `BSPMap+Textures.swift`; goes with `StillModel+BrushModel.swift`) |
| `Engine/Sources/RadiantModels/Still/StillModel+MD2.swift` | `SwiftQuake2:Engine/Sources/Quake2Assets/Models/MD2Model.swift` | `03e25c2` | adapted | First frame and skin; the command list isn't read; corners split by their place on the skin (also from `MD2Header.swift`) |
| `Engine/Sources/RadiantModels/Still/StillModel+MD3.swift` | `SwiftQuake3:Engine/Sources/Quake3Assets/Models/MD3Model.swift` | `ade7ea4` | adapted | First frame; tags and frame boxes aren't read; the file format's limits (also from `ModelSurface.swift` and `ModelFrame.swift`) |
| `Engine/Sources/RadiantModels/Still/StillModel+MDL.swift` | `SwiftQuake:Engine/Sources/QuakeAssets/AliasModel.swift` | `9cb6916` | adapted | First skin and frame; corners on the seam split; the turning order reversed; WinQuake's limits relaxed (also from `PackedVertex.swift`) |
| `Engine/Sources/RadiantShaders/ShaderDefinition.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderDefinition.swift` | `aaf042c` | adapted | Reads the editor's own opacity, `qer_trans`; without `subdivisions`, which only their drawing uses |
| `Engine/Sources/RadiantShaders/ShaderFile+Body.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderFile+Body.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantShaders/ShaderFile.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderFile.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantShaders/ShaderLibrary.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderLibrary.swift` | `08264f3` | adapted | Module names; no design-document number; can be made from scripts that are parsed already; the rule is named for which definition counts, as games differ |
| `Engine/Sources/RadiantShaders/ShaderToken.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderToken.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantShaders/ShaderVocabulary.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/ShaderVocabulary.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantShaders/TextureReference.swift` | `SwiftFAKK2:Engine/Sources/FAKKAssets/Shaders/TextureReference.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Driver/AllVisible.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/AllVisible.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Driver/GameShaders.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/GameShaders.swift` | `08264f3` | adapted | Reads through `GameFiles`; no temporary folder to close; made from files that are open already |
| `Engine/Sources/RadiantTech3Compiler/Driver/MapCompileOptions.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/MapCompileOptions.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Driver/MapCompiler+Light.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/MapCompiler+Light.swift` | `d106d0e` | adapted | Module names; followed and stopped by a `WorkMonitor` |
| `Engine/Sources/RadiantTech3Compiler/Driver/MapCompiler.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/MapCompiler.swift` | `d106d0e` | adapted | Module names; no design-document number; followed and stopped by a `WorkMonitor`; throws `MapCompileError`, with a leak's points |
| `Engine/Sources/RadiantTech3Compiler/Driver/MapCompileResult.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Driver/MapCompileResult.swift` | `d106d0e` | adapted | Keeps the portals and the messages |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Brush+Split.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Brush+Split.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Brush.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Brush.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/BSPTree+Areas.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/BSPTree+Areas.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/BSPTree+Brushes.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/BSPTree+Brushes.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/BSPTree+Flood.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/BSPTree+Flood.swift` | `d106d0e` | adapted | The leak's trail names its entity |
| `Engine/Sources/RadiantTech3Compiler/Geometry/BSPTree+Portals.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/BSPTree+Portals.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/BSPTree.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/BSPTree.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/CRTQuickSort.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/CRTQuickSort.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/DrawSurface.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/DrawSurface.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/FaceBSP.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/FaceBSP.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Emit.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Emit.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Filter.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Filter.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Fog.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Fog.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Lightmaps.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Lightmaps.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Models.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Models.swift` | `d106d0e` | adapted | Module names; can be stopped; counts its progress |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Patches.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Patches.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Sides.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Sides.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+StaticModels.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+StaticModels.swift` | `d106d0e` | adapted | Module names; can be stopped; counts its progress |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompile+Write.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompile+Write.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryCompiler.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryCompiler.swift` | `d106d0e` | adapted | Module names; can be stopped; counts its progress; keeps the messages and the leak's entity |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryEntity.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryEntity.swift` | `d106d0e` | adapted | Module names; its place in the map's file |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryMath.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryMath.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryOptions.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryOptions.swift` | `d106d0e` | adapted | Module names; no design-document number |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryShaders+Keywords.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryShaders+Keywords.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/GeometryShaders.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/GeometryShaders.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/LightmapAllocator.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/LightmapAllocator.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/MapLoader+Bevels.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/MapLoader+Bevels.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/MapLoader+Brush.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/MapLoader+Brush.swift` | `d106d0e` | adapted | Module names; a message for each brush it leaves out |
| `Engine/Sources/RadiantTech3Compiler/Geometry/MapLoader+Origin.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/MapLoader+Origin.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/MapLoader.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/MapLoader.swift` | `d106d0e` | adapted | Module names; keeps messages, with places in the map's file |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Mesh+Normals.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Mesh+Normals.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Mesh+Quads.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Mesh+Quads.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Mesh+Subdivide.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Mesh+Subdivide.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Mesh.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Mesh.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/PlaneSet.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/PlaneSet.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/PortalFileWriter.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/PortalFileWriter.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/ShaderInfo.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/ShaderInfo.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/ShaderTable.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/ShaderTable.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/StaticModelPlacement.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/StaticModelPlacement.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Geometry/TJunctionFixer+Lines.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/TJunctionFixer+Lines.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/TJunctionFixer+Surface.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/TJunctionFixer+Surface.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/TJunctionFixer.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/TJunctionFixer.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Winding+Clip.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Winding+Clip.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/Winding.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/Winding.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Geometry/X87Trig.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Geometry/X87Trig.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Light/LightEntityKeys.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightEntityKeys.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightFacet.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightFacet.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightGrid.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightGrid.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightInput.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightInput.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightMath.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightMath.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightMesh+Subdivide.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightMesh+Subdivide.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightMesh.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightMesh.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSource+Entities.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSource+Entities.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSource+Surfaces.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSource+Surfaces.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSource.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSource.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSphere+Order.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSphere+Order.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSphere.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSphere.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightStage+Extra.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightStage+Extra.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightStage+Surfaces.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightStage+Surfaces.swift` | `d106d0e` | adapted | Module names; a large surface can be stopped |
| `Engine/Sources/RadiantTech3Compiler/Light/LightStage.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightStage.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSun.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSun.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightSurfaceTest.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightSurfaceTest.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightTracer.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightTracer.swift` | `d106d0e` | adapted | Module names; the scratch space knows what stops the work |
| `Engine/Sources/RadiantTech3Compiler/Light/LightTraceTree.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightTraceTree.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightWinding.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightWinding.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/LightWorld.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/LightWorld.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Light/MapLighter.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Light/MapLighter.swift` | `d106d0e` | adapted | Module names; followed and stopped by a `WorkMonitor` |
| `Engine/Sources/RadiantTech3Compiler/Output/BSPFile.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Output/BSPFile.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Output/BSPWriter+Records.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Output/BSPWriter+Records.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Output/BSPWriter+Surfaces.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Output/BSPWriter+Surfaces.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Output/BSPWriter.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Output/BSPWriter.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Vis/ClusterVisibility.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/ClusterVisibility.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/FlowSchedule.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/FlowSchedule.swift` | `d106d0e` | adapted | Module names; no design-document number; the cost of each portal, for the progress |
| `Engine/Sources/RadiantTech3Compiler/Vis/PortalFile+Reading.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/PortalFile+Reading.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Vis/PortalFile+Writing.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/PortalFile+Writing.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/PortalFile.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/PortalFile.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Vis/PortalFlow+Clip.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/PortalFlow+Clip.swift` | `d106d0e` | adapted | Module names |
| `Engine/Sources/RadiantTech3Compiler/Vis/PortalFlow.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/PortalFlow.swift` | `d106d0e` | adapted | Module names; can be stopped |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisibilityCompiler.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisibilityCompiler.swift` | `d106d0e` | adapted | Module names; no design-document number; followed and stopped by a `WorkMonitor` |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisParallel.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisParallel.swift` | `d106d0e` | adapted | Module names; no design-document number; can be stopped; counts its progress |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisPortalGraph+BaseVis.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisPortalGraph+BaseVis.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisPortalGraph.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisPortalGraph.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisSeparators.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisSeparators.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisWinding+Chop.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisWinding+Chop.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/RadiantTech3Compiler/Vis/VisWinding.swift` | `SwiftFAKK2:Engine/Sources/FAKKMapCompiler/Vis/VisWinding.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Sources/radianttool/CompileCommand.swift` | `SwiftFAKK2:Engine/Sources/fakktool/CompileCommand.swift` | `d106d0e` | adapted | `--game` is required; `-data` names the game's folder; the options are read by `MapCompileOptions.apply` |
| `Engine/Sources/radianttool/RadiantTool.swift` | `SwiftFAKK2:Engine/Sources/fakktool/FAKKTool.swift` | `aaf042c` | adapted | Only `compile`; SwiftRadiant's banner |
| `Engine/Tests/RadiantBSPTests/BSPMalformedTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/BSPMalformedTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantBSPTests/BSPMapTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/BSPMapTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantBSPTests/BSPSampleMap.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/BSPSampleMap.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantBSPTests/Fixtures/bsp-census.txt` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/Fixtures/bsp-census.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantBSPTests/ParallelMapLoadingTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ParallelMapLoadingTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/AllocationCounter.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/AllocationCounter.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantCollisionTests/AreaPortalsTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/AreaPortalsTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/ClipDump.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/ClipDump.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/ClipMapTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/ClipMapTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/ClipSampleMap.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/ClipSampleMap.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/Fixtures/collision-traces.txt` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/Fixtures/collision-traces.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantCollisionTests/Fixtures/patch-collides.txt` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/Fixtures/patch-collides.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantCollisionTests/Fixtures/visibility-all.txt` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/Fixtures/visibility-all.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantCollisionTests/Fixtures/visibility-areas.txt` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/Fixtures/visibility-areas.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantCollisionTests/ParallelClipMapTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/ParallelClipMapTests.swift` | `d106d0e` | adapted | Module names; reads through `GameFiles`, with no folder to save into |
| `Engine/Tests/RadiantCollisionTests/PatchCollideRetailTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/PatchCollideRetailTests.swift` | `d106d0e` | adapted | Module names; reads through `GameFiles`, with no folder to save into |
| `Engine/Tests/RadiantCollisionTests/PatchCollideTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/PatchCollideTests.swift` | `aaf042c` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/PatchDump.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/PatchDump.swift` | `d106d0e` | adapted | Module names; reads through `GameFiles`, with no folder to save into |
| `Engine/Tests/RadiantCollisionTests/TraceGolden.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/TraceGolden.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/TraceSampleTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/TraceSampleTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/TraceStageTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/TraceStageTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/TraceTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/TraceTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantCollisionTests/VisibilityAreaTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKCollisionTests/VisibilityAreaTests.swift` | `d106d0e` | adapted | Module names; reads through `GameFiles`, with no folder to save into |
| `Engine/Tests/RadiantFileSystemTests/Fixtures/deflate.tsv` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/Fixtures/deflate.tsv` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantFileSystemTests/Fixtures/precedence.json` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/Fixtures/precedence.json` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantFileSystemTests/Fixtures/retail-mount-windows.txt` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/Fixtures/retail-mount-windows.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantFileSystemTests/PrecedenceTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/PrecedenceTests.swift` | `d106d0e` | adapted | Builds `GameFolders` from the fixture's settings; prints through `ConsoleListing` |
| `Engine/Tests/RadiantFileSystemTests/RetailMountTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/RetailMountTests.swift` | `d106d0e` | adapted | Compares where each file is found; no pure-server checks |
| `Engine/Tests/RadiantFileSystemTests/ZipArchiveTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFileSystemTests/ZipArchiveTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantFoundationTests/BinaryReaderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFoundationTests/BinaryReaderTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantFoundationTests/FixedPointTextTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFoundationTests/FixedPointTextTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantFoundationTests/GameTextTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFoundationTests/GameTextTests.swift` | `08264f3` | adapted | No info strings, no filters |
| `Engine/Tests/RadiantFoundationTests/ParallelStageTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFoundationTests/ParallelStageTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantFoundationTests/QuakeMathTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKFoundationTests/QuakeMathTests.swift` | `d106d0e` | adapted | No direction table |
| `Engine/Tests/RadiantImagesTests/ImageDecodingTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ImageDecodingTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantImagesTests/ImageJPEGTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ImageJPEGTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantImagesTests/ImageRetailTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ImageRetailTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantMapTests/MapReaderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/MapReaderTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantMapTests/MapSourcesTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/MapSourcesTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantMapTests/MapTokenizerTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/MapTokenizerTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/Fixtures/skeletal-tags.txt` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/Fixtures/skeletal-tags.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantModelsTests/Fixtures/tiki-queries.txt` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/Fixtures/tiki-queries.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantModelsTests/ModelMalformedTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/ModelMalformedTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/ModelRetailTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/ModelRetailTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/ModelSampleFiles.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/ModelSampleFiles.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/SkeletalBlendTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/SkeletalBlendTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/SkeletalPoseTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/SkeletalPoseTests.swift` | `d106d0e` | adapted | No controller from angles |
| `Engine/Tests/RadiantModelsTests/SkeletalRetailFiles.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/SkeletalRetailFiles.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/SkeletalTagTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/SkeletalTagTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/TikiGrammarTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/TikiGrammarTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/TikiIncludeTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/TikiIncludeTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantModelsTests/TikiModelQueryTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/TikiModelQueryTests.swift` | `d106d0e` | adapted | Module names; `RetailAssets` |
| `Engine/Tests/RadiantModelsTests/TikiQueryTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTikiTests/TikiQueryTests.swift` | `d106d0e` | adapted | Module names; `RetailAssets` |
| `Engine/Tests/RadiantShadersTests/Fixtures/shader-report.txt` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/Fixtures/shader-report.txt` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantShadersTests/ShaderParsingTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ShaderParsingTests.swift` | `08264f3` | adapted | Module names |
| `Engine/Tests/RadiantShadersTests/ShaderReportTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ShaderReportTests.swift` | `08264f3` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/MapCompilerFarplaneTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/MapCompilerFarplaneTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/MapCompilerTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/MapCompilerTests.swift` | `d106d0e` | adapted | No shader library to close; a leak is a `MapCompileError` |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/MapTree.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/MapTree.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/OracleCompiles.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/OracleCompiles.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/OracleDeterminismTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/OracleDeterminismTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/OracleLightTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/OracleLightTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Driver/OracleVisibilityTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Driver/OracleVisibilityTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/GeometryArchiveTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/GeometryArchiveTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/GeometryCompilerTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/GeometryCompilerTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/GeometryOracleTests+Lumps.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/GeometryOracleTests+Lumps.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/GeometryOracleTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/GeometryOracleTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/GeometryTestData.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/GeometryTestData.swift` | `08264f3` | adapted | Module names; reads through `GameFiles`, with no folder to save into |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/OracleComparison+Counts.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/OracleComparison+Counts.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/OracleComparison+Surfaces.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/OracleComparison+Surfaces.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/OracleComparison.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/OracleComparison.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/RitualBugSwitchTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/RitualBugSwitchTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/RoundingTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/RoundingTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/StaticModelTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/StaticModelTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/TestMaps.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/TestMaps.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantTech3CompilerTests/Geometry/TJunctionOrderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Geometry/TJunctionOrderTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Light/LightComparison.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Light/LightComparison.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Light/LightOracleTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Light/LightOracleTests.swift` | `d106d0e` | adapted | Module names; the environment key; light can throw |
| `Engine/Tests/RadiantTech3CompilerTests/Light/LightPieceTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Light/LightPieceTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Light/LightRoundingTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Light/LightRoundingTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Output/BSPChecksumTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Output/BSPChecksumTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Output/BSPWriterTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Output/BSPWriterTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/FarplaneTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/FarplaneTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/PortalFileTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/PortalFileTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/PortalOrderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/PortalOrderTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/SeparatorCacheTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/SeparatorCacheTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/Swamp1VisibilityTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/Swamp1VisibilityTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/VisibilityCompilerTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/VisibilityCompilerTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTech3CompilerTests/Vis/VisibilityDeterminismTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKMapCompilerTests/Vis/VisibilityDeterminismTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTestSupport/ByteBuilder.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/ByteBuilder.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantTestSupport/ExampleMaps.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/ExampleMaps.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTestSupport/MapSources.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/MapSources.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTestSupport/ReferenceTrace.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/ReferenceTrace.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTestSupport/ReportFixture.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/ReportFixture.swift` | `d106d0e` | adapted | Shared by every module's tests |
| `Engine/Tests/RadiantTestSupport/RetailAssets.swift` | `SwiftFAKK2:Engine/Tests/FAKKAssetsTests/RetailAssets.swift` | `d106d0e` | adapted | One helper for every module's retail tests, on `GameFiles` |
| `Engine/Tests/RadiantTestSupport/RetailData.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/RetailData.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTestSupport/RetailRelease.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/RetailRelease.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantTestSupport/Tags.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/Tags.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTestSupport/TemporaryWorkspace.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/TemporaryWorkspace.swift` | `d106d0e` | verbatim | Nothing |
| `Engine/Tests/RadiantTestSupport/TraceFixture.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/TraceFixture.swift` | `08264f3` | verbatim | Nothing |
| `Engine/Tests/RadiantTestSupport/ZipBuilder.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupport/ZipBuilder.swift` | `d106d0e` | adapted | Module names; no phase numbers |
| `Engine/Tests/RadiantTestSupportTests/ByteBuilderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupportTests/ByteBuilderTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTestSupportTests/RetailDataTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupportTests/RetailDataTests.swift` | `d106d0e` | adapted | Module names; the environment key |
| `Engine/Tests/RadiantTestSupportTests/RetailReleaseTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupportTests/RetailReleaseTests.swift` | `d106d0e` | adapted | Module names |
| `Engine/Tests/RadiantTestSupportTests/ZipBuilderTests.swift` | `SwiftFAKK2:Engine/Tests/FAKKTestSupportTests/ZipBuilderTests.swift` | `d106d0e` | adapted | Module names |
