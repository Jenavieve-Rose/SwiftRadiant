// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantMap
import Testing

@testable import RadiantGames

/// Nothing in a profile contradicts the rest of it.
@Suite("Profile consistency")
struct ProfileConsistencyTests {
    @Test("Map rules follow each game's compiler")
    func mapRules() {
        #expect(GameProfile.all.map(\.map.formats.first) == Array(repeating: .standard, count: 4))
        // Only id's first compiler lets a texture's name start with #.
        #expect(GameProfile.all.filter { $0.map.comments == .slashes }.map(\.id) == [.quake])
        // Ritual's compiler keeps the fraction of a rotation.
        #expect(GameProfile.all.filter { !$0.map.hasWholeRotation }.map(\.id) == [.fakk2])
        #expect(GameProfile.all.filter { !$0.map.hasWholeShifts }.isEmpty)
        #expect(GameProfile.all.filter { !$0.map.hasFaceFlags }.map(\.id) == [.quake])
    }

    @Test("Surface and content flags have one bit and one name each", arguments: GameProfile.all)
    func flags(_ profile: GameProfile) {
        for flags in [profile.surfaceFlags, profile.contentFlags] {
            #expect(flags.allSatisfy { $0.bits.nonzeroBitCount == 1 })
            #expect(Set(flags.map(\.bits)).count == flags.count)
            #expect(Set(flags.map(\.name)).count == flags.count)
            #expect(flags.allSatisfy { !$0.help.isEmpty })
        }
    }

    @Test("The bits are those of the games' own headers")
    func knownBits() {
        let quake2 = GameProfile.profile(for: .quake2)
        #expect(quake2.surfaceFlags.first { $0.name == "sky" }?.bits == 0x4)
        #expect(quake2.contentFlags.first { $0.name == "detail" }?.bits == 0x800_0000)
        #expect(quake2.contentFlags.first { $0.name == "ladder" }?.bits == 0x2000_0000)
        let quake3 = GameProfile.profile(for: .quake3)
        #expect(quake3.surfaceFlags.first { $0.name == "hint" }?.bits == 0x100)
        #expect(quake3.contentFlags.first { $0.name == "nodrop" }?.bits == 0x8000_0000)
        let fakk2 = GameProfile.profile(for: .fakk2)
        #expect(fakk2.surfaceFlags.first { $0.name == "hint" }?.bits == 0x100_0000)
        #expect(fakk2.contentFlags.first { $0.name == "cameraclip" }?.bits == 0x4_0000)
        #expect(GameProfile.profile(for: .quake).surfaceFlags.isEmpty)
    }

    @Test("Each stage's switches are unique and their defaults allowed", arguments: GameProfile.all)
    func options(_ profile: GameProfile) {
        for stage in profile.stages {
            #expect(Set(stage.options.map(\.flag)).count == stage.options.count)
            for option in stage.options {
                #expect(option.flag.hasPrefix("-") && !option.title.isEmpty && !option.help.isEmpty)
                if case .number(let number) = option.kind { #expect(number.range.contains(number.standard)) }
            }
        }
    }

    @Test("A stage at its defaults passes no switches; a change passes one")
    func arguments() throws {
        let geometry = try #require(GameProfile.profile(for: .quake).stages.first)
        var settings = StageSettings()
        #expect(settings.arguments(for: geometry).isEmpty)
        settings["-nofill"] = .on
        settings["-subdivide"] = .number(128)
        #expect(settings.arguments(for: geometry) == ["-nofill", "-subdivide", "128"])
        settings["-subdivide"] = .number(240)
        settings["-unheard-of"] = .on
        #expect(settings.arguments(for: geometry) == ["-nofill"])
    }

    @Test("A number outside its range is brought inside it")
    func clamping() throws {
        let geometry = try #require(GameProfile.profile(for: .quake).stages.first)
        var settings = StageSettings()
        settings["-subdivide"] = .number(-5)
        #expect(settings.arguments(for: geometry) == ["-subdivide", "16"])
    }

    @Test("Launch words name the folder, the add-on and the map")
    func launch() throws {
        let folder = URL(filePath: "/Games/Quake 3", directoryHint: .isDirectory)
        let quake3 = GameProfile.profile(for: .quake3)
        #expect(
            quake3.launch.arguments(map: "q3dm1", in: folder, addOn: nil)
                == ["+set", "fs_basepath", "/Games/Quake 3", "+set", "sv_pure", "0", "+devmap", "q3dm1"])
        let quake = GameProfile.profile(for: .quake)
        let hipnotic = try #require(quake.addOns.first { $0.folder == "hipnotic" })
        #expect(
            quake.launch.arguments(map: "hip1m1", in: folder, addOn: hipnotic)
                == ["-basedir", "/Games/Quake 3", "-hipnotic", "+map", "hip1m1"])
        let mod = AddOn(folder: "ad", name: "ad")
        #expect(quake.launch.arguments(map: "start", in: folder, addOn: mod).contains("-game"))
    }
}

extension GameProfile: CustomTestStringConvertible {
    /// The game's name, so a failure doesn't print the whole profile.
    public var testDescription: String { name }
}
