// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadSkb` and `SkbModel::findBone` in the reference's `engine/formats/src/skeletal.cpp` (Ritual's
// `skelHeader_t` in `qfiles.h`)
import RadiantFoundation

/// A skeletal model (`.skb`): a skeleton of named bones and the surfaces skinned to it (`SkbModel`).
///
/// The file starts with a 92-byte header: ident `SKL `, version, name, surface and bone counts, and offsets of the
/// bones, the surfaces and the end. Versions 1, 2 and 3 share one layout, except that version 1 bones have no
/// flags. Animations come from separate ``SkeletalAnimation`` files.
///
/// ```swift
/// let model = try SkeletalModel(bytes: bytes, file: "models/players/newjulie/julie_base.skb")
/// let head = model.boneIndex(named: "Bip01 Head")
/// ```
public struct SkeletalModel: Equatable, Sendable {
    /// The file's ident, `SKL ` read as a little-endian integer.
    public static let ident: UInt32 = 0x204C_4B53

    /// The newest version; versions 1 and 2 load too.
    public static let version: Int32 = 3

    /// The size of the header in bytes.
    static let headerSize = 92

    /// The size of a bone record in bytes, in versions 2 and 3; version 1 bones have no flags.
    static let boneSize = 72

    /// The name stored in the file.
    public var name: String

    /// The bones, parents before children.
    public var bones: [SkeletalBone]

    /// The surfaces.
    public var surfaces: [SkeletalSurface]

    /// Decodes a skeletal model file.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is shorter than its header, has the wrong ident or a version
    ///   outside 1...3, has a bone count outside 1...100 or more than 32 surfaces, a bone whose parent does not
    ///   come before it, or any count, offset or index that points outside the file or its tables.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        guard bytes.count >= Self.headerSize else {
            throw MalformedDataError(file: file, section: "header", offset: 0, reason: "shorter than the header")
        }
        var header = BinaryReader(bytes, file: file, section: "header")
        guard try header.read(UInt32.self) == Self.ident else { throw header.malformed("wrong ident, not SKL") }
        let versionReader = header
        let version = try header.read(Int32.self)
        guard (1...Self.version).contains(version) else {
            throw versionReader.malformed("wrong version \(version)")
        }
        name = try header.readModelName(width: 64, of: "model")
        let layout = try SkeletalModelLayout(reading: &header, fileSize: bytes.count)
        let whole = BinaryReader(bytes, file: file)
        bones = try Self.readBones(from: whole, layout: layout, version: version)
        surfaces = try Self.readSurfaces(from: whole, layout: layout)
    }

    /// Returns the index of the first bone with a name, ignoring case (`SkbModel::findBone`).
    ///
    /// - Parameter wanted: The bone's name.
    /// - Returns: The index, or `nil` when no bone has the name.
    public func boneIndex(named wanted: String) -> Int? {
        let key = wanted.lowercasedASCII
        return bones.firstIndex { $0.name.lowercasedASCII == key }
    }

    /// Reads the bones and checks that each parent comes before its child.
    ///
    /// - Parameters:
    ///   - file: A reader over the whole file.
    ///   - layout: The header's counts and offsets.
    ///   - version: The file's version, which decides whether bones have flags.
    /// - Returns: The bones.
    /// - Throws: ``MalformedDataError`` when the bones lie outside the file or a parent is out of order.
    private static func readBones(
        from file: BinaryReader, layout: SkeletalModelLayout, version: Int32
    ) throws(MalformedDataError) -> [SkeletalBone] {
        let size = version == 1 ? boneSize - 4 : boneSize
        guard ModelRange.fits(layout.bonesOffset, count: layout.boneCount * size, within: layout.end) else {
            throw MalformedDataError(
                file: file.file, section: "bones", offset: layout.bonesOffset, reason: "bones out of range")
        }
        var reader = try file.section("bones", at: layout.bonesOffset, count: layout.boneCount * size)
        var bones: [SkeletalBone] = []
        bones.reserveCapacity(layout.boneCount)
        for index in 0..<layout.boneCount {
            let parentReader = reader
            let parent = try reader.readInt()
            let flags = version == 1 ? 0 : try reader.read(Int32.self)
            let name = try reader.readModelName(width: 64, of: "bone \(index)")
            // Parents precede children, so a pose composes in one pass.
            guard parent == -1 || ModelRange.contains(parent, below: index) else {
                throw parentReader.malformed("bone \(index) parent out of range")
            }
            bones.append(SkeletalBone(name: name, parent: parent == -1 ? nil : parent, flags: flags))
        }
        return bones
    }
}

/// The counts and offsets of a skeletal model's header, checked against the limits and the file's size.
struct SkeletalModelLayout {
    /// The number of surfaces, 0...32.
    let surfaceCount: Int

    /// The number of bones, 1...100.
    let boneCount: Int

    /// The offset of the bones.
    let bonesOffset: Int

    /// The offset of the first surface.
    let surfacesOffset: Int

    /// The end offset, inside the file; every table lies before it.
    let end: Int

    /// Reads the counts and offsets that follow the name.
    ///
    /// - Parameters:
    ///   - header: The header reader, just past the name.
    ///   - fileSize: The file's size in bytes.
    /// - Throws: ``MalformedDataError`` when a count is outside its limits or the end is past the file.
    init(reading header: inout BinaryReader, fileSize: Int) throws(MalformedDataError) {
        let countsReader = header
        surfaceCount = try header.readInt()
        boneCount = try header.readInt()
        bonesOffset = try header.readInt()
        surfacesOffset = try header.readInt()
        let endReader = header
        end = try header.readInt()
        guard (1...ModelLimits.bones).contains(boneCount) else {
            throw countsReader.malformed("bone count \(boneCount) outside 1...\(ModelLimits.bones)")
        }
        guard (0...ModelLimits.surfaces).contains(surfaceCount) else {
            throw countsReader.malformed("surface count \(surfaceCount) exceeds the limit \(ModelLimits.surfaces)")
        }
        guard end >= 0, end <= fileSize else { throw endReader.malformed("end offset is past the file") }
    }
}
