// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
public import RadiantGeometry
import RadiantMap

/// What is known about the faces whose textures the commands change: the selected ones, or all of the selected brushes.
///
/// ```swift
/// let facts = FaceFacts(tools)
/// facts.numbers[.angle]  // .same(90), or .mixed when the faces differ
/// ```
public struct FaceFacts: Equatable, Sendable {
    /// The number of faces.
    public private(set) var count = 0

    /// The number of patches.
    public private(set) var patchCount = 0

    /// The texture, or `nil` when nothing with one is selected.
    public private(set) var texture: Answer<String>?

    /// The numbers of the placement, which patches don't have.
    public private(set) var numbers: [TextureNumber: Answer<Double>] = [:]

    /// Whether each surface flag is on, by its bit, in games whose faces can have them.
    public private(set) var flags: [UInt32: Answer<Bool>] = [:]

    /// The numbers the game keeps on faces, with `nil` where the texture decides.
    public private(set) var settings: [FaceSetting: Answer<Double?>] = [:]

    /// The colour of the light the faces give off, with `nil` where the texture decides.
    public private(set) var lightColor: Answer<SIMD3<Double>?>?

    /// A Boolean value that indicates whether nothing with a texture is selected.
    public var isEmpty: Bool { count == 0 && patchCount == 0 }

    /// Works out what is known about what is selected.
    ///
    /// - Parameter tools: The map's tools.
    @MainActor
    public init(_ tools: EditorTools) {
        let (session, facts) = (tools.session, tools.textureFacts)
        let (document, profile) = (session.document, session.profile)
        let targets = document.surfaces(objects: session.selection, faces: session.faces)
        guard !targets.isEmpty else { return }
        for entity in document.entities {
            for primitive in entity.primitives {
                guard let chosen = targets[primitive.id] else { continue }
                switch primitive {
                case .brush(let brush):
                    for index in chosen ?? Set(brush.faces.indices) where brush.faces.indices.contains(index) {
                        add(brush.faces[index], facts: facts(brush.faces[index].texture), profile: profile)
                    }
                case .patch(let patch):
                    patchCount += 1
                    Answer.add(patch.shape.texture, to: &texture)
                    if !profile.features.contains(.faceLightValue) { add(patch.shape.settings) }
                case .unknown: break
                }
            }
        }
    }

    /// Adds a face.
    ///
    /// - Parameters:
    ///   - face: The face.
    ///   - facts: What its texture gives it.
    ///   - profile: The map's game.
    private mutating func add(_ face: MapDocument.Face, facts: TextureFacts, profile: GameProfile) {
        count += 1
        Answer.add(face.texture, to: &texture)
        for number in TextureNumber.allCases {
            Answer.add(face.projection.value(of: number, pictureSize: facts.size), to: &numbers[number])
        }
        let hasOwnFlags = profile.features.contains(.faceFlags)
        if hasOwnFlags || profile.features.contains(.faceParameters) {
            var bits = facts.surfaceFlags
            if hasOwnFlags, let flags = face.flags { bits = UInt32(bitPattern: flags.surfaceFlags) }
            for flag in profile.surfaceFlags {
                var isOn = bits & flag.bits != 0
                if face.settings.contains(.addParameter(flag.name)) { isOn = true }
                if face.settings.contains(.removeParameter(flag.name)) { isOn = false }
                Answer.add(isOn, to: &flags[flag.bits])
            }
        }
        if profile.features.contains(.faceLightValue) {
            Answer.add(Double(face.flags?.value ?? facts.value), to: &settings[.light])
        } else {
            add(face.settings)
        }
    }

    /// Adds the settings of a face or a patch.
    ///
    /// - Parameter entries: The settings.
    private mutating func add(_ entries: [MapSurfaceSetting]) {
        for setting in FaceSetting.allCases { Answer.add(entries.value(of: setting), to: &settings[setting]) }
        var color: SIMD3<Double>?
        for case .color(let value) in entries { color = value }
        Answer.add(color, to: &lightColor)
    }
}
