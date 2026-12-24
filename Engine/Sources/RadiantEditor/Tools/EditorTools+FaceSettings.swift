// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_SetTexture and FindReplaceTextures, id's q3radiant/SELECT.CPP; SetFaceTexdef, id's
// q3radiant/Brush.cpp
import RadiantGames
import RadiantMap

extension EditorTools {
    // MARK: Flags and settings

    /// Turns a surface flag of the selected faces on or off.
    ///
    /// Where faces have flags of their own it is one of them. Where shaders have them, the face gets what differs from
    /// its shader.
    ///
    /// - Parameters:
    ///   - bits: The flag's bit.
    ///   - isOn: Whether it is turned on.
    public func setFlag(_ bits: UInt32, isOn: Bool) {
        let features = session.profile.features
        guard let flag = session.profile.surfaceFlags.first(where: { $0.bits == bits }) else { return }
        changeFaces(isOn ? "Set Surface Flag" : "Clear Surface Flag") { face, _, _ in
            let facts = textureFacts(face.texture)
            if features.contains(.faceFlags) {
                var flags = face.flags ?? facts.flags
                let old = UInt32(bitPattern: flags.surfaceFlags)
                flags.surfaceFlags = Int32(bitPattern: isOn ? old | bits : old & ~bits)
                face.flags = flags
            } else if features.contains(.faceParameters) {
                face.settings.removeAll { $0 == .addParameter(flag.name) || $0 == .removeParameter(flag.name) }
                let isInShader = facts.surfaceFlags & bits != 0
                if isOn, !isInShader { face.settings.append(.addParameter(flag.name)) }
                if !isOn, isInShader { face.settings.append(.removeParameter(flag.name)) }
            }
        }
    }

    /// Whether brushes are selected and the game's compiler tells detail from structure.
    public var canSetDetail: Bool { !session.settledSelection.isEmpty && detailFlag != nil }

    /// The flag that makes a brush detail, or `nil` when the game's compiler has none.
    private var detailFlag: FlagDefinition? {
        guard session.profile.features.contains(.detailBrushes) else { return nil }
        return session.profile.contentFlags.first { $0.name == "detail" }
    }

    /// Makes the selected brushes detail, which the compiler leaves out of the visibility calculation, or structural.
    ///
    /// - Parameter isDetail: Whether they become detail.
    public func setDetail(_ isDetail: Bool) {
        guard canSetDetail, let bits = detailFlag?.bits else { return }
        let hasFaceFlags = session.profile.features.contains(.faceFlags)
        changeFaces(isDetail ? "Make Detail" : "Make Structural") { face, _, _ in
            // Where faces have flags of their own, writing any gives up those of the texture.
            let usual = hasFaceFlags ? textureFacts(face.texture).flags : nil
            var flags = face.flags ?? usual ?? MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0)
            let old = UInt32(bitPattern: flags.contents)
            guard old & bits != (isDetail ? bits : 0) else { return }
            flags.contents = Int32(bitPattern: isDetail ? old | bits : old & ~bits)
            face.flags = flags
        }
    }

    /// Sets one of the numbers that the game keeps on each face.
    ///
    /// - Parameters:
    ///   - setting: The number.
    ///   - value: Its new value, or `nil` for what the texture says.
    public func setSetting(_ setting: FaceSetting, to value: Double?) {
        let isValue = setting == .light && session.profile.features.contains(.faceLightValue)
        changeFaces(setting.changeName) { face, _, _ in
            if isValue {
                let facts = textureFacts(face.texture)
                var flags = face.flags ?? facts.flags
                flags.value = value.map { Int32($0.rounded().clamped(to: -0x8000_0000...0x7FFF_FFFF)) } ?? facts.value
                face.flags = flags
            } else {
                face.settings.set(setting, to: value)
            }
        } patches: { patch in
            if !isValue { patch.settings.set(setting, to: value) }
        }
    }

    /// Sets the colour of the light that faces give off.
    ///
    /// - Parameters:
    ///   - color: Red, green and blue from 0 to 1, or `nil` for what the texture says.
    ///   - faces: The faces, or `nil` for what is selected.
    ///   - objects: The brushes and entities, or `nil` for what is selected.
    public func setLightColor(
        _ color: SIMD3<Double>?, of faces: Set<MapFaceID>? = nil, in objects: Set<MapDocument.ObjectID>? = nil
    ) {
        changeFaces("Change Light Color", of: faces, in: objects) { face, _, _ in
            let place = face.settings.firstIndex { if case .color = $0 { true } else { false } }
            face.settings.replace(at: place, with: color.map(MapSurfaceSetting.color))
        }
    }
}
